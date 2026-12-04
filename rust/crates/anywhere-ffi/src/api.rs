//! Public `flutter_rust_bridge v2` API exported to Dart.

use crate::frb_generated::StreamSink;
pub use crate::types::*;
use anywhere_core::{AnywhereCore, TerminalKey};
use anywhere_ssh::{
    generate_keypair, inspect_certificate, parse_ssh_config_text as ssh_parse_config,
    verify_certificate_matches_key as ssh_verify_cert_matches_key,
};
use anywhere_vt::{TerminalTheme, ViewportPos};
use flutter_rust_bridge::frb;
use std::sync::{Arc, Mutex, OnceLock};
use std::time::{SystemTime, UNIX_EPOCH};
use tokio::sync::broadcast::error::RecvError;

fn global_core_slot() -> &'static Mutex<Option<Arc<AnywhereCore>>> {
    static CORE: OnceLock<Mutex<Option<Arc<AnywhereCore>>>> = OnceLock::new();
    CORE.get_or_init(|| Mutex::new(None))
}

async fn init_global_core(db_path: &str) -> Result<Arc<AnywhereCore>, FfiError> {
    let previous = { global_core_slot().lock().unwrap().take() };
    if let Some(prev) = previous {
        prev.shutdown().await;
    }
    let core = if db_path.trim().is_empty() || db_path == ":memory:" {
        Arc::new(AnywhereCore::in_memory()?)
    } else {
        Arc::new(AnywhereCore::open(db_path)?)
    };
    core.start_runtime();
    core.resume().await?;
    *global_core_slot().lock().unwrap() = Some(Arc::clone(&core));
    Ok(core)
}

fn get_global_core() -> Result<Arc<AnywhereCore>, FfiError> {
    global_core_slot()
        .lock()
        .unwrap()
        .clone()
        .ok_or_else(|| FfiError::new("not_initialized", "core is not initialized; call init_core first"))
}

async fn shutdown_global_core() {
    let previous = { global_core_slot().lock().unwrap().take() };
    if let Some(prev) = previous {
        prev.shutdown().await;
    }
}

fn now_unix_secs() -> u64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|d| d.as_secs())
        .unwrap_or(0)
}

// ---- Lifecycle & Initialization ----

#[frb(sync)]
pub fn vt_library_version() -> String {
    anywhere_core::vt_library_version().to_owned()
}

pub async fn init_core(db_path: String) -> Result<FfiAppSnapshot, FfiError> {
    let core = init_global_core(&db_path).await?;
    Ok(core.snapshot().into())
}

pub async fn shutdown_core() -> Result<(), FfiError> {
    shutdown_global_core().await;
    Ok(())
}

pub async fn get_snapshot() -> Result<FfiAppSnapshot, FfiError> {
    let core = get_global_core()?;
    Ok(core.snapshot().into())
}

pub async fn enable_demo_mode() -> Result<FfiAppSnapshot, FfiError> {
    let core = get_global_core()?;
    core.enable_demo_mode().await?;
    Ok(core.snapshot().into())
}

pub async fn disable_demo_mode() -> Result<FfiAppSnapshot, FfiError> {
    let core = get_global_core()?;
    core.disable_demo_mode().await?;
    Ok(core.snapshot().into())
}

pub async fn app_lifecycle_changed(state: FfiLifecycleInput) -> Result<(), FfiError> {
    let core = get_global_core()?;
    core.handle_lifecycle_change(state.into()).await;
    Ok(())
}

pub async fn network_connectivity_changed(online: bool) -> Result<(), FfiError> {
    let core = get_global_core()?;
    core.handle_network_change(online).await;
    Ok(())
}

pub async fn tick_lifecycle() -> Result<(), FfiError> {
    let core = get_global_core()?;
    let _ = core.tick_and_execute_lifecycle().await;
    Ok(())
}

// ---- Streams (`StreamSink`) ----

pub async fn subscribe_app_snapshots(sink: StreamSink<FfiAppSnapshot>) -> Result<(), FfiError> {
    let core = get_global_core()?;
    let mut rx = core.subscribe_snapshots();
    let mut stop = core.subscribe_shutdown();
    let _ = rx.borrow_and_update();

    if sink.add(core.snapshot().into()).is_err() {
        return Ok(());
    }

    loop {
        tokio::select! {
            biased;
            _ = stop.changed() => {
                if *stop.borrow() {
                    break;
                }
            }
            res = rx.changed() => match res {
                Ok(()) => {
                    if sink.add(core.snapshot().into()).is_err() {
                        break;
                    }
                }
                Err(_) => break,
            }
        }
    }
    Ok(())
}

