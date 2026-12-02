//! Async machine transport abstraction (`CoreTransport`) plus real Protocol and Fake implementations.

use crate::error::CoreError;
use anywhere_protocol::{
    AttachResult, Capabilities, CoreInfo, Display, DocGetResult, DocSetResult, EventNotification,
    EventsSubscribeParams, ExecResult, FEATURE_ATTACH, FEATURE_AUTOMATIC_INPUT, FEATURE_EVENTS,
    FEATURE_FRAMED, FEATURE_PUT_CHUNKS, FEATURE_RESIZE_NOTIFICATIONS, FEATURE_SHELL,
    FEATURE_STATUS, FileReadParams, FileReadResult, HandshakeConfig, HelloResult, InterruptResult,
    KeysResult, ListResult, Machine, MachineAddParams, MachineExecParams, MachineListResult,
    MachineView, PROTOCOL_GENERATION, PendingCall, ProtocolClient, ProtocolError, PutBeginResult,
    PutPieceResult, PutResult, REQUIRED_METHODS, ReadResult, RemoveResult, RpcError, RpcErrorData,
    RunResult, SendResult, StatusResult, StopResult, SubscribeResult, TemplateInfo,
    TemplatesResult, Terminal, TerminalAttachParams, TerminalListParams, TerminalPutBeginParams,
    TerminalPutChunkParams, TerminalPutParams, TerminalReadParams, TerminalRunParams,
    TerminalSendParams, TerminalStreamEvent, TerminalWaitParams, WaitResult,
    negotiate_capabilities,
};
use anywhere_ssh::{BootstrapOptions, SshConnection};
use base64::Engine;
use serde::de::DeserializeOwned;
use serde_json::{Value, json};
use std::collections::{BTreeMap, HashMap};
use std::future::Future;
use std::path::Path;
use std::pin::Pin;
use std::sync::atomic::{AtomicBool, AtomicU32, AtomicU64, AtomicUsize, Ordering};
use std::sync::{Arc, Mutex};
use std::time::{Duration, Instant};
use tokio::io::{AsyncRead, AsyncWrite};
use tokio::sync::{mpsc, oneshot};

/// Boxed `Send` future returned by `CoreTransport` methods.
pub type BoxFuture<'a, T> = Pin<Box<dyn Future<Output = T> + Send + 'a>>;

/// Outbound control sink for an attached terminal stream.
pub trait AttachedSink: Send + Sync {
    fn send_input(&self, bytes: &[u8]) -> Result<(), CoreError>;
    fn send_automatic_input(&self, bytes: &[u8]) -> Result<(), CoreError>;
    fn resize(&self, cols: u16, rows: u16) -> Result<(), CoreError>;
    fn focus(&self, focused: bool) -> Result<(), CoreError>;
    fn send_facts(&self, display: &Display) -> Result<(), CoreError>;
    fn detach(&self) -> Result<(), CoreError>;
}

/// Attached terminal PTY stream handle abstracting real, demo, and fake transports.
pub struct AttachedStreamHandle {
    pub channel: u32,
    pub terminal: Terminal,
    pub resize_notifications: bool,
    pub automatic_input: bool,
    rx: mpsc::UnboundedReceiver<TerminalStreamEvent>,
    sink: Arc<dyn AttachedSink>,
}

impl AttachedStreamHandle {
    pub fn new(
        result: AttachResult,
        automatic_input: bool,
        rx: mpsc::UnboundedReceiver<TerminalStreamEvent>,
        sink: Arc<dyn AttachedSink>,
    ) -> Self {
        Self {
            channel: result.channel,
            terminal: result.terminal,
            resize_notifications: result.resize_notifications,
            automatic_input,
            rx,
            sink,
        }
    }

    pub async fn recv(&mut self) -> Option<TerminalStreamEvent> {
        self.rx.recv().await
    }

    pub fn try_recv(&mut self) -> Result<TerminalStreamEvent, mpsc::error::TryRecvError> {
        self.rx.try_recv()
    }

    pub fn send_input(&self, bytes: &[u8]) -> Result<(), CoreError> {
        self.sink.send_input(bytes)
    }

    pub fn send_automatic_input(&self, bytes: &[u8]) -> Result<(), CoreError> {
        self.sink.send_automatic_input(bytes)
    }

    pub fn resize(&self, cols: u16, rows: u16) -> Result<(), CoreError> {
        self.sink.resize(cols, rows)
    }

    pub fn focus(&self, focused: bool) -> Result<(), CoreError> {
        self.sink.focus(focused)
    }

    pub fn send_facts(&self, display: &Display) -> Result<(), CoreError> {
        self.sink.send_facts(display)
    }

    pub fn detach(self) -> Result<(), CoreError> {
        self.sink.detach()
    }
}

/// Active `events.subscribe` stream handle.
pub struct EventStreamHandle {
    snapshot: Option<SubscribeResult>,
    rx: mpsc::UnboundedReceiver<Result<EventNotification, CoreError>>,
    on_close: Option<Box<dyn FnOnce() + Send>>,
}

impl EventStreamHandle {
    pub fn new(
        snapshot: SubscribeResult,
        rx: mpsc::UnboundedReceiver<Result<EventNotification, CoreError>>,
        on_close: Option<Box<dyn FnOnce() + Send>>,
    ) -> Self {
        Self {
            snapshot: Some(snapshot),
            rx,
            on_close,
        }
    }

    pub fn take_snapshot(&mut self) -> Option<SubscribeResult> {
        self.snapshot.take()
    }

    pub async fn next(&mut self) -> Option<Result<EventNotification, CoreError>> {
        self.rx.recv().await
    }

    pub fn close(mut self) {
        if let Some(close_fn) = self.on_close.take() {
            close_fn();
        }
    }
}

impl Drop for EventStreamHandle {
    fn drop(&mut self) {
        if let Some(close_fn) = self.on_close.take() {
            close_fn();
        }
    }
}

/// Handle to an in-flight cancellable RPC call; dropping before completion sends `$/cancelRequest`.
pub struct CancellableCall<T> {
    fut: Option<BoxFuture<'static, Result<T, CoreError>>>,
    on_cancel: Option<Box<dyn FnOnce() + Send>>,
    completed: bool,
}

impl<T: Send + 'static> CancellableCall<T> {
    pub fn new(
        fut: impl Future<Output = Result<T, CoreError>> + Send + 'static,
        on_cancel: Option<Box<dyn FnOnce() + Send>>,
    ) -> Self {
        Self {
            fut: Some(Box::pin(fut)),
            on_cancel,
            completed: false,
        }
    }

    pub fn ready(res: Result<T, CoreError>) -> Self {
        Self {
            fut: Some(Box::pin(async move { res })),
            on_cancel: None,
            completed: true,
        }
    }

    pub fn cancel(mut self) {
        self.completed = true;
        self.fut = None;
        if let Some(cancel) = self.on_cancel.take() {
            cancel();
        }
    }

    pub async fn wait(mut self, timeout: Duration) -> Result<T, CoreError> {
        let Some(fut) = self.fut.take() else {
            return Err(CoreError::Cancelled);
        };
        match tokio::time::timeout(timeout, fut).await {
            Ok(res) => {
                self.completed = true;
                self.on_cancel = None;
                res
            }
            Err(_) => {
                self.completed = true;
                if let Some(cancel) = self.on_cancel.take() {
                    cancel();
                }
                Err(CoreError::Cancelled)
            }
        }
    }
}

