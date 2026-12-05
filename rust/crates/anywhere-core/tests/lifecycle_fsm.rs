use anywhere_core::clock::FakeClock;
use anywhere_core::lifecycle::{
    AppLifecycleState, BACKGROUND_GRACE_MS, CoreRegistration, DEAD_LINK_SILENCE_MS,
    DEGRADED_SILENCE_MS, DisconnectHint, HEARTBEAT_INTERVAL_MS, LifecycleAction,
    MachineConnectionManager, MachineConnectionState,
};
use anywhere_ssh::{HopKind, SshError};
use std::sync::Arc;

#[test]
fn connection_fsm_progresses_through_all_states_backoff_auth_pause_and_rebuilt_hint() {
    let clock = Arc::new(FakeClock::new(10_000));
    let mut mgr = MachineConnectionManager::new(clock.clone()).with_deterministic_jitter(0);

    mgr.register_machine("m1", true, true);
    assert_eq!(mgr.state("m1"), Some(MachineConnectionState::Disconnected));

    // Step through full single-hop connect flow.
    mgr.transition("m1", MachineConnectionState::ConnectingJump);
    mgr.transition("m1", MachineConnectionState::ConnectingTarget);
    mgr.transition("m1", MachineConnectionState::VerifyingHostKey);
    mgr.transition("m1", MachineConnectionState::Authenticating);
    mgr.transition("m1", MachineConnectionState::Handshaking);
    mgr.mark_connected("m1", "core-1");
    assert_eq!(mgr.state("m1"), Some(MachineConnectionState::Connected));

    // Clean server restart / rebuild exposes `rebuilt · Connect` hint.
    mgr.mark_rebuilt_disconnect("m1");
    assert_eq!(mgr.state("m1"), Some(MachineConnectionState::Disconnected));
    assert_eq!(mgr.disconnect_hint("m1"), Some(&DisconnectHint::RebuiltConnect));
    assert_eq!(
        mgr.disconnect_hint("m1").unwrap().display_label(),
        Some("rebuilt · Connect")
    );

    // Transient network error schedules exponential backoff (1s -> 2s -> 4s).
    let net_err = SshError::Tcp {
        host: "10.0.0.1".into(),
        port: 22,
        message: "connection refused".into(),
    };
    mgr.handle_connect_error("m1", &net_err);
    assert_eq!(mgr.state("m1"), Some(MachineConnectionState::Disconnected));
    let first_retry = mgr.next_retry_at_ms("m1").unwrap();
    assert_eq!(first_retry, 10_000 + 1_000);

    clock.advance_ms(1_000);
    let actions = mgr.tick();
    assert!(actions.contains(&LifecycleAction::ConnectMachines(vec!["m1".into()])));

    mgr.handle_connect_error("m1", &net_err);
    assert_eq!(mgr.next_retry_at_ms("m1").unwrap(), 11_000 + 2_000);

    // Auth failure transitions to AuthPaused and stops ALL automatic retries until resumed.
    let auth_err = SshError::Auth {
        hop: HopKind::Target,
        message: "publickey rejected".into(),
    };
    mgr.handle_connect_error("m1", &auth_err);
    assert_eq!(mgr.state("m1"), Some(MachineConnectionState::AuthPaused));
    assert_eq!(mgr.next_retry_at_ms("m1"), None);

    clock.advance_ms(60_000);
    assert!(mgr.tick().is_empty());

    // Network change must NOT wake an AuthPaused machine automatically.
    assert!(mgr.on_network_changed().is_empty());

    // User supplies new credential -> resume_after_auth immediately schedules reconnect.
    let resume_actions = mgr.resume_after_auth("m1");
    assert!(resume_actions.contains(&LifecycleAction::ConnectMachines(vec!["m1".into()])));
}

#[test]
fn background_grace_detaches_pty_immediately_suspends_after_15s_and_foreground_reconnects_in_parallel() {
    let clock = Arc::new(FakeClock::new(1_000));
    let mut mgr = MachineConnectionManager::new(clock.clone()).with_deterministic_jitter(0);

    mgr.register_machine("m1", true, true);
    mgr.register_machine("m2", true, true);
    mgr.register_machine("m3-disabled", true, false);
    mgr.mark_connected("m1", "core-1");
    mgr.mark_connected("m2", "core-2");

    // Entering background immediately detaches PTY streams while keeping control plane warm.
    let bg_actions = mgr.on_enter_background();
    assert_eq!(bg_actions, vec![LifecycleAction::DetachAllPtyStreams]);
    assert!(matches!(
        mgr.lifecycle_state(),
        AppLifecycleState::BackgroundGrace { started_ms: 1_000, .. }
    ));
    assert_eq!(mgr.state("m1"), Some(MachineConnectionState::Connected));

    // Before 15s expires, control plane stays warm.
    clock.advance_ms(BACKGROUND_GRACE_MS - 1);
    assert!(
        !mgr.tick()
            .contains(&LifecycleAction::CloseAllConnections)
    );

    // At 15s, transition to Suspended and close SSH cleanly.
    clock.advance_ms(1);
    let suspend_actions = mgr.tick();
    assert!(suspend_actions.contains(&LifecycleAction::CloseAllConnections));
    assert_eq!(mgr.lifecycle_state(), AppLifecycleState::Suspended);
    assert_eq!(mgr.state("m1"), Some(MachineConnectionState::Suspended));
    assert_eq!(mgr.state("m2"), Some(MachineConnectionState::Suspended));

    // Foreground resume triggers parallel reconnect for enabled machines only.
    let fg_actions = mgr.on_enter_foreground();
    assert_eq!(mgr.lifecycle_state(), AppLifecycleState::ForegroundActive);
    let connect = fg_actions.into_iter().find_map(|a| match a {
        LifecycleAction::ConnectMachines(list) => Some(list),
        _ => None,
    });
    let mut list = connect.unwrap();
    list.sort();
    assert_eq!(list, vec!["m1", "m2"]);
}