pub async fn subscribe_terminal_frames(
    sink: StreamSink<FfiTerminalFrame>,
) -> Result<(), FfiError> {
    let core = get_global_core()?;
    let mut rx = core.subscribe_terminal_frames();
    let mut stop = core.subscribe_shutdown();

    loop {
        tokio::select! {
            biased;
            _ = stop.changed() => {
                if *stop.borrow() {
                    break;
                }
            }
            item = rx.recv() => match item {
                Ok(frame) => {
                    if sink.add(frame.into()).is_err() {
                        break;
                    }
                }
                Err(RecvError::Lagged(_)) => {}
                Err(RecvError::Closed) => break,
            }
        }
    }
    Ok(())
}

pub async fn subscribe_alerts(sink: StreamSink<FfiAlertEvent>) -> Result<(), FfiError> {
    let core = get_global_core()?;
    let mut rx = core.subscribe_alerts();
    let mut stop = core.subscribe_shutdown();

    loop {
        tokio::select! {
            biased;
            _ = stop.changed() => {
                if *stop.borrow() {
                    break;
                }
            }
            item = rx.recv() => match item {
                Ok(alert) => {
                    let (space_id, tab_id) = core
                        .resolve_terminal_location(&alert.qualified_terminal);
                    if sink
                        .add(FfiAlertEvent::from_alert(alert, space_id, tab_id))
                        .is_err()
                    {
                        break;
                    }
                }
                Err(RecvError::Lagged(_)) => {}
                Err(RecvError::Closed) => break,
            }
        }
    }
    Ok(())
}

pub async fn subscribe_host_key_prompts(
    sink: StreamSink<FfiHostKeyPrompt>,
) -> Result<(), FfiError> {
    let core = get_global_core()?;
    let (pending, mut rx) = core.subscribe_host_key_prompts();
    let mut stop = core.subscribe_shutdown();

    for prompt in pending {
        if sink.add(prompt.into()).is_err() {
            return Ok(());
        }
    }

    loop {
        tokio::select! {
            biased;
            _ = stop.changed() => {
                if *stop.borrow() {
                    break;
                }
            }
            item = rx.recv() => match item {
                Ok(prompt) => {
                    if sink.add(prompt.into()).is_err() {
                        break;
                    }
                }
                Err(RecvError::Lagged(_)) => {}
                Err(RecvError::Closed) => break,
            }
        }
    }
    Ok(())
}

pub async fn subscribe_auth_prompts(sink: StreamSink<FfiAuthPrompt>) -> Result<(), FfiError> {
    let core = get_global_core()?;
    let (pending, mut rx) = core.subscribe_auth_prompts();
    let mut stop = core.subscribe_shutdown();

    for prompt in pending {
        if sink.add(prompt.into()).is_err() {
            return Ok(());
        }
    }

    loop {
        tokio::select! {
            biased;
            _ = stop.changed() => {
                if *stop.borrow() {
                    break;
                }
            }
            item = rx.recv() => match item {
                Ok(prompt) => {
                    if sink.add(prompt.into()).is_err() {
                        break;
                    }
                }
                Err(RecvError::Lagged(_)) => {}
                Err(RecvError::Closed) => break,
            }
        }
    }
    Ok(())
}

// ---- Machines, Jump Hosts, Credentials, SSH ----

pub async fn list_jump_hosts() -> Result<Vec<FfiJumpHostRecord>, FfiError> {
    let core = get_global_core()?;
    Ok(core.list_jump_hosts()?.into_iter().map(Into::into).collect())
}

pub async fn upsert_jump_host(record: FfiJumpHostRecord) -> Result<(), FfiError> {
    let core = get_global_core()?;
    core.upsert_jump_host(&record.into())?;
    Ok(())
}

pub async fn delete_jump_host(id: String) -> Result<bool, FfiError> {
    let core = get_global_core()?;
    Ok(core.delete_jump_host(&id)?)
}

pub async fn list_easytier_networks() -> Result<Vec<FfiEasyTierNetworkRecord>, FfiError> {
    let core = get_global_core()?;
    Ok(core
        .list_easytier_networks()?
        .into_iter()
        .map(Into::into)
        .collect())
}

pub async fn upsert_easytier_network(record: FfiEasyTierNetworkRecord) -> Result<(), FfiError> {
    let core = get_global_core()?;
    core.upsert_easytier_network(&record.into()).await?;
    Ok(())
}

pub async fn delete_easytier_network(id: String) -> Result<bool, FfiError> {
    let core = get_global_core()?;
    Ok(core.delete_easytier_network(&id).await?)
}