impl<T> Drop for CancellableCall<T> {
    fn drop(&mut self) {
        if !self.completed {
            self.fut = None;
            if let Some(cancel) = self.on_cancel.take() {
                cancel();
            }
        }
    }
}

/// Async transport abstraction over a single `herdr-core` connection.
pub trait CoreTransport: Send + Sync {
    fn hello(&self) -> &HelloResult;
    fn capabilities(&self) -> &Capabilities;
    fn is_closed(&self) -> bool;
    fn last_inbound_elapsed_ms(&self) -> u64;

    fn open_events(
        &self,
        params: EventsSubscribeParams,
    ) -> BoxFuture<'_, Result<EventStreamHandle, CoreError>>;

    fn attach_terminal(
        &self,
        params: &TerminalAttachParams,
    ) -> BoxFuture<'_, Result<AttachedStreamHandle, CoreError>>;

    fn terminal_list(
        &self,
        params: &TerminalListParams,
    ) -> BoxFuture<'_, Result<ListResult, CoreError>>;

    fn terminal_get(&self, terminal: &str) -> BoxFuture<'_, Result<Terminal, CoreError>>;

    fn terminal_run(
        &self,
        params: &TerminalRunParams,
    ) -> BoxFuture<'_, Result<RunResult, CoreError>>;

    fn terminal_send(
        &self,
        params: &TerminalSendParams,
    ) -> BoxFuture<'_, Result<SendResult, CoreError>>;

    fn terminal_keys(
        &self,
        terminal: &str,
        keys: Vec<String>,
    ) -> BoxFuture<'_, Result<KeysResult, CoreError>>;

    fn terminal_interrupt(
        &self,
        terminal: &str,
        timeout: Option<f64>,
    ) -> BoxFuture<'_, Result<InterruptResult, CoreError>>;

    fn terminal_kill(&self, terminal: &str) -> BoxFuture<'_, Result<Terminal, CoreError>>;

    fn terminal_remove(&self, terminal: &str) -> BoxFuture<'_, Result<RemoveResult, CoreError>>;

    fn terminal_keep(
        &self,
        terminal: &str,
        keep: bool,
    ) -> BoxFuture<'_, Result<Terminal, CoreError>>;

    fn terminal_wait(
        &self,
        params: &TerminalWaitParams,
    ) -> BoxFuture<'_, Result<WaitResult, CoreError>>;

    fn terminal_put(
        &self,
        params: &TerminalPutParams,
    ) -> BoxFuture<'_, Result<PutResult, CoreError>>;

    fn terminal_put_begin(
        &self,
        params: &TerminalPutBeginParams,
    ) -> BoxFuture<'_, Result<PutBeginResult, CoreError>>;

    fn terminal_put_chunk(
        &self,
        params: &TerminalPutChunkParams,
    ) -> BoxFuture<'_, Result<PutPieceResult, CoreError>>;

    fn terminal_put_finish(&self, transfer: &str) -> BoxFuture<'_, Result<PutResult, CoreError>>;

    fn terminal_put_abort(&self, transfer: &str) -> BoxFuture<'_, Result<(), CoreError>>;

    fn terminal_label(
        &self,
        terminal: &str,
        labels: BTreeMap<String, String>,
    ) -> BoxFuture<'_, Result<Terminal, CoreError>>;

    fn terminal_read(
        &self,
        params: &TerminalReadParams,
    ) -> BoxFuture<'_, Result<ReadResult, CoreError>>;

    fn doc_get(
        &self,
        name: &str,
        on: Option<&str>,
    ) -> BoxFuture<'_, Result<DocGetResult, CoreError>>;

    fn doc_set(
        &self,
        name: &str,
        value: Value,
        version: u64,
        on: Option<&str>,
    ) -> BoxFuture<'_, Result<DocSetResult, CoreError>>;

    fn machine_list(&self) -> BoxFuture<'_, Result<MachineListResult, CoreError>>;

    fn machine_add(
        &self,
        params: &MachineAddParams,
    ) -> BoxFuture<'_, Result<Machine, CoreError>>;

    fn machine_remove(&self, machine: &str) -> BoxFuture<'_, Result<RemoveResult, CoreError>>;

    fn machine_exec_cancellable(
        &self,
        params: &MachineExecParams,
    ) -> Result<CancellableCall<ExecResult>, CoreError>;

    fn machine_exec(
        &self,
        params: &MachineExecParams,
    ) -> BoxFuture<'_, Result<ExecResult, CoreError>> {
        let timeout = Duration::from_secs_f64(params.timeout.unwrap_or(30.0).max(1.0));
        match self.machine_exec_cancellable(params) {
            Ok(call) => Box::pin(async move { call.wait(timeout).await }),
            Err(err) => Box::pin(async move { Err(err) }),
        }
    }

    fn file_read_cancellable(
        &self,
        params: &FileReadParams,
    ) -> Result<CancellableCall<FileReadResult>, CoreError>;

    fn file_read(
        &self,
        params: &FileReadParams,
    ) -> BoxFuture<'_, Result<FileReadResult, CoreError>> {
        match self.file_read_cancellable(params) {
            Ok(call) => Box::pin(async move { call.wait(Duration::from_secs(15)).await }),
            Err(err) => Box::pin(async move { Err(err) }),
        }
    }

    fn templates_list(&self) -> BoxFuture<'_, Result<TemplatesResult, CoreError>>;

    fn server_status(&self) -> BoxFuture<'_, Result<StatusResult, CoreError>>;

    fn server_stop(&self) -> BoxFuture<'_, Result<StopResult, CoreError>>;
}

// ---- ProtocolCoreTransport ----

struct ProtocolAttachedSink {
    client: ProtocolClient,
    channel: u32,
    automatic_input: bool,
    tx_cmd: mpsc::UnboundedSender<ProtocolSinkCmd>,
}

enum ProtocolSinkCmd {
    Input(Vec<u8>),
    AutomaticInput(Vec<u8>),
    Resize(u16, u16),
    Focus(bool),
    Facts(Display),
    Detach,
}

impl AttachedSink for ProtocolAttachedSink {
    fn send_input(&self, bytes: &[u8]) -> Result<(), CoreError> {
        self.tx_cmd
            .send(ProtocolSinkCmd::Input(bytes.to_vec()))
            .map_err(|_| CoreError::Protocol(ProtocolError::Closed))
    }

    fn send_automatic_input(&self, bytes: &[u8]) -> Result<(), CoreError> {
        if !self.automatic_input {
            return Ok(());
        }
        self.tx_cmd
            .send(ProtocolSinkCmd::AutomaticInput(bytes.to_vec()))
            .map_err(|_| CoreError::Protocol(ProtocolError::Closed))
    }

    fn resize(&self, cols: u16, rows: u16) -> Result<(), CoreError> {
        self.tx_cmd
            .send(ProtocolSinkCmd::Resize(cols, rows))
            .map_err(|_| CoreError::Protocol(ProtocolError::Closed))
    }

    fn focus(&self, focused: bool) -> Result<(), CoreError> {
        self.tx_cmd
            .send(ProtocolSinkCmd::Focus(focused))
            .map_err(|_| CoreError::Protocol(ProtocolError::Closed))
    }