#[test]
fn dual_15s_heartbeat_detects_degraded_and_dead_links_and_core_id_deduplicates_hub_vs_direct() {
    let clock = Arc::new(FakeClock::new(50_000));
    let mut mgr = MachineConnectionManager::new(clock.clone()).with_deterministic_jitter(0);

    mgr.register_machine("direct-studio", true, true);
    mgr.register_machine("hub-studio", false, true);

    // Direct SSH registers core-studio-1 first -> accepted.
    assert_eq!(
        mgr.mark_connected("direct-studio", "core-studio-1"),
        CoreRegistration::Accepted
    );
    // Hub-discovered machine advertising the exact same core.id -> deduplicated!
    assert_eq!(
        mgr.mark_connected("hub-studio", "core-studio-1"),
        CoreRegistration::DuplicateOf {
            primary_machine_id: "direct-studio".into()
        }
    );

    // Conversely, if hub connects first and direct SSH connects later, direct SSH takes ownership!
    mgr.register_machine("hub-mini", false, true);
    mgr.register_machine("direct-mini", true, true);
    assert_eq!(
        mgr.mark_connected("hub-mini", "core-mini-9"),
        CoreRegistration::Accepted
    );
    assert_eq!(
        mgr.mark_connected("direct-mini", "core-mini-9"),
        CoreRegistration::PromotedOverHub {
            replaced_hub_id: "hub-mini".into()
        }
    );

    // Heartbeat timeline: 15s -> probe, 30s -> Degraded, 45s -> dead link reconnect.
    clock.advance_ms(HEARTBEAT_INTERVAL_MS);
    let probe = mgr.tick();
    assert!(probe.contains(&LifecycleAction::SendHeartbeatProbe("direct-studio".into())));

    clock.advance_ms(DEGRADED_SILENCE_MS - HEARTBEAT_INTERVAL_MS);
    let _ = mgr.tick();
    assert_eq!(
        mgr.state("direct-studio"),
        Some(MachineConnectionState::Degraded)
    );

    // Inbound traffic recovers Degraded -> Connected.
    mgr.record_inbound("direct-studio");
    assert_eq!(
        mgr.state("direct-studio"),
        Some(MachineConnectionState::Connected)
    );

    // Prolonged silence past 45s triggers reconnect.
    clock.advance_ms(DEAD_LINK_SILENCE_MS);
    let dead_actions = mgr.tick();
    assert_eq!(
        mgr.state("direct-studio"),
        Some(MachineConnectionState::Disconnected)
    );
    assert!(
        dead_actions.contains(&LifecycleAction::DisconnectAndReconnect(
            "direct-studio".into()
        ))
    );
}

#[test]
fn a_disconnected_owner_releases_its_core_for_another_profile() {
    let clock = Arc::new(FakeClock::new(50_000));
    let mut mgr = MachineConnectionManager::new(clock).with_deterministic_jitter(0);
    mgr.register_machine("docker-pw", true, true);
    mgr.register_machine("docker-pam", true, true);

    assert_eq!(mgr.mark_connected("docker-pw", "core-x"), CoreRegistration::Accepted);
    assert_eq!(
        mgr.mark_connected("docker-pam", "core-x"),
        CoreRegistration::DuplicateOf {
            primary_machine_id: "docker-pw".into()
        }
    );

    mgr.transition("docker-pw", MachineConnectionState::Disconnected);
    let pam = mgr
        .statuses()
        .into_iter()
        .find(|s| s.machine_id == "docker-pam")
        .unwrap();
    assert_eq!(pam.deduplicated_by, None, "no longer a duplicate of an offline machine");
    assert_eq!(mgr.primary_machine_for_core("core-x"), None);
    assert_eq!(mgr.mark_connected("docker-pam", "core-x"), CoreRegistration::Accepted);
}