pub async fn list_ssh_profiles() -> Result<Vec<FfiSshProfileRecord>, FfiError> {
    let core = get_global_core()?;
    Ok(core
        .list_ssh_profiles()?
        .into_iter()
        .map(Into::into)
        .collect())
}

pub async fn upsert_ssh_profile(record: FfiSshProfileRecord) -> Result<(), FfiError> {
    let core = get_global_core()?;
    core.upsert_ssh_profile(&record.into())?;
    Ok(())
}

pub async fn delete_ssh_profile(id: String) -> Result<bool, FfiError> {
    let core = get_global_core()?;
    Ok(core.delete_ssh_profile(&id).await?)
}

pub async fn list_credential_meta() -> Result<Vec<FfiSshCredentialMetaRecord>, FfiError> {
    let core = get_global_core()?;
    Ok(core
        .list_credential_meta()?
        .into_iter()
        .map(Into::into)
        .collect())
}

pub async fn upsert_credential_meta(record: FfiSshCredentialMetaRecord) -> Result<(), FfiError> {
    let core = get_global_core()?;
    core.upsert_credential_meta(&record.into())?;
    Ok(())
}

pub async fn delete_credential_meta(slot_id: String) -> Result<bool, FfiError> {
    let core = get_global_core()?;
    Ok(core.delete_credential_meta(&slot_id)?)
}

pub async fn list_known_hosts() -> Result<Vec<String>, FfiError> {
    let core = get_global_core()?;
    Ok(core.list_known_host_lines()?)
}

pub async fn add_known_host(line: String) -> Result<(), FfiError> {
    let core = get_global_core()?;
    core.add_known_host_line(&line)?;
    Ok(())
}

pub async fn delete_known_host(line: String) -> Result<bool, FfiError> {
    let core = get_global_core()?;
    Ok(core.delete_known_host_line(&line)?)
}

pub async fn connect_machine(
    machine_id: String,
    credentials: Option<FfiConnectCredentials>,
) -> Result<(), FfiError> {
    let core = get_global_core()?;
    core.connect_machine_with_secrets(&machine_id, credentials.map(Into::into))
        .await?;
    Ok(())
}

pub async fn disconnect_machine(machine_id: String, rebuilt: bool) -> Result<(), FfiError> {
    let core = get_global_core()?;
    core.disconnect_machine(&machine_id, rebuilt).await;
    Ok(())
}

pub async fn reconnect_all() -> Result<(), FfiError> {
    let core = get_global_core()?;
    core.reconnect_all().await;
    Ok(())
}

pub async fn resolve_host_key_prompt(
    request_id: String,
    decision: FfiHostKeyDecision,
) -> Result<bool, FfiError> {
    let core = get_global_core()?;
    Ok(core.resolve_host_key_prompt(&request_id, decision.into()))
}

pub async fn resolve_auth_prompt(
    request_id: String,
    response: FfiAuthResponse,
) -> Result<bool, FfiError> {
    let core = get_global_core()?;
    Ok(core.resolve_auth_prompt(&request_id, response.into()))
}

pub async fn generate_ssh_keypair(
    algorithm: FfiKeyAlgorithm,
    comment: String,
    passphrase: Option<String>,
) -> Result<FfiGeneratedKeyPair, FfiError> {
    let kp = generate_keypair(algorithm.into(), &comment, passphrase.as_deref())?;
    Ok(FfiGeneratedKeyPair::from_generated(kp))
}

pub async fn inspect_ssh_certificate(
    cert_openssh: String,
    now_unix: Option<u64>,
) -> Result<FfiCertificateInfo, FfiError> {
    let info = inspect_certificate(&cert_openssh, now_unix.unwrap_or_else(now_unix_secs))?;
    Ok(info.into())
}

pub async fn verify_certificate_matches_key(
    cert_openssh: String,
    private_key_pem: String,
    passphrase: Option<String>,
    now_unix: Option<u64>,
) -> Result<FfiCertificateInfo, FfiError> {
    let info = ssh_verify_cert_matches_key(
        &cert_openssh,
        &private_key_pem,
        passphrase.as_deref(),
        now_unix.unwrap_or_else(now_unix_secs),
    )?;
    Ok(info.into())
}

pub async fn parse_ssh_config_text(text: String) -> Result<FfiSshConfigImportResult, FfiError> {
    Ok(ssh_parse_config(&text)?.into())
}

pub async fn discover_machines(machine_id: String) -> Result<Vec<FfiDiscoveredMachine>, FfiError> {
    let core = get_global_core()?;
    Ok(core
        .discover_machines(&machine_id)
        .await?
        .into_iter()
        .map(Into::into)
        .collect())
}