    fn send_facts(&self, display: &Display) -> Result<(), CoreError> {
        self.tx_cmd
            .send(ProtocolSinkCmd::Facts(display.clone()))
            .map_err(|_| CoreError::Protocol(ProtocolError::Closed))
    }

    fn detach(&self) -> Result<(), CoreError> {
        let _ = self.tx_cmd.send(ProtocolSinkCmd::Detach);
        let _ = (&self.client, self.channel);
        Ok(())
    }
}

/// Real `CoreTransport` backed by `anywhere_protocol::ProtocolClient`.
#[derive(Clone)]
pub struct ProtocolCoreTransport {
    client: ProtocolClient,
}

impl ProtocolCoreTransport {
    pub fn from_client(client: ProtocolClient) -> Self {
        Self { client }
    }

    pub fn client(&self) -> &ProtocolClient {
        &self.client
    }

    /// Connects to a remote `herdr-core` over an established SSH connection (`open_herdr_core`).
    pub async fn connect_ssh(
        conn: &SshConnection,
        options: &BootstrapOptions,
        handshake: HandshakeConfig,
    ) -> Result<Self, CoreError> {
        let bridge = conn.open_herdr_core(options).await?;
        let (reader, writer) = tokio::io::split(bridge);
        let client = ProtocolClient::connect(reader, writer, handshake).await?;
        Ok(Self { client })
    }

    /// Connects over any bidirectional async stream pair.
    pub async fn connect_stream<R, W>(
        reader: R,
        writer: W,
        handshake: HandshakeConfig,
    ) -> Result<Self, CoreError>
    where
        R: AsyncRead + Unpin + Send + 'static,
        W: AsyncWrite + Unpin + Send + 'static,
    {
        let client = ProtocolClient::connect(reader, writer, handshake).await?;
        Ok(Self { client })
    }

    /// Connects directly to a local Unix domain socket serving `herdr-core` (for isolated tests).
    #[cfg(unix)]
    pub async fn connect_local_uds(
        socket_path: &Path,
        handshake: HandshakeConfig,
    ) -> Result<Self, CoreError> {
        let stream = tokio::net::UnixStream::connect(socket_path).await?;
        let (reader, writer) = stream.into_split();
        let client = ProtocolClient::connect(reader, writer, handshake).await?;
        Ok(Self { client })
    }

    fn wrap_pending<R: DeserializeOwned + Send + 'static>(
        &self,
        pending: PendingCall,
        default_timeout: Duration,
    ) -> CancellableCall<R> {
        let req_id = pending.request_id();
        let client_for_cancel = self.client.clone();
        CancellableCall::new(
            async move { Ok(pending.wait::<R>(default_timeout).await?) },
            Some(Box::new(move || {
                let _ = client_for_cancel.cancel_request(req_id);
            })),
        )
    }
}

impl CoreTransport for ProtocolCoreTransport {
    fn hello(&self) -> &HelloResult {
        self.client.hello()
    }

    fn capabilities(&self) -> &Capabilities {
        self.client.capabilities()
    }

    fn is_closed(&self) -> bool {
        self.client.is_closed()
    }

    fn last_inbound_elapsed_ms(&self) -> u64 {
        self.client.last_inbound_at().elapsed().as_millis() as u64
    }