#[test]
fn foreground_resume_probes_warm_connections_and_reconnects_expired_grace_without_disrupting_auth() {
    let clock = Arc::new(FakeClock::new(10_000));
    let mut mgr = MachineConnectionManager::new(clock.clone()).with_deterministic_jitter(0);

    mgr.register_machine("m-warm", true, true);
    mgr.register_machine("m-offline", true, true);
    mgr.register_machine("m-dialing", true, true);
    mgr.register_machine("m-auth", true, true);
    mgr.register_machine("m-hostkey", true, true);
    mgr.register_machine("m-paused", true, true);
    mgr.register_machine("m-disabled", true, false);

    mgr.mark_connected("m-warm", "core-warm");
    mgr.transition("m-dialing", MachineConnectionState::ConnectingTarget);
    mgr.transition("m-auth", MachineConnectionState::Authenticating);
    mgr.transition("m-hostkey", MachineConnectionState::VerifyingHostKey);
    mgr.handle_connect_error(
        "m-paused",
        &SshError::Auth {
            hop: HopKind::Target,
            message: "rejected".into(),
        },
    );

    // Warm return before the 15s grace window expires probes connected machines immediately
    // and reconnects offline machines without touching active auth prompts or paused entries.
    let _ = mgr.on_enter_background();
    clock.advance_ms(5_000);
    let warm_actions = mgr.on_enter_foreground();
    assert!(warm_actions.contains(&LifecycleAction::SendHeartbeatProbe("m-warm".into())));
    assert!(warm_actions.contains(&LifecycleAction::ConnectMachines(vec!["m-offline".into()])));
    assert!(
        !warm_actions
            .iter()
            .any(|a| matches!(a, LifecycleAction::DisconnectAndReconnect(_)))
    );
    assert_eq!(mgr.state("m-auth"), Some(MachineConnectionState::Authenticating));
    assert_eq!(
        mgr.state("m-hostkey"),
        Some(MachineConnectionState::VerifyingHostKey)
    );
    assert_eq!(mgr.state("m-paused"), Some(MachineConnectionState::AuthPaused));

    // Frozen OS return past 15s (where tick never fired) tears down stale active & dialing
    // machines and reconnects them immediately, while preserving interactive auth prompts.
    let _ = mgr.on_enter_background();
    clock.advance_ms(BACKGROUND_GRACE_MS + 30_000);
    let expired_actions = mgr.on_enter_foreground();
    assert!(expired_actions.contains(&LifecycleAction::DisconnectAndReconnect("m-warm".into())));
    assert!(
        expired_actions.contains(&LifecycleAction::DisconnectAndReconnect(
            "m-dialing".into()
        ))
    );
    assert!(expired_actions.contains(&LifecycleAction::ConnectMachines(vec!["m-offline".into()])));
    assert_eq!(mgr.state("m-auth"), Some(MachineConnectionState::Authenticating));
    assert_eq!(
        mgr.state("m-hostkey"),
        Some(MachineConnectionState::VerifyingHostKey)
    );
    assert_eq!(mgr.state("m-paused"), Some(MachineConnectionState::AuthPaused));
    assert_eq!(mgr.state("m-disabled"), Some(MachineConnectionState::Disconnected));
}

#[test]
fn unexpected_disconnect_schedules_backoff_retry_only_while_foreground() {
    let clock = Arc::new(FakeClock::new(20_000));
    let mut mgr = MachineConnectionManager::new(clock.clone()).with_deterministic_jitter(0);

    mgr.register_machine("m1", true, true);
    mgr.mark_connected("m1", "core-1");

    mgr.mark_unexpected_disconnect("m1", "connection reset");
    assert_eq!(mgr.state("m1"), Some(MachineConnectionState::Disconnected));
    assert_eq!(mgr.primary_machine_for_core("core-1"), None);
    assert_eq!(mgr.next_retry_at_ms("m1"), Some(21_000));

    clock.advance_ms(1_000);
    assert!(
        mgr.tick()
            .contains(&LifecycleAction::ConnectMachines(vec!["m1".into()]))
    );

    // While suspended, unexpected disconnects stay quiet until returning to foreground.
    mgr.mark_connected("m1", "core-1");
    let _ = mgr.on_enter_suspended();
    mgr.mark_unexpected_disconnect("m1", "socket closed during sleep");
    assert_eq!(mgr.next_retry_at_ms("m1"), None);
}

#[test]
fn manual_disconnect_suppresses_auto_reconnect_until_explicit_connect() {
    let clock = Arc::new(FakeClock::new(40_000));
    let mut mgr = MachineConnectionManager::new(clock).with_deterministic_jitter(0);

    mgr.register_machine("m1", true, true);
    mgr.mark_connected("m1", "core-1");

    mgr.mark_manual_disconnect("m1");
    assert_eq!(mgr.state("m1"), Some(MachineConnectionState::Disconnected));
    assert_eq!(mgr.primary_machine_for_core("core-1"), None);
    assert_eq!(mgr.next_retry_at_ms("m1"), None);

    let _ = mgr.on_enter_background();
    assert!(mgr.on_enter_foreground().is_empty());
    assert!(mgr.on_network_changed().is_empty());

    // Reconnecting explicitly clears the manual-disconnect suppression.
    mgr.transition("m1", MachineConnectionState::ConnectingTarget);
    mgr.mark_connected("m1", "core-1");
    let _ = mgr.on_enter_suspended();
    assert!(
        mgr.on_enter_foreground()
            .contains(&LifecycleAction::ConnectMachines(vec!["m1".into()]))
    );
}