pub async fn check_host_readiness(
    machine_id: String,
) -> Result<Vec<FfiHostReadinessIssue>, FfiError> {
    let core = get_global_core()?;
    Ok(core
        .check_host_readiness(&machine_id)
        .await?
        .into_iter()
        .map(Into::into)
        .collect())
}

// ---- Navigation, Inbox, Spaces, Tabs, Panes, Sub-agents ----

pub async fn set_active_pane(pane_id: String) -> Result<bool, FfiError> {
    let core = get_global_core()?;
    Ok(core.focus_pane(&pane_id))
}

pub async fn set_inbox_sort(mode: FfiInboxSortMode) -> Result<(), FfiError> {
    let core = get_global_core()?;
    core.set_inbox_sort_mode(mode.into())?;
    Ok(())
}

pub async fn set_idle_collapsed(collapsed: bool) -> Result<(), FfiError> {
    let core = get_global_core()?;
    core.set_idle_collapsed(collapsed)?;
    Ok(())
}

pub async fn mark_seen(qualified_terminal: String) -> Result<(), FfiError> {
    let core = get_global_core()?;
    core.mark_terminal_seen(&qualified_terminal).await?;
    Ok(())
}

pub async fn mark_unread(qualified_terminal: String) -> Result<(), FfiError> {
    let core = get_global_core()?;
    core.mark_terminal_unread(&qualified_terminal).await?;
    Ok(())
}

pub async fn toggle_pinned(qualified_terminal: String, pinned: bool) -> Result<(), FfiError> {
    let core = get_global_core()?;
    core.toggle_pinned(&qualified_terminal, pinned).await?;
    Ok(())
}

pub async fn toggle_settled(tab_id: String) -> Result<bool, FfiError> {
    let core = get_global_core()?;
    Ok(core.toggle_settled(&tab_id))
}

pub async fn agent_next() -> Result<Option<String>, FfiError> {
    let core = get_global_core()?;
    Ok(core.agent_next())
}

pub async fn agent_prev() -> Result<Option<String>, FfiError> {
    let core = get_global_core()?;
    Ok(core.agent_prev())
}

#[allow(clippy::too_many_arguments)]
pub async fn space_create(
    machine_id: String,
    name: String,
    folder: String,
    argv: Vec<String>,
    color: FfiSpaceColor,
    emoji: Option<String>,
    worktree_parent_id: Option<String>,
) -> Result<String, FfiError> {
    let core = get_global_core()?;
    Ok(core
        .create_space(
            &machine_id,
            &name,
            &folder,
            argv,
            color.into(),
            emoji,
            worktree_parent_id.as_deref(),
        )
        .await?)
}

pub async fn space_rename(space_id: String, new_name: String) -> Result<(), FfiError> {
    let core = get_global_core()?;
    core.rename_space(&space_id, &new_name).await?;
    Ok(())
}

pub async fn space_recolor(
    space_id: String,
    color: FfiSpaceColor,
    emoji: Option<String>,
) -> Result<(), FfiError> {
    let core = get_global_core()?;
    core
        .set_space_appearance(&space_id, color.into(), emoji)
        .await?;
    Ok(())
}

pub async fn space_reorder(space_id: String, index_1_based: u32) -> Result<(), FfiError> {
    let core = get_global_core()?;
    core
        .reorder_space(&space_id, index_1_based as usize)
        .await?;
    Ok(())
}

pub async fn space_delete(space_id: String) -> Result<(), FfiError> {
    let core = get_global_core()?;
    core.delete_space(&space_id).await?;
    Ok(())
}

pub async fn tab_create(
    space_id: String,
    name: String,
    argv: Vec<String>,
) -> Result<String, FfiError> {
    let core = get_global_core()?;
    Ok(core.create_tab(&space_id, &name, argv).await?)
}

pub async fn tab_rename(tab_id: String, new_name: String) -> Result<(), FfiError> {
    let core = get_global_core()?;
    core.rename_tab(&tab_id, &new_name).await?;
    Ok(())
}

pub async fn tab_move(tab_id: String, index_1_based: u32) -> Result<(), FfiError> {
    let core = get_global_core()?;
    core
        .move_tab(&tab_id, index_1_based as usize)
        .await?;
    Ok(())
}

pub async fn tab_close(tab_id: String) -> Result<(), FfiError> {
    let core = get_global_core()?;
    core.close_tab(&tab_id).await?;
    Ok(())
}

pub async fn tab_select(tab_id: String) -> Result<bool, FfiError> {
    let core = get_global_core()?;
    Ok(core.select_tab(&tab_id))
}