    fn open_events(
        &self,
        params: EventsSubscribeParams,
    ) -> BoxFuture<'_, Result<EventStreamHandle, CoreError>> {
        let client = self.client.clone();
        Box::pin(async move {
            let mut sub = client.events_subscribe(&params).await?;
            let snapshot = sub.take_snapshot();
            let (tx, rx) = mpsc::unbounded_channel();
            let (stop_tx, mut stop_rx) = oneshot::channel::<()>();
            tokio::spawn(async move {
                loop {
                    tokio::select! {
                        biased;
                        _ = &mut stop_rx => {
                            let _ = sub.close();
                            break;
                        }
                        maybe = sub.next() => match maybe {
                            Some(Ok(ev)) => {
                                if tx.send(Ok(ev)).is_err() {
                                    let _ = sub.close();
                                    break;
                                }
                            }
                            Some(Err(err)) => {
                                let _ = tx.send(Err(CoreError::Protocol(err)));
                            }
                            None => break,
                        }
                    }
                }
            });
            Ok(EventStreamHandle::new(
                snapshot,
                rx,
                Some(Box::new(move || {
                    let _ = stop_tx.send(());
                })),
            ))
        })
    }

    fn attach_terminal(
        &self,
        params: &TerminalAttachParams,
    ) -> BoxFuture<'_, Result<AttachedStreamHandle, CoreError>> {
        let client = self.client.clone();
        let params = params.clone();
        Box::pin(async move {
            let mut attached = client.terminal_attach(&params).await?;
            let channel = attached.channel();
            let terminal = attached.terminal().clone();
            let resize_notifications = attached.resize_notifications();
            let automatic_input = attached.supports_automatic_input();

            let (ev_tx, ev_rx) = mpsc::unbounded_channel();
            let (cmd_tx, mut cmd_rx) = mpsc::unbounded_channel::<ProtocolSinkCmd>();
            let sink = Arc::new(ProtocolAttachedSink {
                client: client.clone(),
                channel,
                automatic_input,
                tx_cmd: cmd_tx,
            });

            tokio::spawn(async move {
                loop {
                    tokio::select! {
                        cmd = cmd_rx.recv() => match cmd {
                            Some(ProtocolSinkCmd::Input(bytes)) => {
                                let _ = attached.send_input(&bytes);
                            }
                            Some(ProtocolSinkCmd::AutomaticInput(bytes)) => {
                                let _ = attached.send_automatic_input(&bytes);
                            }
                            Some(ProtocolSinkCmd::Resize(c, r)) => {
                                let _ = attached.resize(c, r);
                            }
                            Some(ProtocolSinkCmd::Focus(f)) => {
                                let _ = attached.focus(f);
                            }
                            Some(ProtocolSinkCmd::Facts(d)) => {
                                let _ = attached.send_facts(&d);
                            }
                            Some(ProtocolSinkCmd::Detach) | None => {
                                let _ = attached.detach();
                                break;
                            }
                        },
                        ev = attached.recv() => match ev {
                            Some(item) => {
                                let done = matches!(item, TerminalStreamEvent::Closed(_) | TerminalStreamEvent::Lost);
                                if ev_tx.send(item).is_err() || done {
                                    break;
                                }
                            }
                            None => break,
                        }
                    }
                }
            });

            Ok(AttachedStreamHandle::new(
                AttachResult {
                    channel,
                    terminal,
                    resize_notifications,
                    automatic_input,
                },
                automatic_input,
                ev_rx,
                sink,
            ))
        })
    }

    fn terminal_list(
        &self,
        params: &TerminalListParams,
    ) -> BoxFuture<'_, Result<ListResult, CoreError>> {
        let client = self.client.clone();
        let params = params.clone();
        Box::pin(async move { Ok(client.terminal_list(&params).await?) })
    }

    fn terminal_get(&self, terminal: &str) -> BoxFuture<'_, Result<Terminal, CoreError>> {
        let client = self.client.clone();
        let terminal = terminal.to_owned();
        Box::pin(async move { Ok(client.terminal_get(&terminal).await?) })
    }

    fn terminal_run(
        &self,
        params: &TerminalRunParams,
    ) -> BoxFuture<'_, Result<RunResult, CoreError>> {
        let client = self.client.clone();
        let params = params.clone();
        Box::pin(async move { Ok(client.terminal_run(&params).await?) })
    }

    fn terminal_send(
        &self,
        params: &TerminalSendParams,
    ) -> BoxFuture<'_, Result<SendResult, CoreError>> {
        let client = self.client.clone();
        let params = params.clone();
        Box::pin(async move { Ok(client.terminal_send(&params).await?) })
    }

    fn terminal_keys(
        &self,
        terminal: &str,
        keys: Vec<String>,
    ) -> BoxFuture<'_, Result<KeysResult, CoreError>> {
        let client = self.client.clone();
        let terminal = terminal.to_owned();
        Box::pin(async move { Ok(client.terminal_keys(&terminal, keys).await?) })
    }

    fn terminal_interrupt(
        &self,
        terminal: &str,
        timeout: Option<f64>,
    ) -> BoxFuture<'_, Result<InterruptResult, CoreError>> {
        let client = self.client.clone();
        let terminal = terminal.to_owned();
        Box::pin(async move { Ok(client.terminal_interrupt(&terminal, timeout).await?) })
    }

    fn terminal_kill(&self, terminal: &str) -> BoxFuture<'_, Result<Terminal, CoreError>> {
        let client = self.client.clone();
        let terminal = terminal.to_owned();
        Box::pin(async move { Ok(client.terminal_kill(&terminal).await?) })
    }

    fn terminal_remove(&self, terminal: &str) -> BoxFuture<'_, Result<RemoveResult, CoreError>> {
        let client = self.client.clone();
        let terminal = terminal.to_owned();
        Box::pin(async move { Ok(client.terminal_rm(&terminal).await?) })
    }

    fn terminal_keep(
        &self,
        terminal: &str,
        keep: bool,
    ) -> BoxFuture<'_, Result<Terminal, CoreError>> {
        let client = self.client.clone();
        let terminal = terminal.to_owned();
        Box::pin(async move { Ok(client.terminal_keep(&terminal, keep).await?) })
    }

    fn terminal_wait(
        &self,
        params: &TerminalWaitParams,
    ) -> BoxFuture<'_, Result<WaitResult, CoreError>> {
        let client = self.client.clone();
        let params = params.clone();
        Box::pin(async move { Ok(client.terminal_wait(&params).await?) })
    }

    fn terminal_put(
        &self,
        params: &TerminalPutParams,
    ) -> BoxFuture<'_, Result<PutResult, CoreError>> {
        let client = self.client.clone();
        let params = params.clone();
        Box::pin(async move { Ok(client.terminal_put(&params).await?) })
    }

    fn terminal_put_begin(
        &self,
        params: &TerminalPutBeginParams,
    ) -> BoxFuture<'_, Result<PutBeginResult, CoreError>> {
        let client = self.client.clone();
        let params = params.clone();
        Box::pin(async move { Ok(client.terminal_put_begin(&params).await?) })
    }

    fn terminal_put_chunk(
        &self,
        params: &TerminalPutChunkParams,
    ) -> BoxFuture<'_, Result<PutPieceResult, CoreError>> {
        let client = self.client.clone();
        let params = params.clone();
        Box::pin(async move { Ok(client.terminal_put_chunk(&params).await?) })
    }

    fn terminal_put_finish(&self, transfer: &str) -> BoxFuture<'_, Result<PutResult, CoreError>> {
        let client = self.client.clone();
        let transfer = transfer.to_owned();
        Box::pin(async move { Ok(client.terminal_put_finish(&transfer).await?) })
    }

    fn terminal_put_abort(&self, transfer: &str) -> BoxFuture<'_, Result<(), CoreError>> {
        let client = self.client.clone();
        let transfer = transfer.to_owned();
        Box::pin(async move { Ok(client.terminal_put_abort(&transfer).await?) })
    }

    fn terminal_label(
        &self,
        terminal: &str,
        labels: BTreeMap<String, String>,
    ) -> BoxFuture<'_, Result<Terminal, CoreError>> {
        let client = self.client.clone();
        let terminal = terminal.to_owned();
        Box::pin(async move { Ok(client.terminal_label(&terminal, labels).await?) })
    }

    fn terminal_read(
        &self,
        params: &TerminalReadParams,
    ) -> BoxFuture<'_, Result<ReadResult, CoreError>> {
        let client = self.client.clone();
        let params = params.clone();
        Box::pin(async move { Ok(client.terminal_read(&params).await?) })
    }

    fn doc_get(
        &self,
        name: &str,
        on: Option<&str>,
    ) -> BoxFuture<'_, Result<DocGetResult, CoreError>> {
        let client = self.client.clone();
        let name = name.to_owned();
        let on = on.map(str::to_owned);
        Box::pin(async move { Ok(client.doc_get(&name, on.as_deref()).await?) })
    }

    fn doc_set(
        &self,
        name: &str,
        value: Value,
        version: u64,
        on: Option<&str>,
    ) -> BoxFuture<'_, Result<DocSetResult, CoreError>> {
        let client = self.client.clone();
        let name = name.to_owned();
        let on = on.map(str::to_owned);
        Box::pin(async move { Ok(client.doc_set(&name, value, version, on.as_deref()).await?) })
    }

    fn machine_list(&self) -> BoxFuture<'_, Result<MachineListResult, CoreError>> {
        let client = self.client.clone();
        Box::pin(async move { Ok(client.machine_list().await?) })
    }

    fn machine_add(
        &self,
        params: &MachineAddParams,
    ) -> BoxFuture<'_, Result<Machine, CoreError>> {
        let client = self.client.clone();
        let params = params.clone();
        Box::pin(async move { Ok(client.machine_add(&params).await?) })
    }

    fn machine_remove(&self, machine: &str) -> BoxFuture<'_, Result<RemoveResult, CoreError>> {
        let client = self.client.clone();
        let machine = machine.to_owned();
        Box::pin(async move { Ok(client.machine_rm(&machine).await?) })
    }

    fn machine_exec_cancellable(
        &self,
        params: &MachineExecParams,
    ) -> Result<CancellableCall<ExecResult>, CoreError> {
        let pending = self.client.start_call("machine.exec", params)?;
        let timeout = Duration::from_secs_f64(params.timeout.unwrap_or(30.0).max(1.0));
        Ok(self.wrap_pending(pending, timeout))
    }

    fn file_read_cancellable(
        &self,
        params: &FileReadParams,
    ) -> Result<CancellableCall<FileReadResult>, CoreError> {
        let pending = self.client.start_call("file.read", params)?;
        Ok(self.wrap_pending(pending, Duration::from_secs(15)))
    }

    fn templates_list(&self) -> BoxFuture<'_, Result<TemplatesResult, CoreError>> {
        let client = self.client.clone();
        Box::pin(async move { Ok(client.templates_list().await?) })
    }

    fn server_status(&self) -> BoxFuture<'_, Result<StatusResult, CoreError>> {
        let client = self.client.clone();
        Box::pin(async move { Ok(client.server_status().await?) })
    }

    fn server_stop(&self) -> BoxFuture<'_, Result<StopResult, CoreError>> {
        let client = self.client.clone();
        Box::pin(async move { Ok(client.server_stop().await?) })
    }
}