pub async fn reopen_recent() -> Result<FfiReopenedTab, FfiError> {
    let core = get_global_core()?;
    Ok(core.reopen_recent().await?.into())
}

pub async fn pane_split(
    target_pane_id: String,
    axis: FfiLayoutAxis,
    argv: Vec<String>,
) -> Result<String, FfiError> {
    let core = get_global_core()?;
    Ok(core
        .split_pane(&target_pane_id, axis.into(), argv)
        .await?)
}

pub async fn pane_swap(pane_a: String, pane_b: String) -> Result<(), FfiError> {
    let core = get_global_core()?;
    core.swap_panes(&pane_a, &pane_b).await?;
    Ok(())
}

pub async fn pane_move(
    source_pane_id: String,
    target_pane_id: String,
    edge: Option<FfiPaneEdge>,
) -> Result<(), FfiError> {
    let core = get_global_core()?;
    core
        .move_pane(&source_pane_id, &target_pane_id, edge.map(Into::into))
        .await?;
    Ok(())
}

pub async fn pane_rename(pane_id: String, name: String) -> Result<(), FfiError> {
    let core = get_global_core()?;
    core.rename_pane(&pane_id, &name).await?;
    Ok(())
}

pub async fn pane_close(pane_id: String) -> Result<(), FfiError> {
    let core = get_global_core()?;
    core.close_pane(&pane_id).await?;
    Ok(())
}

pub async fn sub_agent_peek(qualified_terminal: String) -> Result<(), FfiError> {
    let core = get_global_core()?;
    core.peek_sub_agent(&qualified_terminal)?;
    Ok(())
}

pub async fn sub_agent_clear_peek() -> Result<(), FfiError> {
    let core = get_global_core()?;
    core.clear_peek();
    Ok(())
}

pub async fn sub_agent_keep(
    qualified_terminal: String,
    placement: FfiKeepPlacement,
) -> Result<String, FfiError> {
    let core = get_global_core()?;
    Ok(core
        .keep_sub_agent(&qualified_terminal, placement.into())
        .await?)
}

pub async fn sub_agent_park(qualified_terminal: String) -> Result<bool, FfiError> {
    let core = get_global_core()?;
    Ok(core.park_sub_agent(&qualified_terminal).await?)
}

pub async fn terminal_show(
    machine_id: String,
    terminal_addr: String,
    cols: u16,
    rows: u16,
) -> Result<FfiTerminalFrame, FfiError> {
    let core = get_global_core()?;
    let key = TerminalKey::new(machine_id, terminal_addr);
    Ok(core.terminal_show(&key, cols, rows).await?.into())
}

// ---- Terminal IO & Inspection ----

pub async fn attach_terminal(
    machine_id: String,
    terminal_addr: String,
    mode: FfiAttachMode,
    cols: u16,
    rows: u16,
) -> Result<FfiTerminalFrame, FfiError> {
    let core = get_global_core()?;
    let key = TerminalKey::new(machine_id, terminal_addr);
    Ok(core
        .terminal_attach(&key, mode.to_core(cols, rows), cols, rows)
        .await?
        .into())
}

pub async fn detach_terminal(machine_id: String, terminal_addr: String) -> Result<bool, FfiError> {
    let core = get_global_core()?;
    let key = TerminalKey::new(machine_id, terminal_addr);
    Ok(core.terminal_detach(&key).await)
}

pub async fn set_terminal_mode(
    machine_id: String,
    terminal_addr: String,
    mode: FfiAttachMode,
    cols: u16,
    rows: u16,
) -> Result<FfiTerminalFrameDelta, FfiError> {
    let core = get_global_core()?;
    let key = TerminalKey::new(machine_id, terminal_addr);
    let fit_phone = matches!(mode, FfiAttachMode::FitPhone);
    Ok(core
        .terminal_set_fit_phone(&key, fit_phone, cols, rows)
        .await?
        .into())
}

pub async fn resize_terminal(
    machine_id: String,
    terminal_addr: String,
    cols: u16,
    rows: u16,
    cell_width_px: u32,
    cell_height_px: u32,
) -> Result<FfiTerminalFrameDelta, FfiError> {
    let core = get_global_core()?;
    let key = TerminalKey::new(machine_id, terminal_addr);
    Ok(core
        .terminal_resize(&key, cols, rows, cell_width_px, cell_height_px)
        .await?
        .into())
}

pub async fn attach_overview_thumbnails(
    machine_id: String,
    terminal_addrs: Vec<String>,
    cols: u16,
    rows: u16,
) -> Result<Vec<FfiTerminalFrame>, FfiError> {
    let core = get_global_core()?;
    let mut frames = Vec::with_capacity(terminal_addrs.len());
    for addr in terminal_addrs {
        let key = TerminalKey::new(&machine_id, &addr);
        let delta = core
            .terminal_attach_thumbnail(&key, cols, rows)
            .await?;
        frames.push(FfiTerminalFrame {
            machine_id: machine_id.clone(),
            terminal_addr: addr,
            is_thumbnail: true,
            delta: delta.into(),
            clipboard_writes: Vec::new(),
            notifications: Vec::new(),
            bell_count: 0,
            stream_closed: false,
        });
    }
    Ok(frames)
}

pub async fn clear_overview_thumbnails() -> Result<(), FfiError> {
    let core = get_global_core()?;
    core.terminal_clear_thumbnails().await;
    Ok(())
}

pub async fn set_terminal_theme(theme: FfiTerminalTheme) -> Result<(), FfiError> {
    let core = get_global_core()?;
    let vt_theme: TerminalTheme = theme.try_into()?;
    core.terminal_set_theme(vt_theme).await;
    Ok(())
}

pub async fn send_terminal_text(
    machine_id: String,
    terminal_addr: String,
    text: String,
) -> Result<FfiSendResult, FfiError> {
    let core = get_global_core()?;
    Ok(core
        .terminal_compose_send(&machine_id, &terminal_addr, &text)
        .await?
        .into())
}

pub async fn send_terminal_keys(
    machine_id: String,
    terminal_addr: String,
    keys: Vec<String>,
) -> Result<FfiKeysResult, FfiError> {
    let core = get_global_core()?;
    Ok(core
        .terminal_send_keys(&machine_id, &terminal_addr, keys)
        .await?
        .into())
}

pub async fn send_terminal_key_event(
    machine_id: String,
    terminal_addr: String,
    input: FfiKeyInput,
) -> Result<Vec<u8>, FfiError> {
    let core = get_global_core()?;
    let key = TerminalKey::new(machine_id, terminal_addr);
    Ok(core.terminal_send_key(&key, &input.to_vt()).await?)
}

pub async fn send_terminal_bytes(
    machine_id: String,
    terminal_addr: String,
    bytes: Vec<u8>,
) -> Result<(), FfiError> {
    let core = get_global_core()?;
    let key = TerminalKey::new(machine_id, terminal_addr);
    core.terminal_send_bytes(&key, &bytes).await?;
    Ok(())
}

pub async fn paste_terminal_text(
    machine_id: String,
    terminal_addr: String,
    text: String,
) -> Result<Vec<u8>, FfiError> {
    let core = get_global_core()?;
    let key = TerminalKey::new(machine_id, terminal_addr);
    Ok(core.terminal_paste_text(&key, &text).await?)
}

pub async fn paste_terminal_image(
    machine_id: String,
    terminal_addr: String,
    filename: String,
    bytes: Vec<u8>,
    paste_path: bool,
) -> Result<FfiPutResult, FfiError> {
    let core = get_global_core()?;
    let key = TerminalKey::new(machine_id, terminal_addr);
    Ok(core
        .terminal_paste_image(&key, &filename, &bytes, paste_path)
        .await?
        .into())
}

pub async fn scroll_terminal(
    machine_id: String,
    terminal_addr: String,
    command: FfiScrollCommand,
) -> Result<FfiTerminalFrameDelta, FfiError> {
    let core = get_global_core()?;
    let key = TerminalKey::new(machine_id, terminal_addr);
    Ok(core
        .terminal_scroll(&key, command.into())
        .await?
        .into())
}

pub async fn interrupt_terminal(
    machine_id: String,
    terminal_addr: String,
    timeout_secs: Option<f64>,
) -> Result<FfiInterruptResult, FfiError> {
    let core = get_global_core()?;
    Ok(core
        .terminal_interrupt(&machine_id, &terminal_addr, timeout_secs)
        .await?
        .into())
}

pub async fn search_terminal(
    machine_id: String,
    terminal_addr: String,
    query: Option<String>,
) -> Result<FfiSearchState, FfiError> {
    let core = get_global_core()?;
    let key = TerminalKey::new(machine_id, terminal_addr);
    Ok(core
        .terminal_search_query(&key, query.as_deref())
        .await?
        .into())
}

pub async fn search_next(
    machine_id: String,
    terminal_addr: String,
) -> Result<FfiSearchStepResult, FfiError> {
    let core = get_global_core()?;
    let key = TerminalKey::new(machine_id, terminal_addr);
    let (state, delta) = core.terminal_search_step(&key, true).await?;
    Ok(FfiSearchStepResult {
        state: state.into(),
        delta: delta.into(),
    })
}