// ---- FakeCoreTransport (deterministic offline test double) ----

/// Type alias for programmable `machine.exec` handlers in `FakeCoreTransport`.
pub type FakeExecHandler =
    Arc<dyn Fn(&MachineExecParams) -> Result<ExecResult, CoreError> + Send + Sync>;

/// Type alias for programmable `file.read` handlers in `FakeCoreTransport`.
pub type FakeFileReadHandler =
    Arc<dyn Fn(&FileReadParams) -> Result<FileReadResult, CoreError> + Send + Sync>;

/// Recorded outbound terminal input frame in `FakeCoreTransport`.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct FakeRecordedInput {
    pub terminal: String,
    pub automatic: bool,
    pub bytes: Vec<u8>,
}

/// Recorded upload transfer in `FakeCoreTransport`.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct FakeRecordedPut {
    pub terminal: String,
    pub name: String,
    pub data: Vec<u8>,
    pub chunked: bool,
}

#[derive(Default)]
struct FakeInner {
    terminals: BTreeMap<String, Terminal>,
    docs: HashMap<String, (Value, u64)>,
    machines: Vec<MachineView>,
    templates: Vec<TemplateInfo>,
    event_subs: Vec<mpsc::UnboundedSender<Result<EventNotification, CoreError>>>,
    attach_streams: HashMap<String, Vec<mpsc::UnboundedSender<TerminalStreamEvent>>>,
    attach_history: Vec<TerminalAttachParams>,
    sent_inputs: Vec<FakeRecordedInput>,
    sent_resizes: Vec<(String, u16, u16)>,
    sent_labels: Vec<(String, BTreeMap<String, String>)>,
    sent_sends: Vec<TerminalSendParams>,
    sent_keys: Vec<(String, Vec<String>)>,
    recorded_puts: Vec<FakeRecordedPut>,
    active_transfers: HashMap<String, (String, String, Vec<u8>)>,
    exec_handler: Option<FakeExecHandler>,
    file_read_handler: Option<FakeFileReadHandler>,
    exec_delay: Duration,
    inject_doc_conflict_once: bool,
    attach_automatic_input_reply: bool,
    seq: u64,
    next_term_num: u64,
    active_execs: usize,
    peak_execs: usize,
}

/// Configurable in-memory `CoreTransport` for offline unit and integration tests.
pub struct FakeCoreTransport {
    hello: HelloResult,
    capabilities: Capabilities,
    closed: AtomicBool,
    cancelled: Arc<AtomicUsize>,
    next_channel: AtomicU32,
    last_inbound: Mutex<Instant>,
    inner: Arc<Mutex<FakeInner>>,
}

struct FakeAttachedSink {
    terminal: String,
    inner: Arc<Mutex<FakeInner>>,
}

impl AttachedSink for FakeAttachedSink {
    fn send_input(&self, bytes: &[u8]) -> Result<(), CoreError> {
        self.inner.lock().unwrap().sent_inputs.push(FakeRecordedInput {
            terminal: self.terminal.clone(),
            automatic: false,
            bytes: bytes.to_vec(),
        });
        Ok(())
    }

    fn send_automatic_input(&self, bytes: &[u8]) -> Result<(), CoreError> {
        self.inner.lock().unwrap().sent_inputs.push(FakeRecordedInput {
            terminal: self.terminal.clone(),
            automatic: true,
            bytes: bytes.to_vec(),
        });
        Ok(())
    }

    fn resize(&self, cols: u16, rows: u16) -> Result<(), CoreError> {
        let mut inner = self.inner.lock().unwrap();
        inner.sent_resizes.push((self.terminal.clone(), cols, rows));
        if let Some(term) = inner.terminals.get_mut(&self.terminal) {
            term.cols = cols;
            term.rows = rows;
        }
        Ok(())
    }

    fn focus(&self, _focused: bool) -> Result<(), CoreError> {
        Ok(())
    }

    fn send_facts(&self, _display: &Display) -> Result<(), CoreError> {
        Ok(())
    }

    fn detach(&self) -> Result<(), CoreError> {
        Ok(())
    }
}

impl FakeCoreTransport {
    pub fn new(core_id: &str, core_name: &str) -> Self {
        Self::with_features(
            core_id,
            core_name,
            &[
                FEATURE_FRAMED,
                FEATURE_ATTACH,
                FEATURE_EVENTS,
                FEATURE_STATUS,
                FEATURE_SHELL,
                FEATURE_RESIZE_NOTIFICATIONS,
                FEATURE_AUTOMATIC_INPUT,
                FEATURE_PUT_CHUNKS,
            ],
            true,
        )
    }

    pub fn with_features(
        core_id: &str,
        core_name: &str,
        features: &[&str],
        attach_automatic_input_reply: bool,
    ) -> Self {
        let hello = HelloResult {
            generation: PROTOCOL_GENERATION,
            version: "0.1.22".into(),
            core: CoreInfo {
                id: core_id.to_owned(),
                name: core_name.to_owned(),
            },
            framed: true,
            methods: REQUIRED_METHODS.iter().map(|s| (*s).to_owned()).collect(),
            features: features.iter().map(|s| (*s).to_owned()).collect(),
            keeps_running_after_logout: Some(true),
            logout_linger_user: None,
            login_session: None,
        };
        let capabilities = negotiate_capabilities(&hello, REQUIRED_METHODS)
            .expect("fake hello must negotiate valid capabilities");
        Self {
            hello,
            capabilities,
            closed: AtomicBool::new(false),
            cancelled: Arc::new(AtomicUsize::new(0)),
            next_channel: AtomicU32::new(1),
            last_inbound: Mutex::new(Instant::now()),
            inner: Arc::new(Mutex::new(FakeInner {
                attach_automatic_input_reply,
                next_term_num: 1,
                ..Default::default()
            })),
        }
    }

    pub fn with_logout_linger(
        mut self,
        keeps_running_after_logout: Option<bool>,
        linger_user: Option<String>,
    ) -> Self {
        self.hello.keeps_running_after_logout = keeps_running_after_logout;
        self.hello.logout_linger_user = linger_user.clone();
        self.capabilities.keeps_running_after_logout = keeps_running_after_logout;
        self.capabilities.logout_linger_user = linger_user;
        self
    }

    pub fn set_closed(&self, closed: bool) {
        self.closed.store(closed, Ordering::SeqCst);
    }

    pub fn set_exec_delay(&self, delay: Duration) {
        self.inner.lock().unwrap().exec_delay = delay;
    }

    pub fn set_exec_handler(&self, handler: FakeExecHandler) {
        self.inner.lock().unwrap().exec_handler = Some(handler);
    }

    pub fn set_file_read_handler(&self, handler: FakeFileReadHandler) {
        self.inner.lock().unwrap().file_read_handler = Some(handler);
    }

    pub fn set_doc(&self, name: &str, value: Value, version: u64) {
        self.inner
            .lock()
            .unwrap()
            .docs
            .insert(name.to_owned(), (value, version));
    }

    pub fn set_doc_conflict_once(&self, conflict: bool) {
        self.inner.lock().unwrap().inject_doc_conflict_once = conflict;
    }