pub async fn search_prev(
    machine_id: String,
    terminal_addr: String,
) -> Result<FfiSearchStepResult, FfiError> {
    let core = get_global_core()?;
    let key = TerminalKey::new(machine_id, terminal_addr);
    let (state, delta) = core.terminal_search_step(&key, false).await?;
    Ok(FfiSearchStepResult {
        state: state.into(),
        delta: delta.into(),
    })
}

pub async fn select_terminal(
    machine_id: String,
    terminal_addr: String,
    command: FfiSelectionCommand,
) -> Result<Option<String>, FfiError> {
    let core = get_global_core()?;
    let key = TerminalKey::new(machine_id, terminal_addr);
    let text = match command.kind {
        FfiSelectionKind::Cells => {
            core
                .terminal_select_cells(
                    &key,
                    ViewportPos::new(command.start_col, command.start_row),
                    ViewportPos::new(command.end_col, command.end_row),
                    command.rectangle,
                )
                .await?
        }
        FfiSelectionKind::Word => {
            core
                .terminal_select_word(&key, ViewportPos::new(command.start_col, command.start_row))
                .await?
        }
        FfiSelectionKind::Line => {
            core
                .terminal_select_line(&key, ViewportPos::new(command.start_col, command.start_row))
                .await?
        }
        FfiSelectionKind::All => core.terminal_select_all(&key).await?,
        FfiSelectionKind::Adjust => {
            let dir = command.adjust.ok_or_else(|| {
                FfiError::new("invalid_argument", "missing adjust direction for selection")
            })?;
            core
                .terminal_adjust_selection(&key, dir.into())
                .await?
        }
        FfiSelectionKind::Clear => {
            core.terminal_clear_selection(&key).await?;
            None
        }
        FfiSelectionKind::Copy => core.terminal_selected_text(&key).await?,
    };
    Ok(text)
}

pub async fn hit_test_terminal_link(
    machine_id: String,
    terminal_addr: String,
    col: u16,
    row: u16,
) -> Result<Option<FfiLinkHit>, FfiError> {
    let core = get_global_core()?;
    let key = TerminalKey::new(machine_id, terminal_addr);
    Ok(core
        .terminal_hit_test_link(&key, ViewportPos::new(col, row))
        .await?
        .map(Into::into))
}

pub async fn tick_kitty_animations(now_ms: u64) -> Result<FfiKittyTickResult, FfiError> {
    let core = get_global_core()?;
    let (next_due_ms, frames) = core.terminal_tick_kitty_animations(now_ms).await?;
    Ok(FfiKittyTickResult {
        next_due_ms,
        updated_frames: frames.into_iter().map(Into::into).collect(),
    })
}

pub async fn get_kitty_image_frame(
    machine_id: String,
    terminal_addr: String,
    image_id: u32,
) -> Result<Option<FfiKittyImageFrame>, FfiError> {
    let core = get_global_core()?;
    let key = TerminalKey::new(machine_id, terminal_addr);
    Ok(core
        .terminal_kitty_image(&key, image_id)
        .await?
        .map(Into::into))
}

// ---- Remote Ops (Files, Changes, Commit, Worktree, New Menu) ----

pub async fn list_remote_directory(
    op_id: Option<String>,
    machine_id: String,
    root: String,
    rel_path: String,
    total_so_far: u32,
) -> Result<FfiDirectoryListing, FfiError> {
    let core = get_global_core()?;
    let listing = core
        .run_cancellable(
            op_id,
            core
                .list_directory(&machine_id, &root, &rel_path, total_so_far as usize),
        )
        .await?;
    Ok(listing.into())
}

pub async fn preview_remote_file(
    op_id: Option<String>,
    machine_id: String,
    path: String,
) -> Result<FfiFilePreview, FfiError> {
    let core = get_global_core()?;
    let preview = core
        .run_cancellable(op_id, core.preview_file(&machine_id, &path))
        .await?;
    Ok(preview.into())
}

pub async fn get_repo_status(
    op_id: Option<String>,
    machine_id: String,
    cwd: String,
) -> Result<FfiRepoStatus, FfiError> {
    let core = get_global_core()?;
    let status = core
        .run_cancellable(op_id, core.repo_status(&machine_id, &cwd))
        .await?;
    Ok(status.into())
}

pub async fn get_file_diff(
    op_id: Option<String>,
    machine_id: String,
    root: String,
    path: String,
    is_untracked: bool,
    has_head: bool,
) -> Result<FfiFileDiff, FfiError> {
    let core = get_global_core()?;
    let diff = core
        .run_cancellable(
            op_id,
            core
                .file_diff(&machine_id, &root, &path, is_untracked, has_head),
        )
        .await?;
    Ok(diff.into())
}

pub async fn git_commit_all(
    op_id: Option<String>,
    machine_id: String,
    root: String,
    message: String,
) -> Result<FfiCommitResult, FfiError> {
    let core = get_global_core()?;
    let commit = core
        .run_cancellable(op_id, core.git_commit(&machine_id, &root, &message))
        .await?;
    Ok(commit.into())
}

pub async fn list_worktrees(
    op_id: Option<String>,
    machine_id: String,
    folder: String,
) -> Result<Vec<FfiWorktreeInfo>, FfiError> {
    let core = get_global_core()?;
    let items = core
        .run_cancellable(op_id, core.worktree_list(&machine_id, &folder))
        .await?;
    Ok(items.into_iter().map(Into::into).collect())
}

pub async fn create_worktree(
    op_id: Option<String>,
    machine_id: String,
    repo_folder: String,
    branch: String,
    base_ref: Option<String>,
    worktree_root_override: Option<String>,
) -> Result<FfiWorktreeInfo, FfiError> {
    let core = get_global_core()?;
    let created = core
        .run_cancellable(
            op_id,
            core.worktree_new(
                &machine_id,
                &repo_folder,
                &branch,
                base_ref.as_deref(),
                worktree_root_override.as_deref(),
            ),
        )
        .await?;
    Ok(created.into())
}

pub async fn open_worktree(
    machine_id: String,
    worktree_path: String,
    main_repo_path: Option<String>,
) -> Result<String, FfiError> {
    let core = get_global_core()?;
    Ok(core
        .worktree_open(&machine_id, &worktree_path, main_repo_path.as_deref())
        .await?)
}

pub async fn inspect_worktree_removal(
    op_id: Option<String>,
    machine_id: String,
    worktree_path: String,
) -> Result<FfiWorktreeRemovalCheck, FfiError> {
    let core = get_global_core()?;
    let check = core
        .run_cancellable(
            op_id,
            core
                .worktree_inspect_removal(&machine_id, &worktree_path),
        )
        .await?;
    Ok(check.into())
}

pub async fn remove_worktree(
    op_id: Option<String>,
    machine_id: String,
    worktree_path: String,
    force: bool,
) -> Result<(), FfiError> {
    let core = get_global_core()?;
    core.run_cancellable(
        op_id,
        core.worktree_remove(&machine_id, &worktree_path, force),
    )
    .await?;
    Ok(())
}

pub async fn get_known_agents_and_templates(
    op_id: Option<String>,
    machine_id: String,
    force_refresh: bool,
) -> Result<FfiKnownAgentsBundle, FfiError> {
    let core = get_global_core()?;
    let bundle = core
        .run_cancellable(
            op_id,
            core.probe_known_agents(&machine_id, force_refresh),
        )
        .await?;
    Ok(bundle.into())
}

pub async fn run_new_terminal_or_agent(
    machine_id: String,
    cwd: String,
    argv: Vec<String>,
    name: Option<String>,
    space_id: Option<String>,
    tab_id: Option<String>,
) -> Result<String, FfiError> {
    let core = get_global_core()?;
    Ok(core
        .run_new_terminal_or_agent(&machine_id, &cwd, argv, name, space_id, tab_id)
        .await?)
}

pub async fn cancel_remote_op(op_id: String) -> Result<bool, FfiError> {
    let core = get_global_core()?;
    Ok(core.cancel_remote_op(&op_id))
}

// ---- Drafts, Preferences, Config ----

pub async fn get_compose_draft(
    machine_id: String,
    terminal_addr: String,
) -> Result<Option<String>, FfiError> {
    let core = get_global_core()?;
    Ok(core.load_compose_draft(&machine_id, &terminal_addr)?)
}

pub async fn save_compose_draft(
    machine_id: String,
    terminal_addr: String,
    text: String,
) -> Result<(), FfiError> {
    let core = get_global_core()?;
    core
        .save_compose_draft(&machine_id, &terminal_addr, &text)?;
    Ok(())
}

pub async fn update_preferences(prefs: FfiUserPreferences) -> Result<(), FfiError> {
    let core = get_global_core()?;
    core.update_preferences(prefs.into())?;
    Ok(())
}

pub async fn export_config_json() -> Result<String, FfiError> {
    let core = get_global_core()?;
    Ok(core.export_config_json()?)
}

pub async fn import_config_json(json_text: String) -> Result<(), FfiError> {
    let core = get_global_core()?;
    core.import_config_json(&json_text)?;
    core.stop_easytier_networks_for_import().await;
    Ok(())
}