    pub fn insert_terminal(&self, terminal: Terminal) {
        self.inner
            .lock()
            .unwrap()
            .terminals
            .insert(terminal.address.clone(), terminal);
    }

    pub fn set_machines(&self, machines: Vec<MachineView>) {
        self.inner.lock().unwrap().machines = machines;
    }

    pub fn set_templates(&self, templates: Vec<TemplateInfo>) {
        self.inner.lock().unwrap().templates = templates;
    }

    pub fn push_event(&self, notification: EventNotification) {
        *self.last_inbound.lock().unwrap() = Instant::now();
        let mut inner = self.inner.lock().unwrap();
        inner.event_subs.retain(|tx| tx.send(Ok(notification.clone())).is_ok());
    }

    pub fn push_terminal_event(&self, terminal: &str, event: TerminalStreamEvent) {
        *self.last_inbound.lock().unwrap() = Instant::now();
        let mut inner = self.inner.lock().unwrap();
        if let Some(subs) = inner.attach_streams.get_mut(terminal) {
            subs.retain(|tx| tx.send(event.clone()).is_ok());
        }
    }

    pub fn cancelled_count(&self) -> usize {
        self.cancelled.load(Ordering::SeqCst)
    }

    pub fn peak_concurrent_execs(&self) -> usize {
        self.inner.lock().unwrap().peak_execs
    }

    pub fn recorded_attach_params(&self) -> Vec<TerminalAttachParams> {
        self.inner.lock().unwrap().attach_history.clone()
    }

    pub fn recorded_inputs(&self) -> Vec<FakeRecordedInput> {
        self.inner.lock().unwrap().sent_inputs.clone()
    }

    pub fn recorded_resizes(&self) -> Vec<(String, u16, u16)> {
        self.inner.lock().unwrap().sent_resizes.clone()
    }

    pub fn recorded_labels(&self) -> Vec<(String, BTreeMap<String, String>)> {
        self.inner.lock().unwrap().sent_labels.clone()
    }

    pub fn recorded_sends(&self) -> Vec<TerminalSendParams> {
        self.inner.lock().unwrap().sent_sends.clone()
    }

    pub fn recorded_keys(&self) -> Vec<(String, Vec<String>)> {
        self.inner.lock().unwrap().sent_keys.clone()
    }

    pub fn recorded_puts(&self) -> Vec<FakeRecordedPut> {
        self.inner.lock().unwrap().recorded_puts.clone()
    }

    pub fn live_terminal_addresses(&self) -> Vec<String> {
        self.inner.lock().unwrap().terminals.keys().cloned().collect()
    }
}

pub fn make_test_terminal(address: &str, cwd: &str, argv: Vec<&str>) -> Terminal {
    Terminal {
        address: address.to_owned(),
        name: None,
        labels: BTreeMap::new(),
        argv: argv.into_iter().map(str::to_owned).collect(),
        cwd: cwd.to_owned(),
        identity: String::new(),
        state: "live".into(),
        pid: Some(100),
        exit_code: None,
        signal: None,
        reason: None,
        created_ms: 1_000,
        finished_ms: None,
        screen: "exact".into(),
        cols: 120,
        rows: 36,
        title: String::new(),
        keep: true,
        rm: false,
        parent: None,
        notify: false,
        die_with_parent: false,
        template: None,
        first_message: None,
        submit: None,
        stop: None,
        paste_gap_ms: None,
        status: None,
        status_ms: None,
        records: BTreeMap::new(),
        reported: false,
        turn: 0,
        foreground: None,
    }
}

impl CoreTransport for FakeCoreTransport {
    fn hello(&self) -> &HelloResult {
        &self.hello
    }

    fn capabilities(&self) -> &Capabilities {
        &self.capabilities
    }

    fn is_closed(&self) -> bool {
        self.closed.load(Ordering::SeqCst)
    }

    fn last_inbound_elapsed_ms(&self) -> u64 {
        self.last_inbound.lock().unwrap().elapsed().as_millis() as u64
    }

    fn open_events(
        &self,
        _params: EventsSubscribeParams,
    ) -> BoxFuture<'_, Result<EventStreamHandle, CoreError>> {
        let mut inner = self.inner.lock().unwrap();
        let (tx, rx) = mpsc::unbounded_channel();
        inner.event_subs.push(tx);
        let snap = SubscribeResult {
            seq: inner.seq,
            terminals: inner.terminals.values().cloned().collect(),
            channel: Some(self.next_channel.fetch_add(1, Ordering::Relaxed)),
        };
        Box::pin(async move { Ok(EventStreamHandle::new(snap, rx, None)) })
    }

    fn attach_terminal(
        &self,
        params: &TerminalAttachParams,
    ) -> BoxFuture<'_, Result<AttachedStreamHandle, CoreError>> {
        let mut inner = self.inner.lock().unwrap();
        inner.attach_history.push(params.clone());
        let Some(mut term) = inner.terminals.get(&params.terminal).cloned() else {
            return Box::pin(async { Err(CoreError::TerminalNotFound("unknown terminal".into())) });
        };
        if !params.observe && !params.resumed {
            term.cols = params.cols;
            term.rows = params.rows;
            inner.terminals.insert(term.address.clone(), term.clone());
        }
        let (tx, rx) = mpsc::unbounded_channel();
        inner
            .attach_streams
            .entry(params.terminal.clone())
            .or_default()
            .push(tx);
        let auto_reply =
            self.capabilities.supports_automatic_input() && inner.attach_automatic_input_reply;
        let channel = self.next_channel.fetch_add(1, Ordering::Relaxed);
        let sink = Arc::new(FakeAttachedSink {
            terminal: params.terminal.clone(),
            inner: Arc::clone(&self.inner),
        });
        let result = AttachResult {
            channel,
            terminal: term,
            resize_notifications: params.resize_notifications,
            automatic_input: inner.attach_automatic_input_reply,
        };
        Box::pin(async move { Ok(AttachedStreamHandle::new(result, auto_reply, rx, sink)) })
    }

    fn terminal_list(
        &self,
        params: &TerminalListParams,
    ) -> BoxFuture<'_, Result<ListResult, CoreError>> {
        let inner = self.inner.lock().unwrap();
        let terminals = inner
            .terminals
            .values()
            .filter(|t| params.all || t.state == "live")
            .cloned()
            .collect();
        let machines = inner.machines.clone();
        Box::pin(async move {
            Ok(ListResult {
                terminals,
                hidden_finished: 0,
                machines,
            })
        })
    }

    fn terminal_get(&self, terminal: &str) -> BoxFuture<'_, Result<Terminal, CoreError>> {
        let res = self
            .inner
            .lock()
            .unwrap()
            .terminals
            .get(terminal)
            .cloned()
            .ok_or_else(|| CoreError::TerminalNotFound(terminal.to_owned()));
        Box::pin(async move { res })
    }

    fn terminal_run(
        &self,
        params: &TerminalRunParams,
    ) -> BoxFuture<'_, Result<RunResult, CoreError>> {
        let mut inner = self.inner.lock().unwrap();
        let num = inner.next_term_num;
        inner.next_term_num += 1;
        let addr = format!("t{num}");
        let mut term = make_test_terminal(
            &addr,
            params.cwd.as_deref().unwrap_or("/tmp"),
            params.argv.iter().map(String::as_str).collect(),
        );
        term.name = params.name.clone();
        term.labels = params.labels.clone();
        term.parent = params.parent.clone();
        term.keep = params.keep;
        if let Some(sz) = params.size {
            term.cols = sz.cols;
            term.rows = sz.rows;
        }
        inner.terminals.insert(addr, term.clone());
        Box::pin(async move {
            Ok(RunResult {
                terminal: term,
                output: None,
                wait: None,
            })
        })
    }

    fn terminal_send(
        &self,
        params: &TerminalSendParams,
    ) -> BoxFuture<'_, Result<SendResult, CoreError>> {
        let mut inner = self.inner.lock().unwrap();
        inner.sent_sends.push(params.clone());
        let turn = inner
            .terminals
            .get(&params.terminal)
            .map(|t| t.turn)
            .unwrap_or(0);
        Box::pin(async move {
            Ok(SendResult {
                started: Some(true),
                status: Some("working".into()),
                turn,
                wait: None,
            })
        })
    }

    fn terminal_keys(
        &self,
        terminal: &str,
        keys: Vec<String>,
    ) -> BoxFuture<'_, Result<KeysResult, CoreError>> {
        let mut inner = self.inner.lock().unwrap();
        inner.sent_keys.push((terminal.to_owned(), keys));
        let turn = inner.terminals.get(terminal).map(|t| t.turn).unwrap_or(0);
        Box::pin(async move {
            Ok(KeysResult {
                status: None,
                turn,
            })
        })
    }

    fn terminal_interrupt(
        &self,
        _terminal: &str,
        _timeout: Option<f64>,
    ) -> BoxFuture<'_, Result<InterruptResult, CoreError>> {
        Box::pin(async {
            Ok(InterruptResult {
                outcome: "sent".into(),
                key: "ctrl+c".into(),
            })
        })
    }

    fn terminal_kill(&self, terminal: &str) -> BoxFuture<'_, Result<Terminal, CoreError>> {
        let mut inner = self.inner.lock().unwrap();
        let res = if let Some(term) = inner.terminals.get_mut(terminal) {
            term.state = "finished".into();
            Ok(term.clone())
        } else {
            Err(CoreError::TerminalNotFound(terminal.to_owned()))
        };
        Box::pin(async move { res })
    }

    fn terminal_remove(&self, terminal: &str) -> BoxFuture<'_, Result<RemoveResult, CoreError>> {
        let mut inner = self.inner.lock().unwrap();
        inner.terminals.remove(terminal);
        let removed = terminal.to_owned();
        Box::pin(async move { Ok(RemoveResult { removed }) })
    }

    fn terminal_keep(
        &self,
        terminal: &str,
        keep: bool,
    ) -> BoxFuture<'_, Result<Terminal, CoreError>> {
        let mut inner = self.inner.lock().unwrap();
        let res = if let Some(term) = inner.terminals.get_mut(terminal) {
            term.keep = keep;
            Ok(term.clone())
        } else {
            Err(CoreError::TerminalNotFound(terminal.to_owned()))
        };
        Box::pin(async move { res })
    }

    fn terminal_wait(
        &self,
        params: &TerminalWaitParams,
    ) -> BoxFuture<'_, Result<WaitResult, CoreError>> {
        let terminal = params.terminal.clone().unwrap_or_default();
        Box::pin(async move {
            Ok(WaitResult {
                terminal,
                ended: false,
                reason: "timeout".into(),
                status: None,
                exit_code: None,
                signal: None,
                turn: 0,
                from: None,
                children: Vec::new(),
            })
        })
    }

    fn terminal_put(
        &self,
        params: &TerminalPutParams,
    ) -> BoxFuture<'_, Result<PutResult, CoreError>> {
        let bytes = base64::engine::general_purpose::STANDARD
            .decode(&params.data)
            .unwrap_or_default();
        let len = bytes.len();
        let path = format!("/tmp/herdr-put/{}", params.name);
        self.inner.lock().unwrap().recorded_puts.push(FakeRecordedPut {
            terminal: params.terminal.clone(),
            name: params.name.clone(),
            data: bytes,
            chunked: false,
        });
        Box::pin(async move { Ok(PutResult { path, bytes: len }) })
    }

    fn terminal_put_begin(
        &self,
        params: &TerminalPutBeginParams,
    ) -> BoxFuture<'_, Result<PutBeginResult, CoreError>> {
        self.inner.lock().unwrap().active_transfers.insert(
            params.transfer.clone(),
            (params.terminal.clone(), params.name.clone(), Vec::with_capacity(params.bytes)),
        );
        let transfer = params.transfer.clone();
        Box::pin(async move { Ok(PutBeginResult { transfer }) })
    }

    fn terminal_put_chunk(
        &self,
        params: &TerminalPutChunkParams,
    ) -> BoxFuture<'_, Result<PutPieceResult, CoreError>> {
        let decoded = base64::engine::general_purpose::STANDARD
            .decode(&params.data)
            .unwrap_or_default();
        let len = decoded.len();
        let mut inner = self.inner.lock().unwrap();
        if let Some((_, _, buf)) = inner.active_transfers.get_mut(&params.transfer) {
            buf.extend_from_slice(&decoded);
        }
        Box::pin(async move { Ok(PutPieceResult { bytes: len }) })
    }

    fn terminal_put_finish(&self, transfer: &str) -> BoxFuture<'_, Result<PutResult, CoreError>> {
        let mut inner = self.inner.lock().unwrap();
        let Some((terminal, name, data)) = inner.active_transfers.remove(transfer) else {
            return Box::pin(async { Err(CoreError::InvalidOperation("missing transfer".into())) });
        };
        let len = data.len();
        let path = format!("/tmp/herdr-put/{name}");
        inner.recorded_puts.push(FakeRecordedPut {
            terminal,
            name,
            data,
            chunked: true,
        });
        Box::pin(async move { Ok(PutResult { path, bytes: len }) })
    }

    fn terminal_put_abort(&self, transfer: &str) -> BoxFuture<'_, Result<(), CoreError>> {
        self.inner.lock().unwrap().active_transfers.remove(transfer);
        Box::pin(async { Ok(()) })
    }

    fn terminal_label(
        &self,
        terminal: &str,
        labels: BTreeMap<String, String>,
    ) -> BoxFuture<'_, Result<Terminal, CoreError>> {
        let mut inner = self.inner.lock().unwrap();
        inner
            .sent_labels
            .push((terminal.to_owned(), labels.clone()));
        let res = if let Some(term) = inner.terminals.get_mut(terminal) {
            for (k, v) in labels {
                if v.is_empty() {
                    term.labels.remove(&k);
                } else {
                    term.labels.insert(k, v);
                }
            }
            Ok(term.clone())
        } else {
            Err(CoreError::TerminalNotFound(terminal.to_owned()))
        };
        Box::pin(async move { res })
    }

    fn terminal_read(
        &self,
        _params: &TerminalReadParams,
    ) -> BoxFuture<'_, Result<ReadResult, CoreError>> {
        Box::pin(async {
            Ok(ReadResult {
                text: String::new(),
                complete: true,
                how: "screen".into(),
                why: None,
            })
        })
    }

    fn doc_get(
        &self,
        name: &str,
        _on: Option<&str>,
    ) -> BoxFuture<'_, Result<DocGetResult, CoreError>> {
        let (value, version) = self
            .inner
            .lock()
            .unwrap()
            .docs
            .get(name)
            .cloned()
            .unwrap_or((Value::Null, 0));
        Box::pin(async move { Ok(DocGetResult { value, version }) })
    }

    fn doc_set(
        &self,
        name: &str,
        value: Value,
        version: u64,
        _on: Option<&str>,
    ) -> BoxFuture<'_, Result<DocSetResult, CoreError>> {
        let mut inner = self.inner.lock().unwrap();
        let current = inner.docs.get(name).map(|(_, v)| *v).unwrap_or(0);
        if inner.inject_doc_conflict_once {
            inner.inject_doc_conflict_once = false;
            return Box::pin(async {
                Err(CoreError::Protocol(ProtocolError::Rpc(RpcError {
                    code: -32000,
                    message: "document version conflict".into(),
                    data: Some(RpcErrorData {
                        kind: Some("conflict".into()),
                        hint: None,
                        extra: serde_json::Map::new(),
                    }),
                })))
            });
        }
        if version != current {
            return Box::pin(async {
                Err(CoreError::Protocol(ProtocolError::Rpc(RpcError {
                    code: -32000,
                    message: "document version conflict".into(),
                    data: Some(RpcErrorData {
                        kind: Some("conflict".into()),
                        hint: None,
                        extra: serde_json::Map::new(),
                    }),
                })))
            });
        }
        let next_ver = current + 1;
        inner.docs.insert(name.to_owned(), (value, next_ver));
        Box::pin(async move { Ok(DocSetResult { version: next_ver }) })
    }

    fn machine_list(&self) -> BoxFuture<'_, Result<MachineListResult, CoreError>> {
        let machines = self.inner.lock().unwrap().machines.clone();
        Box::pin(async move { Ok(MachineListResult { machines }) })
    }

    fn machine_add(
        &self,
        params: &MachineAddParams,
    ) -> BoxFuture<'_, Result<Machine, CoreError>> {
        let target = params.target.clone().unwrap_or_else(|| "box".into());
        let name = params.name.clone().unwrap_or_else(|| target.clone());
        let machine = Machine {
            name: name.clone(),
            target: target.clone(),
            id: format!("core-{name}"),
            host: target,
            version: "0.1.22".into(),
            session: params.session.clone(),
            temporary: params.temporary,
            via: params.via.is_some(),
            keeps_running_after_logout: Some(true),
            logout_linger_user: None,
        };
        Box::pin(async move { Ok(machine) })
    }

    fn machine_remove(&self, machine: &str) -> BoxFuture<'_, Result<RemoveResult, CoreError>> {
        let mut inner = self.inner.lock().unwrap();
        inner.machines.retain(|m| m.name != machine);
        let removed = machine.to_owned();
        Box::pin(async move { Ok(RemoveResult { removed }) })
    }

    fn machine_exec_cancellable(
        &self,
        params: &MachineExecParams,
    ) -> Result<CancellableCall<ExecResult>, CoreError> {
        let inner_arc = Arc::clone(&self.inner);
        let params = params.clone();
        let cancelled = Arc::clone(&self.cancelled);
        let delay = inner_arc.lock().unwrap().exec_delay;
        let handler = inner_arc.lock().unwrap().exec_handler.clone();

        Ok(CancellableCall::new(
            async move {
                {
                    let mut guard = inner_arc.lock().unwrap();
                    guard.active_execs += 1;
                    guard.peak_execs = guard.peak_execs.max(guard.active_execs);
                }
                struct ExecGuard(Arc<Mutex<FakeInner>>);
                impl Drop for ExecGuard {
                    fn drop(&mut self) {
                        let mut guard = self.0.lock().unwrap();
                        guard.active_execs = guard.active_execs.saturating_sub(1);
                    }
                }
                let _guard = ExecGuard(Arc::clone(&inner_arc));
                if !delay.is_zero() {
                    tokio::time::sleep(delay).await;
                }
                if let Some(h) = handler {
                    h(&params)
                } else {
                    Ok(ExecResult {
                        code: Some(0),
                        signal: None,
                        stdout: String::new(),
                        stderr: String::new(),
                        truncated: false,
                        timed_out: false,
                        ms: 1,
                    })
                }
            },
            Some(Box::new(move || {
                cancelled.fetch_add(1, Ordering::SeqCst);
            })),
        ))
    }

    fn file_read_cancellable(
        &self,
        params: &FileReadParams,
    ) -> Result<CancellableCall<FileReadResult>, CoreError> {
        let handler = self.inner.lock().unwrap().file_read_handler.clone();
        let params = params.clone();
        let cancelled = Arc::clone(&self.cancelled);
        Ok(CancellableCall::new(
            async move {
                if let Some(h) = handler {
                    h(&params)
                } else {
                    Ok(FileReadResult {
                        text: String::new(),
                        first: 1,
                        last: 0,
                        lines: 0,
                    })
                }
            },
            Some(Box::new(move || {
                cancelled.fetch_add(1, Ordering::SeqCst);
            })),
        ))
    }

    fn templates_list(&self) -> BoxFuture<'_, Result<TemplatesResult, CoreError>> {
        let templates = self.inner.lock().unwrap().templates.clone();
        Box::pin(async move { Ok(TemplatesResult { templates }) })
    }

    fn server_status(&self) -> BoxFuture<'_, Result<StatusResult, CoreError>> {
        let live = self
            .inner
            .lock()
            .unwrap()
            .terminals
            .values()
            .filter(|t| t.state == "live")
            .count();
        let core = self.hello.core.clone();
        let version = self.hello.version.clone();
        let keeps = self.hello.keeps_running_after_logout;
        let linger = self.hello.logout_linger_user.clone();
        Box::pin(async move {
            Ok(StatusResult {
                core,
                version,
                pid: 4242,
                uptime_ms: 10_000,
                holder: None,
                holders: Vec::new(),
                live,
                finished: 0,
                installed_by: None,
                keeps_running_after_logout: keeps,
                logout_linger_user: linger,
            })
        })
    }

    fn server_stop(&self) -> BoxFuture<'_, Result<StopResult, CoreError>> {
        self.closed.store(true, Ordering::SeqCst);
        Box::pin(async { Ok(StopResult { stopped: true }) })
    }
}

/// Helper to generate collision-resistant random IDs without requiring extra RNG crates.
pub(crate) fn fresh_random_id(prefix: &str) -> String {
    use std::hash::{BuildHasher, Hasher};
    static COUNTER: AtomicU64 = AtomicU64::new(1);
    let c = COUNTER.fetch_add(1, Ordering::Relaxed);
    let r = std::collections::hash_map::RandomState::new()
        .build_hasher()
        .finish();
    format!("{prefix}{r:012x}{c:04x}")
}

#[allow(dead_code)]
pub(crate) fn conflict_rpc_error() -> CoreError {
    CoreError::Protocol(ProtocolError::Rpc(RpcError {
        code: -32000,
        message: "document version conflict".into(),
        data: Some(RpcErrorData {
            kind: Some("conflict".into()),
            hint: None,
            extra: serde_json::Map::new(),
        }),
    }))
}

#[allow(dead_code)]
pub(crate) fn ok_json_value() -> Value {
    json!({})
}
