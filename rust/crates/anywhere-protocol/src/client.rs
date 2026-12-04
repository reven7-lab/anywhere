//! Multiplexed Framed-mode OpenRPC client over any async duplex transport.

use crate::events::{EventLineDecoder, EventNotification};
use crate::types::*;
use crate::wire::{
    CONTROL_CHANNEL, ClosePayload, Frame, FrameKind, INITIAL_CREDIT_WINDOW, read_frame,
    read_plain_line, write_frame, write_plain_json,
};
use serde::Serialize;
use serde::de::DeserializeOwned;
use serde_json::{Value, json};
use std::collections::{BTreeMap, HashMap, HashSet, VecDeque};
use std::sync::atomic::{AtomicU64, Ordering};
use std::sync::{Arc, Mutex};
use std::time::{Duration, Instant};
use tokio::io::{AsyncRead, AsyncReadExt, AsyncWrite, BufReader};
use tokio::sync::{mpsc, oneshot, watch};

/// Maximum bytes buffered from remote stderr for handshake diagnostics.
const MAX_STDERR_BYTES: usize = 64 * 1024;
/// Maximum payload bytes sent in a single outbound data frame chunk so control frames stay responsive.
const OUTBOUND_DATA_CHUNK: usize = 16 * 1024;

/// Configuration for the Plain->Framed `hello` handshake.
#[derive(Debug, Clone)]
pub struct HandshakeConfig {
    pub timeout: Duration,
    pub max_banner_lines: usize,
    pub max_line_bytes: usize,
    pub required_methods: Vec<String>,
    pub client_features: Vec<String>,
    pub default_call_timeout: Duration,
}

impl Default for HandshakeConfig {
    fn default() -> Self {
        Self {
            timeout: Duration::from_secs(20),
            max_banner_lines: 256,
            max_line_bytes: 1024 * 1024,
            required_methods: REQUIRED_METHODS.iter().map(|s| (*s).to_owned()).collect(),
            client_features: Vec::new(),
            default_call_timeout: Duration::from_secs(15),
        }
    }
}

/// Items delivered on an attached terminal PTY stream.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum TerminalStreamEvent {
    Data(Vec<u8>),
    Resize { cols: u16, rows: u16 },
    Closed(Option<ClosePayload>),
    Lost,
}

enum RawChannelItem {
    Data(Vec<u8>),
    Resize { cols: u16, rows: u16 },
    Closed(Option<ClosePayload>),
    Lost,
}

#[derive(Default)]
struct Routes {
    closed: bool,
    replies: HashMap<u64, oneshot::Sender<Result<Value, RpcError>>>,
    streams: HashMap<u32, mpsc::UnboundedSender<RawChannelItem>>,
    early: HashMap<u32, Vec<RawChannelItem>>,
    automatic_input: HashSet<u32>,
    send_credits: HashMap<u32, u64>,
}

struct ClientInner {
    hello: HelloResult,
    capabilities: Capabilities,
    control_tx: mpsc::UnboundedSender<Frame>,
    data_tx: mpsc::UnboundedSender<Frame>,
    routes: Mutex<Routes>,
    next_id: AtomicU64,
    default_call_timeout: Duration,
    last_inbound: Mutex<Instant>,
    closed_rx: watch::Receiver<bool>,
    banner_lines_skipped: usize,
}

/// Handle to an in-flight OpenRPC request supporting `$/cancelRequest`.
pub struct PendingCall {
    id: u64,
    method: String,
    rx: Option<oneshot::Receiver<Result<Value, RpcError>>>,
    client: ProtocolClient,
    completed: bool,
}

impl PendingCall {
    pub fn request_id(&self) -> u64 {
        self.id
    }

    /// Sends `$/cancelRequest` while keeping the handle open to await an optional error reply.
    pub fn cancel(&self) -> Result<(), ProtocolError> {
        self.client.cancel_request(self.id)
    }

    /// Sends `$/cancelRequest` and removes the pending reply entry immediately.
    pub fn cancel_and_drop(mut self) -> Result<(), ProtocolError> {
        self.completed = true;
        self.client
            .inner
            .routes
            .lock()
            .unwrap()
            .replies
            .remove(&self.id);
        self.client.cancel_request(self.id)
    }

    pub async fn wait<R: DeserializeOwned>(
        mut self,
        timeout: Duration,
    ) -> Result<R, ProtocolError> {
        let rx = self.rx.take().expect("pending call waited once");
        let outcome = tokio::time::timeout(timeout, rx).await;
        self.completed = true;
        match outcome {
            Ok(Ok(Ok(value))) => Ok(serde_json::from_value(value)?),
            Ok(Ok(Err(rpc_err))) => Err(ProtocolError::Rpc(rpc_err)),
            Ok(Err(_)) => Err(ProtocolError::Closed),
            Err(_) => {
                self.client
                    .inner
                    .routes
                    .lock()
                    .unwrap()
                    .replies
                    .remove(&self.id);
                let _ = self.client.cancel_request(self.id);
                Err(ProtocolError::Timeout {
                    method: self.method.clone(),
                })
            }
        }
    }
}

impl Drop for PendingCall {
    fn drop(&mut self) {
        if !self.completed {
            self.client
                .inner
                .routes
                .lock()
                .unwrap()
                .replies
                .remove(&self.id);
            let _ = self.client.cancel_request(self.id);
        }
    }
}

/// Multiplexed Framed-mode client connected to a `herdr-core` instance.
#[derive(Clone)]
pub struct ProtocolClient {
    inner: Arc<ClientInner>,
}

/// Active `terminal.attach` stream with automatic `CREDIT` replenishment upon consumption.
pub struct AttachedTerminal {
    channel: u32,
    terminal: Terminal,
    resize_notifications: bool,
    automatic_input: bool,
    rx: mpsc::UnboundedReceiver<RawChannelItem>,
    client: ProtocolClient,
}

impl AttachedTerminal {
    pub fn channel(&self) -> u32 {
        self.channel
    }

    pub fn terminal(&self) -> &Terminal {
        &self.terminal
    }

    pub fn resize_notifications(&self) -> bool {
        self.resize_notifications
    }

    pub fn supports_automatic_input(&self) -> bool {
        self.automatic_input
    }

    fn handle_raw_item(&self, item: RawChannelItem) -> TerminalStreamEvent {
        match item {
            RawChannelItem::Data(bytes) => {
                if !bytes.is_empty() {
                    let _ = self.client.send_credit(self.channel, bytes.len() as u32);
                }
                TerminalStreamEvent::Data(bytes)
            }
            RawChannelItem::Resize { cols, rows } => TerminalStreamEvent::Resize { cols, rows },
            RawChannelItem::Closed(payload) => TerminalStreamEvent::Closed(payload),
            RawChannelItem::Lost => TerminalStreamEvent::Lost,
        }
    }

    /// Receives the next stream event and replenishes `CREDIT` for consumed `DATA` bytes.
    pub async fn recv(&mut self) -> Option<TerminalStreamEvent> {
        let item = self.rx.recv().await?;
        Some(self.handle_raw_item(item))
    }

    /// Non-blocking poll for the next stream event, replenishing `CREDIT` only when consumed.
    pub fn try_recv(&mut self) -> Result<TerminalStreamEvent, mpsc::error::TryRecvError> {
        let item = self.rx.try_recv()?;
        Ok(self.handle_raw_item(item))
    }

    pub fn send_input(&self, bytes: &[u8]) -> Result<(), ProtocolError> {
        self.client
            .send_channel_bytes(self.channel, FrameKind::Data, bytes)
    }

    /// Sends emulator-generated replies using `AUTOMATIC_INPUT` when both sides negotiated it,
    /// falling back to `DATA` otherwise.
    pub fn send_automatic_input(&self, bytes: &[u8]) -> Result<(), ProtocolError> {
        let kind = if self.automatic_input {
            FrameKind::AutomaticInput
        } else {
            FrameKind::Data
        };
        self.client.send_channel_bytes(self.channel, kind, bytes)
    }

    pub fn resize(&self, cols: u16, rows: u16) -> Result<(), ProtocolError> {
        self.client
            .send_control(Frame::resize(self.channel, cols, rows))
    }

    pub fn focus(&self, focused: bool) -> Result<(), ProtocolError> {
        self.client
            .send_control(Frame::focus(self.channel, focused))
    }

    pub fn send_facts(&self, display: &Display) -> Result<(), ProtocolError> {
        let frame = Frame::facts(self.channel, display)?;
        self.client.send_control(frame)
    }

    pub fn detach(self) -> Result<(), ProtocolError> {
        self.client.detach_channel(self.channel)
    }
}

/// Active `events.subscribe` stream with cross-frame NDJSON buffering and `CREDIT` replenishment.
pub struct EventSubscription {
    channel: u32,
    initial_seq: u64,
    initial_terminals: Vec<Terminal>,
    rx: mpsc::UnboundedReceiver<RawChannelItem>,
    decoder: EventLineDecoder,
    buffered: VecDeque<Result<EventNotification, ProtocolError>>,
    client: ProtocolClient,
}

impl EventSubscription {
    pub fn channel(&self) -> u32 {
        self.channel
    }

    pub fn initial_seq(&self) -> u64 {
        self.initial_seq
    }

    pub fn initial_terminals(&self) -> &[Terminal] {
        &self.initial_terminals
    }

    pub fn take_snapshot(&mut self) -> SubscribeResult {
        SubscribeResult {
            seq: self.initial_seq,
            terminals: std::mem::take(&mut self.initial_terminals),
            channel: Some(self.channel),
        }
    }

    /// Yields the next decoded event notification, replenishing `CREDIT` as frames are consumed.
    pub async fn next(&mut self) -> Option<Result<EventNotification, ProtocolError>> {
        loop {
            if let Some(item) = self.buffered.pop_front() {
                return Some(item);
            }
            match self.rx.recv().await? {
                RawChannelItem::Data(bytes) => {
                    if !bytes.is_empty() {
                        let _ = self.client.send_credit(self.channel, bytes.len() as u32);
                    }
                    for item in self.decoder.push_chunk(&bytes) {
                        self.buffered.push_back(item);
                    }
                }
                RawChannelItem::Closed(_) | RawChannelItem::Lost => return None,
                RawChannelItem::Resize { .. } => continue,
            }
        }
    }

    pub fn close(self) -> Result<(), ProtocolError> {
        self.client.detach_channel(self.channel)
    }
}

impl ProtocolClient {
    /// Connects over a plain async stream pair without stderr capture.
    pub async fn connect<R, W>(
        reader: R,
        writer: W,
        config: HandshakeConfig,
    ) -> Result<Self, ProtocolError>
    where
        R: AsyncRead + Unpin + Send + 'static,
        W: AsyncWrite + Unpin + Send + 'static,
    {
        Self::connect_with_stderr(reader, writer, Option::<tokio::io::Empty>::None, config).await
    }

    /// Performs the Plain->Framed `hello` handshake, skipping remote login banner noise
    /// and capturing stderr diagnostics on failure, then spawns reader/writer tasks.
    pub async fn connect_with_stderr<R, W, E>(
        reader: R,
        mut writer: W,
        stderr: Option<E>,
        config: HandshakeConfig,
    ) -> Result<Self, ProtocolError>
    where
        R: AsyncRead + Unpin + Send + 'static,
        W: AsyncWrite + Unpin + Send + 'static,
        E: AsyncRead + Unpin + Send + 'static,
    {
        let stderr_buf = Arc::new(Mutex::new(Vec::<u8>::new()));
        let (stderr_done_tx, stderr_done_rx) = oneshot::channel::<()>();
        if let Some(mut err_reader) = stderr {
            let buf = stderr_buf.clone();
            tokio::spawn(async move {
                let mut chunk = [0u8; 4096];
                while let Ok(n) = err_reader.read(&mut chunk).await {
                    if n == 0 {
                        break;
                    }
                    let mut guard = buf.lock().unwrap();
                    let remaining = MAX_STDERR_BYTES.saturating_sub(guard.len());
                    if remaining > 0 {
                        guard.extend_from_slice(&chunk[..n.min(remaining)]);
                    }
                }
                let _ = stderr_done_tx.send(());
            });
        } else {
            let _ = stderr_done_tx.send(());
        }

        let mut hello_params = serde_json::Map::new();
        hello_params.insert("framed".into(), json!(true));
        hello_params.insert("generation".into(), json!(PROTOCOL_GENERATION));
        if !config.client_features.is_empty() {
            hello_params.insert("features".into(), json!(config.client_features));
        }
        let hello_request = json!({
            "jsonrpc": "2.0",
            "id": 1u64,
            "method": "hello",
            "params": Value::Object(hello_params),
        });

        let mut buf_reader = BufReader::new(reader);
        if let Err(err) = write_plain_json(&mut writer, &hello_request).await {
            let captured = collect_stderr(&stderr_buf, stderr_done_rx).await;
            return Err(build_handshake_error(
                format!("failed to send hello request: {err}"),
                captured,
                0,
            ));
        }

        let handshake = tokio::time::timeout(config.timeout, async {
            let mut skipped = 0usize;
            loop {
                let Some(line) = read_plain_line(&mut buf_reader, config.max_line_bytes).await?
                else {
                    return Ok::<_, ProtocolError>(Err((
                        "stream closed before hello reply".to_owned(),
                        skipped,
                    )));
                };

                if let Ok(msg) = serde_json::from_str::<Value>(&line)
                    && msg.get("id").and_then(Value::as_u64) == Some(1)
                {
                    if let Some(err_val) = msg.get("error") {
                        let rpc_err: RpcError = serde_json::from_value(err_val.clone())?;
                        return Err(ProtocolError::Rpc(rpc_err));
                    }
                    let result_val = msg.get("result").cloned().ok_or_else(|| {
                        ProtocolError::InvalidPayload {
                            context: "hello".into(),
                            detail: "hello reply missing result field".into(),
                        }
                    })?;
                    let hello: HelloResult = serde_json::from_value(result_val)?;
                    return Ok(Ok((hello, skipped)));
                }

                skipped += 1;
                if skipped > config.max_banner_lines {
                    return Ok(Err((
                        format!(
                            "exceeded maximum {} non-protocol banner lines before hello reply",
                            config.max_banner_lines
                        ),
                        skipped,
                    )));
                }
            }
        })
        .await;

        let (hello, banner_lines_skipped) = match handshake {
            Ok(Ok(Ok(pair))) => pair,
            Ok(Ok(Err((message, skipped)))) => {
                let captured = collect_stderr(&stderr_buf, stderr_done_rx).await;
                return Err(build_handshake_error(message, captured, skipped));
            }
            Ok(Err(err)) => return Err(err),
            Err(_) => {
                let captured = collect_stderr(&stderr_buf, stderr_done_rx).await;
                return Err(build_handshake_error(
                    format!("hello handshake timed out after {:?}", config.timeout),
                    captured,
                    0,
                ));
            }
        };

        let required: Vec<&str> = config.required_methods.iter().map(String::as_str).collect();
        let capabilities = negotiate_capabilities(&hello, &required)?;

        let (control_tx, mut control_rx) = mpsc::unbounded_channel::<Frame>();
        let (data_tx, mut data_rx) = mpsc::unbounded_channel::<Frame>();
        let (closed_tx, closed_rx) = watch::channel(false);

        let inner = Arc::new(ClientInner {
            hello,
            capabilities,
            control_tx,
            data_tx,
            routes: Mutex::new(Routes::default()),
            next_id: AtomicU64::new(2),
            default_call_timeout: config.default_call_timeout,
            last_inbound: Mutex::new(Instant::now()),
            closed_rx,
            banner_lines_skipped,
        });

        // Writer task: strictly drains control-plane frames before data frames.
        tokio::spawn(async move {
            loop {
                let frame = if let Ok(ctrl) = control_rx.try_recv() {
                    ctrl
                } else {
                    tokio::select! {
                        biased;
                        maybe_ctrl = control_rx.recv() => match maybe_ctrl {
                            Some(frame) => frame,
                            None => break,
                        },
                        maybe_data = data_rx.recv() => match maybe_data {
                            Some(frame) => frame,
                            None => break,
                        },
                    }
                };
                if write_frame(&mut writer, &frame).await.is_err() {
                    break;
                }
            }
        });

        // Reader task: keeps `buf_reader` so bytes read ahead after the hello newline are preserved.
        let reader_inner = inner.clone();
        tokio::spawn(async move {
            while let Ok(Some(frame)) = read_frame(&mut buf_reader).await {
                *reader_inner.last_inbound.lock().unwrap() = Instant::now();
                dispatch_inbound_frame(&reader_inner, frame);
            }

            let mut routes = reader_inner.routes.lock().unwrap();
            routes.closed = true;
            routes.automatic_input.clear();
            routes.replies.clear();
            for (_, tx) in routes.streams.drain() {
                let _ = tx.send(RawChannelItem::Lost);
            }
            routes.early.clear();
            drop(routes);
            let _ = closed_tx.send(true);
        });

        Ok(Self { inner })
    }

    pub fn hello(&self) -> &HelloResult {
        &self.inner.hello
    }

    pub fn capabilities(&self) -> &Capabilities {
        &self.inner.capabilities
    }

    pub fn banner_lines_skipped(&self) -> usize {
        self.inner.banner_lines_skipped
    }

    pub fn last_inbound_at(&self) -> Instant {
        *self.inner.last_inbound.lock().unwrap()
    }

    pub fn is_closed(&self) -> bool {
        *self.inner.closed_rx.borrow()
    }

    pub async fn closed(&self) {
        let mut rx = self.inner.closed_rx.clone();
        while !*rx.borrow() {
            if rx.changed().await.is_err() {
                break;
            }
        }
    }

    pub fn start_call<P: Serialize>(
        &self,
        method: &str,
        params: &P,
    ) -> Result<PendingCall, ProtocolError> {
        let id = self.inner.next_id.fetch_add(1, Ordering::Relaxed);
        let (tx, rx) = oneshot::channel();
        {
            let mut routes = self.inner.routes.lock().unwrap();
            if routes.closed {
                return Err(ProtocolError::Closed);
            }
            routes.replies.insert(id, tx);
        }
        let req = json!({
            "jsonrpc": "2.0",
            "id": id,
            "method": method,
            "params": params,
        });
        if let Err(err) = self.send_control(Frame::data(CONTROL_CHANNEL, serde_json::to_vec(&req)?))
        {
            self.inner.routes.lock().unwrap().replies.remove(&id);
            return Err(err);
        }
        Ok(PendingCall {
            id,
            method: method.to_owned(),
            rx: Some(rx),
            client: self.clone(),
            completed: false,
        })
    }

    pub async fn call<P: Serialize, R: DeserializeOwned>(
        &self,
        method: &str,
        params: &P,
    ) -> Result<R, ProtocolError> {
        self.call_with_timeout(method, params, self.inner.default_call_timeout)
            .await
    }

    pub async fn call_with_timeout<P: Serialize, R: DeserializeOwned>(
        &self,
        method: &str,
        params: &P,
        timeout: Duration,
    ) -> Result<R, ProtocolError> {
        let pending = self.start_call(method, params)?;
        pending.wait(timeout).await
    }

    pub fn cancel_request(&self, id: u64) -> Result<(), ProtocolError> {
        let notif = json!({
            "jsonrpc": "2.0",
            "method": "$/cancelRequest",
            "params": { "id": id },
        });
        self.send_control(Frame::data(CONTROL_CHANNEL, serde_json::to_vec(&notif)?))
    }

    pub fn send_credit(&self, channel: u32, bytes: u32) -> Result<(), ProtocolError> {
        if bytes == 0 {
            return Ok(());
        }
        self.send_control(Frame::credit(channel, bytes))
    }

    fn send_control(&self, frame: Frame) -> Result<(), ProtocolError> {
        self.inner
            .control_tx
            .send(frame)
            .map_err(|_| ProtocolError::Closed)
    }

    fn send_channel_bytes(
        &self,
        channel: u32,
        kind: FrameKind,
        bytes: &[u8],
    ) -> Result<(), ProtocolError> {
        if bytes.is_empty() {
            return Ok(());
        }
        for chunk in bytes.chunks(OUTBOUND_DATA_CHUNK) {
            let frame = Frame {
                channel,
                kind,
                payload: chunk.to_vec(),
            };
            self.inner
                .data_tx
                .send(frame)
                .map_err(|_| ProtocolError::Closed)?;
        }
        Ok(())
    }

    fn register_stream(&self, channel: u32) -> mpsc::UnboundedReceiver<RawChannelItem> {
        let (tx, rx) = mpsc::unbounded_channel();
        let mut routes = self.inner.routes.lock().unwrap();
        if let Some(early) = routes.early.remove(&channel) {
            for item in early {
                let _ = tx.send(item);
            }
        }
        if routes.closed {
            let _ = tx.send(RawChannelItem::Lost);
        } else {
            routes.streams.insert(channel, tx);
            routes
                .send_credits
                .entry(channel)
                .or_insert(u64::from(INITIAL_CREDIT_WINDOW));
        }
        rx
    }

    fn detach_channel(&self, channel: u32) -> Result<(), ProtocolError> {
        {
            let mut routes = self.inner.routes.lock().unwrap();
            routes.streams.remove(&channel);
            routes.early.remove(&channel);
            routes.automatic_input.remove(&channel);
            routes.send_credits.remove(&channel);
        }
        self.send_control(Frame::close(channel, Vec::new()))
    }

    // --- Typed OpenRPC 1.3.2 methods ---

    pub async fn server_status(&self) -> Result<StatusResult, ProtocolError> {
        self.call("server.status", &json!({})).await
    }

    pub async fn server_stop(&self) -> Result<StopResult, ProtocolError> {
        self.call("server.stop", &json!({})).await
    }

    pub async fn server_restart(
        &self,
        environment: Option<BTreeMap<String, String>>,
    ) -> Result<StopResult, ProtocolError> {
        let mut params = serde_json::Map::new();
        if let Some(env) = environment {
            params.insert("environment".into(), serde_json::to_value(env)?);
        }
        self.call("server.restart", &Value::Object(params)).await
    }

    pub async fn terminal_run(
        &self,
        params: &TerminalRunParams,
    ) -> Result<RunResult, ProtocolError> {
        self.call("terminal.run", params).await
    }

    pub async fn terminal_list(
        &self,
        params: &TerminalListParams,
    ) -> Result<ListResult, ProtocolError> {
        self.call("terminal.list", params).await
    }

    pub async fn terminal_get(&self, terminal: &str) -> Result<Terminal, ProtocolError> {
        self.call("terminal.get", &json!({ "terminal": terminal }))
            .await
    }

    pub async fn terminal_kill(&self, terminal: &str) -> Result<Terminal, ProtocolError> {
        self.call("terminal.kill", &json!({ "terminal": terminal }))
            .await
    }

    pub async fn terminal_rm(&self, terminal: &str) -> Result<RemoveResult, ProtocolError> {
        self.call("terminal.rm", &json!({ "terminal": terminal }))
            .await
    }

    pub async fn terminal_keep(
        &self,
        terminal: &str,
        keep: bool,
    ) -> Result<Terminal, ProtocolError> {
        self.call(
            "terminal.keep",
            &json!({ "terminal": terminal, "keep": keep }),
        )
        .await
    }

    pub async fn terminal_label(
        &self,
        terminal: &str,
        labels: BTreeMap<String, String>,
    ) -> Result<Terminal, ProtocolError> {
        self.call(
            "terminal.label",
            &json!({ "terminal": terminal, "labels": labels }),
        )
        .await
    }

    pub async fn terminal_read(
        &self,
        params: &TerminalReadParams,
    ) -> Result<ReadResult, ProtocolError> {
        self.call("terminal.read", params).await
    }

    pub async fn terminal_attach(
        &self,
        params: &TerminalAttachParams,
    ) -> Result<AttachedTerminal, ProtocolError> {
        let result: AttachResult = self.call("terminal.attach", params).await?;
        let rx = self.register_stream(result.channel);
        let automatic_input =
            self.capabilities().supports_automatic_input() && result.automatic_input;
        if automatic_input {
            self.inner
                .routes
                .lock()
                .unwrap()
                .automatic_input
                .insert(result.channel);
        }
        Ok(AttachedTerminal {
            channel: result.channel,
            terminal: result.terminal,
            resize_notifications: result.resize_notifications,
            automatic_input,
            rx,
            client: self.clone(),
        })
    }

    pub async fn terminal_send(
        &self,
        params: &TerminalSendParams,
    ) -> Result<SendResult, ProtocolError> {
        self.call("terminal.send", params).await
    }

    pub async fn terminal_keys(
        &self,
        terminal: &str,
        keys: Vec<String>,
    ) -> Result<KeysResult, ProtocolError> {
        self.call(
            "terminal.keys",
            &json!({ "terminal": terminal, "keys": keys }),
        )
        .await
    }

    pub async fn terminal_interrupt(
        &self,
        terminal: &str,
        timeout: Option<f64>,
    ) -> Result<InterruptResult, ProtocolError> {
        let mut params = serde_json::Map::new();
        params.insert("terminal".into(), json!(terminal));
        if let Some(timeout) = timeout {
            params.insert("timeout".into(), json!(timeout));
        }
        self.call("terminal.interrupt", &Value::Object(params))
            .await
    }

    pub async fn terminal_wait(
        &self,
        params: &TerminalWaitParams,
    ) -> Result<WaitResult, ProtocolError> {
        self.call("terminal.wait", params).await
    }

    pub async fn terminal_put(
        &self,
        params: &TerminalPutParams,
    ) -> Result<PutResult, ProtocolError> {
        self.call("terminal.put", params).await
    }

    pub async fn terminal_put_begin(
        &self,
        params: &TerminalPutBeginParams,
    ) -> Result<PutBeginResult, ProtocolError> {
        self.call("terminal.put_begin", params).await
    }

    pub async fn terminal_put_chunk(
        &self,
        params: &TerminalPutChunkParams,
    ) -> Result<PutPieceResult, ProtocolError> {
        self.call("terminal.put_chunk", params).await
    }

    pub async fn terminal_put_finish(&self, transfer: &str) -> Result<PutResult, ProtocolError> {
        self.call("terminal.put_finish", &json!({ "transfer": transfer }))
            .await
    }

    pub async fn terminal_put_abort(&self, transfer: &str) -> Result<(), ProtocolError> {
        let _: Value = self
            .call("terminal.put_abort", &json!({ "transfer": transfer }))
            .await?;
        Ok(())
    }

    pub async fn templates_list(&self) -> Result<TemplatesResult, ProtocolError> {
        self.call("templates.list", &json!({})).await
    }

    pub async fn machine_exec(
        &self,
        params: &MachineExecParams,
    ) -> Result<ExecResult, ProtocolError> {
        self.call("machine.exec", params).await
    }

    pub async fn machine_list(&self) -> Result<MachineListResult, ProtocolError> {
        self.call("machine.list", &json!({})).await
    }

    pub async fn machine_add(&self, params: &MachineAddParams) -> Result<Machine, ProtocolError> {
        self.call("machine.add", params).await
    }

    pub async fn machine_connect(&self, machine: &str) -> Result<MachineView, ProtocolError> {
        self.call("machine.connect", &json!({ "machine": machine }))
            .await
    }

    pub async fn machine_rename(
        &self,
        machine: &str,
        new_name: &str,
    ) -> Result<Machine, ProtocolError> {
        self.call(
            "machine.rename",
            &json!({ "machine": machine, "new_name": new_name }),
        )
        .await
    }

    pub async fn machine_rm(&self, machine: &str) -> Result<RemoveResult, ProtocolError> {
        self.call("machine.rm", &json!({ "machine": machine }))
            .await
    }

    pub async fn file_read(
        &self,
        params: &FileReadParams,
    ) -> Result<FileReadResult, ProtocolError> {
        self.call("file.read", params).await
    }

    pub async fn file_write(&self, params: &FileWriteParams) -> Result<FileResult, ProtocolError> {
        self.call("file.write", params).await
    }

    pub async fn file_edit(&self, params: &FileEditParams) -> Result<FileResult, ProtocolError> {
        self.call("file.edit", params).await
    }

    pub async fn doc_get(
        &self,
        name: &str,
        on: Option<&str>,
    ) -> Result<DocGetResult, ProtocolError> {
        let mut params = serde_json::Map::new();
        params.insert("name".into(), json!(name));
        if let Some(on) = on {
            params.insert("on".into(), json!(on));
        }
        self.call("doc.get", &Value::Object(params)).await
    }

    pub async fn doc_set(
        &self,
        name: &str,
        value: Value,
        version: u64,
        on: Option<&str>,
    ) -> Result<DocSetResult, ProtocolError> {
        let mut params = serde_json::Map::new();
        params.insert("name".into(), json!(name));
        params.insert("value".into(), value);
        params.insert("version".into(), json!(version));
        if let Some(on) = on {
            params.insert("on".into(), json!(on));
        }
        self.call("doc.set", &Value::Object(params)).await
    }

    pub async fn events_subscribe(
        &self,
        params: &EventsSubscribeParams,
    ) -> Result<EventSubscription, ProtocolError> {
        let result: SubscribeResult = self.call("events.subscribe", params).await?;
        let channel = result
            .channel
            .ok_or_else(|| ProtocolError::InvalidPayload {
                context: "events.subscribe".into(),
                detail: "framed subscription response missing channel".into(),
            })?;
        let rx = self.register_stream(channel);
        Ok(EventSubscription {
            channel,
            initial_seq: result.seq,
            initial_terminals: result.terminals,
            rx,
            decoder: EventLineDecoder::default(),
            buffered: VecDeque::new(),
            client: self.clone(),
        })
    }
}

async fn collect_stderr(buf: &Arc<Mutex<Vec<u8>>>, done: oneshot::Receiver<()>) -> String {
    let _ = tokio::time::timeout(Duration::from_millis(250), done).await;
    String::from_utf8_lossy(&buf.lock().unwrap()).into_owned()
}

fn build_handshake_error(
    fallback_message: String,
    stderr: String,
    banner_lines_skipped: usize,
) -> ProtocolError {
    let trimmed = stderr.trim();
    let hc_missing = trimmed.contains("herdr-core is not installed here");
    let message = parse_structured_connect_error(trimmed).unwrap_or(fallback_message);
    ProtocolError::Handshake(HandshakeError {
        message,
        stderr,
        banner_lines_skipped,
        hc_missing,
    })
}

fn parse_structured_connect_error(stderr: &str) -> Option<String> {
    let reply: Value = serde_json::from_str(stderr).ok()?;
    let error = reply.get("error")?;
    let message = error.get("message")?.as_str()?;
    Some(
        match error
            .get("hint")
            .and_then(Value::as_str)
            .filter(|hint| !hint.is_empty())
        {
            Some(hint) => format!("{message} ({hint})"),
            None => message.to_owned(),
        },
    )
}

fn dispatch_inbound_frame(inner: &ClientInner, frame: Frame) {
    let mut routes = inner.routes.lock().unwrap();
    if frame.channel == CONTROL_CHANNEL {
        if frame.kind != FrameKind::Data {
            return;
        }
        let Ok(msg) = serde_json::from_slice::<Value>(&frame.payload) else {
            return;
        };
        let Some(id) = msg.get("id").and_then(Value::as_u64) else {
            return;
        };
        if let Some(tx) = routes.replies.remove(&id) {
            let outcome = if let Some(err_val) = msg.get("error") {
                match serde_json::from_value::<RpcError>(err_val.clone()) {
                    Ok(rpc_err) => Err(rpc_err),
                    Err(_) => Err(RpcError {
                        code: -32603,
                        message: err_val.to_string(),
                        data: None,
                    }),
                }
            } else {
                Ok(msg.get("result").cloned().unwrap_or(Value::Null))
            };
            let _ = tx.send(outcome);
        }
        return;
    }

    let item = match frame.kind {
        FrameKind::Data => RawChannelItem::Data(frame.payload),
        FrameKind::Resize => match frame.parse_resize() {
            Ok((cols, rows)) => RawChannelItem::Resize { cols, rows },
            Err(_) => return,
        },
        FrameKind::Close => RawChannelItem::Closed(frame.parse_close_payload()),
        FrameKind::Credit => {
            if let Ok(added) = frame.parse_credit() {
                let entry = routes
                    .send_credits
                    .entry(frame.channel)
                    .or_insert(u64::from(INITIAL_CREDIT_WINDOW));
                *entry = entry.saturating_add(u64::from(added));
            }
            return;
        }
        FrameKind::Focus | FrameKind::Facts | FrameKind::AutomaticInput => return,
    };

    let closing = matches!(item, RawChannelItem::Closed(_));
    match routes.streams.get(&frame.channel) {
        Some(tx) => {
            let _ = tx.send(item);
        }
        None => {
            routes.early.entry(frame.channel).or_default().push(item);
        }
    }
    if closing {
        routes.streams.remove(&frame.channel);
        routes.automatic_input.remove(&frame.channel);
        routes.send_credits.remove(&frame.channel);
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::doc::{
        CasDecision, DocCasConfig, Document, LayoutNode, SharedSpace, SharedTab,
        update_herdr_app_doc,
    };
    use crate::events::EventKind;
    use tokio::io::{AsyncBufReadExt, AsyncWriteExt};

    fn hello_ok_json(features: &[&str]) -> Value {
        json!({
            "jsonrpc": "2.0",
            "id": 1,
            "result": {
                "generation": 1,
                "version": "0.1.22",
                "core": { "id": "core-abc", "name": "devbox" },
                "framed": true,
                "methods": REQUIRED_METHODS,
                "features": features,
                "keeps_running_after_logout": true,
                "logout_linger_user": null
            }
        })
    }

    fn fake_terminal_json(address: &str) -> Value {
        json!({
            "address": address,
            "labels": {},
            "argv": ["sh"],
            "cwd": "/tmp",
            "state": "live",
            "pid": 42,
            "created_ms": 1000,
            "screen": "exact",
            "cols": 80,
            "rows": 24,
            "title": "",
            "keep": false,
            "reported": false,
            "turn": 0
        })
    }

    #[tokio::test]
    async fn handshake_skips_login_banner_never_sends_hello_core_and_preserves_buffered_frame() {
        let (client_io, server_io) = tokio::io::duplex(8192);
        let (client_r, client_w) = tokio::io::split(client_io);
        let (server_r, mut server_w) = tokio::io::split(server_io);

        let server = tokio::spawn(async move {
            let mut server_reader = BufReader::new(server_r);
            let mut hello_line = String::new();
            server_reader.read_line(&mut hello_line).await.unwrap();
            let req: Value = serde_json::from_str(&hello_line).unwrap();
            assert_eq!(req["method"], "hello");
            assert_eq!(req["params"]["framed"], true);
            assert_eq!(req["params"]["generation"], 1);
            assert!(
                req["params"].get("core").is_none(),
                "regular client must never send hello.core"
            );

            // Send login banner noise + unrelated JSON + real hello reply + immediately queued framed bytes
            // in a single write so the client's BufReader over-reads into the binary frame.
            let mut burst = Vec::new();
            burst.extend_from_slice(b"Welcome to Ubuntu 24.04 LTS\r\n");
            burst.extend_from_slice(b"Last login: Tue Dec  1 08:00:00 2026\n");
            burst.extend_from_slice(b"{\"noise\":true}\n");
            burst.extend_from_slice(
                hello_ok_json(&[FEATURE_FRAMED, FEATURE_AUTOMATIC_INPUT])
                    .to_string()
                    .as_bytes(),
            );
            burst.push(b'\n');
            // Immediately follow with an early frame on channel 7 to prove BufReader keeps buffered bytes.
            let early = crate::wire::encode_frame(&Frame::data(7, b"early-vt".to_vec())).unwrap();
            burst.extend_from_slice(&early);
            server_w.write_all(&burst).await.unwrap();
            server_w.flush().await.unwrap();

            // Handle subsequent terminal.attach on channel 0 returning channel 7.
            let frame = read_frame(&mut server_reader).await.unwrap().unwrap();
            assert_eq!(frame.channel, CONTROL_CHANNEL);
            let rpc: Value = serde_json::from_slice(&frame.payload).unwrap();
            assert_eq!(rpc["method"], "terminal.attach");
            let reply = json!({
                "jsonrpc": "2.0",
                "id": rpc["id"],
                "result": {
                    "channel": 7,
                    "terminal": fake_terminal_json("t1"),
                    "resize_notifications": true,
                    "automatic_input": true
                }
            });
            write_frame(
                &mut server_w,
                &Frame::data(0, reply.to_string().into_bytes()),
            )
            .await
            .unwrap();

            // Expect credit replenishment for the 8-byte early-vt frame once consumed.
            let credit = read_frame(&mut server_reader).await.unwrap().unwrap();
            assert_eq!(credit.channel, 7);
            assert_eq!(credit.kind, FrameKind::Credit);
            assert_eq!(credit.parse_credit().unwrap(), 8);
        });

        let client = ProtocolClient::connect(client_r, client_w, HandshakeConfig::default())
            .await
            .unwrap();
        assert_eq!(client.banner_lines_skipped(), 3);
        assert!(client.capabilities().supports_automatic_input());

        let mut attached = client
            .terminal_attach(&TerminalAttachParams::observer("t1", 80, 24))
            .await
            .unwrap();
        assert_eq!(
            attached.recv().await,
            Some(TerminalStreamEvent::Data(b"early-vt".to_vec()))
        );
        server.await.unwrap();
    }

    #[tokio::test]
    async fn handshake_captures_stderr_diagnostics_for_missing_core_binary() {
        let (client_io, server_io) = tokio::io::duplex(1024);
        let (client_r, client_w) = tokio::io::split(client_io);
        let (mut stderr_w, stderr_r) = tokio::io::duplex(1024);

        tokio::spawn(async move {
            let _ = stderr_w
                .write_all(b"herdr-core is not installed here\n")
                .await;
            let _ = stderr_w.shutdown().await;
            drop(server_io);
        });

        let err = ProtocolClient::connect_with_stderr(
            client_r,
            client_w,
            Some(stderr_r),
            HandshakeConfig::default(),
        )
        .await
        .err()
        .unwrap();

        match err {
            ProtocolError::Handshake(hs) => {
                assert!(hs.hc_missing);
                assert!(hs.stderr.contains("herdr-core is not installed here"));
            }
            other => panic!("expected handshake error, got {other:?}"),
        }
    }

    #[tokio::test]
    async fn supports_concurrent_openrpc_calls_out_of_order_replies_and_cancel_request() {
        let (client_io, server_io) = tokio::io::duplex(16384);
        let (client_r, client_w) = tokio::io::split(client_io);
        let (server_r, mut server_w) = tokio::io::split(server_io);

        let server = tokio::spawn(async move {
            let mut reader = BufReader::new(server_r);
            let mut line = String::new();
            reader.read_line(&mut line).await.unwrap();
            write_plain_json(&mut server_w, &hello_ok_json(&[FEATURE_FRAMED]))
                .await
                .unwrap();

            // Receive two concurrent calls: slow call first, fast call second.
            let f1 = read_frame(&mut reader).await.unwrap().unwrap();
            let f2 = read_frame(&mut reader).await.unwrap().unwrap();
            let r1: Value = serde_json::from_slice(&f1.payload).unwrap();
            let r2: Value = serde_json::from_slice(&f2.payload).unwrap();
            assert_eq!(r1["method"], "machine.exec");
            assert_eq!(r2["method"], "templates.list");

            // Reply to second call first (out of order).
            let reply2 = json!({
                "jsonrpc": "2.0",
                "id": r2["id"],
                "result": { "templates": [] }
            });
            write_frame(
                &mut server_w,
                &Frame::data(0, reply2.to_string().into_bytes()),
            )
            .await
            .unwrap();

            // Receive $/cancelRequest for the first call and reply with cancelled error.
            let cancel = read_frame(&mut reader).await.unwrap().unwrap();
            assert_eq!(cancel.channel, CONTROL_CHANNEL);
            let cancel_msg: Value = serde_json::from_slice(&cancel.payload).unwrap();
            assert_eq!(cancel_msg["method"], "$/cancelRequest");
            assert_eq!(cancel_msg["params"]["id"], r1["id"]);

            let reply1 = json!({
                "jsonrpc": "2.0",
                "id": r1["id"],
                "error": {
                    "code": -32000,
                    "message": "request cancelled",
                    "data": { "kind": "cancelled" }
                }
            });
            write_frame(
                &mut server_w,
                &Frame::data(0, reply1.to_string().into_bytes()),
            )
            .await
            .unwrap();
        });

        let client = ProtocolClient::connect(client_r, client_w, HandshakeConfig::default())
            .await
            .unwrap();

        let pending_exec = client
            .start_call(
                "machine.exec",
                &MachineExecParams {
                    line: Some("sleep 30".into()),
                    ..Default::default()
                },
            )
            .unwrap();
        let templates = client.templates_list().await.unwrap();
        assert!(templates.templates.is_empty());

        pending_exec.cancel().unwrap();
        let err = pending_exec
            .wait::<ExecResult>(Duration::from_secs(2))
            .await
            .unwrap_err();
        assert_eq!(err.rpc_kind(), Some("cancelled"));
        server.await.unwrap();
    }

    #[tokio::test]
    async fn control_plane_frames_preempt_queued_data_frames_and_automatic_input_degrades_when_unsupported()
     {
        let (client_io, server_io) = tokio::io::duplex(256 * 1024);
        let (client_r, client_w) = tokio::io::split(client_io);
        let (server_r, mut server_w) = tokio::io::split(server_io);

        let (release_tx, release_rx) = oneshot::channel::<()>();

        let server = tokio::spawn(async move {
            let mut reader = BufReader::new(server_r);
            let mut line = String::new();
            reader.read_line(&mut line).await.unwrap();
            // Core advertises framed only (no automatic_input).
            write_plain_json(&mut server_w, &hello_ok_json(&[FEATURE_FRAMED]))
                .await
                .unwrap();

            // Handle attach on channel 3.
            let attach_req = read_frame(&mut reader).await.unwrap().unwrap();
            let req: Value = serde_json::from_slice(&attach_req.payload).unwrap();
            let reply = json!({
                "jsonrpc": "2.0",
                "id": req["id"],
                "result": {
                    "channel": 3,
                    "terminal": fake_terminal_json("t1"),
                    "resize_notifications": false,
                    "automatic_input": false
                }
            });
            write_frame(
                &mut server_w,
                &Frame::data(0, reply.to_string().into_bytes()),
            )
            .await
            .unwrap();

            // Wait until client has queued many data chunks plus a channel-0 control RPC.
            let _ = release_rx.await;

            let mut seen_control_before_last_data = false;
            let mut data_frames = 0usize;
            let mut saw_control = false;
            while data_frames < 20 || !saw_control {
                let frame = read_frame(&mut reader).await.unwrap().unwrap();
                if frame.channel == CONTROL_CHANNEL {
                    saw_control = true;
                    if data_frames < 20 {
                        seen_control_before_last_data = true;
                    }
                    let rpc: Value = serde_json::from_slice(&frame.payload).unwrap();
                    let resp = json!({
                        "jsonrpc": "2.0",
                        "id": rpc["id"],
                        "result": { "templates": [] }
                    });
                    write_frame(
                        &mut server_w,
                        &Frame::data(0, resp.to_string().into_bytes()),
                    )
                    .await
                    .unwrap();
                } else {
                    assert_eq!(frame.channel, 3);
                    // Because automatic_input was not negotiated, fallback must use FrameKind::Data.
                    assert_eq!(frame.kind, FrameKind::Data);
                    data_frames += 1;
                }
            }
            assert!(
                seen_control_before_last_data,
                "control plane frame must preempt queued data chunks"
            );
        });

        let client = ProtocolClient::connect(client_r, client_w, HandshakeConfig::default())
            .await
            .unwrap();
        let attached = client
            .terminal_attach(&TerminalAttachParams::interactive("t1", 80, 24))
            .await
            .unwrap();
        assert!(!attached.supports_automatic_input());

        // Queue 20 chunks of 16 KiB (= 320 KiB > duplex buffer) so writer blocks on data backpressure.
        let bulk = vec![b'x'; OUTBOUND_DATA_CHUNK * 20];
        attached.send_automatic_input(&bulk).unwrap();
        let rpc_fut = client.templates_list();
        let _ = release_tx.send(());
        rpc_fut.await.unwrap();
        server.await.unwrap();
    }

    #[tokio::test]
    async fn events_subscription_replenishes_credit_across_split_ndjson_frames_and_cas_retries_conflicts()
     {
        let (client_io, server_io) = tokio::io::duplex(65536);
        let (client_r, client_w) = tokio::io::split(client_io);
        let (server_r, mut server_w) = tokio::io::split(server_io);

        let server = tokio::spawn(async move {
            let mut reader = BufReader::new(server_r);
            let mut line = String::new();
            reader.read_line(&mut line).await.unwrap();
            write_plain_json(&mut server_w, &hello_ok_json(&[FEATURE_FRAMED]))
                .await
                .unwrap();

            // 1. Handle events.subscribe on channel 5.
            let sub_frame = read_frame(&mut reader).await.unwrap().unwrap();
            let sub_req: Value = serde_json::from_slice(&sub_frame.payload).unwrap();
            assert_eq!(sub_req["method"], "events.subscribe");
            let sub_reply = json!({
                "jsonrpc": "2.0",
                "id": sub_req["id"],
                "result": { "seq": 1, "terminals": [], "channel": 5 }
            });
            write_frame(
                &mut server_w,
                &Frame::data(0, sub_reply.to_string().into_bytes()),
            )
            .await
            .unwrap();

            // Push a doc event split across two DATA frames on channel 5.
            let ev_bytes = format!(
                "{}\n",
                json!({
                    "jsonrpc": "2.0",
                    "method": "event",
                    "params": {
                        "seq": 2,
                        "type": "doc",
                        "data": { "name": "herdr-app", "version": 2 }
                    }
                })
            )
            .into_bytes();
            let mid = ev_bytes.len() / 2;
            write_frame(&mut server_w, &Frame::data(5, ev_bytes[..mid].to_vec()))
                .await
                .unwrap();
            write_frame(&mut server_w, &Frame::data(5, ev_bytes[mid..].to_vec()))
                .await
                .unwrap();

            // Read credits + doc.get/doc.set CAS loop (simulate 1 conflict before succeeding).
            let mut credited_bytes = 0u32;
            let mut doc_version = 1u64;
            let mut doc_value = json!({"spaces": [], "theme_hint": "obsidian"});
            let mut conflict_injected = false;

            while let Some(frame) = read_frame(&mut reader).await.unwrap() {
                if frame.channel == 5 && frame.kind == FrameKind::Credit {
                    credited_bytes += frame.parse_credit().unwrap();
                    continue;
                }
                if frame.channel == CONTROL_CHANNEL && frame.kind == FrameKind::Data {
                    let req: Value = serde_json::from_slice(&frame.payload).unwrap();
                    let id = req["id"].clone();
                    match req["method"].as_str().unwrap() {
                        "doc.get" => {
                            let resp = json!({
                                "jsonrpc": "2.0",
                                "id": id,
                                "result": { "value": doc_value, "version": doc_version }
                            });
                            write_frame(
                                &mut server_w,
                                &Frame::data(0, resp.to_string().into_bytes()),
                            )
                            .await
                            .unwrap();
                        }
                        "doc.set" => {
                            if !conflict_injected {
                                conflict_injected = true;
                                doc_version = 2;
                                let resp = json!({
                                    "jsonrpc": "2.0",
                                    "id": id,
                                    "error": {
                                        "code": -32000,
                                        "message": "version mismatch",
                                        "data": { "kind": "conflict" }
                                    }
                                });
                                write_frame(
                                    &mut server_w,
                                    &Frame::data(0, resp.to_string().into_bytes()),
                                )
                                .await
                                .unwrap();
                            } else {
                                assert_eq!(req["params"]["version"], 2);
                                doc_value = req["params"]["value"].clone();
                                doc_version = 3;
                                let resp = json!({
                                    "jsonrpc": "2.0",
                                    "id": id,
                                    "result": { "version": doc_version }
                                });
                                write_frame(
                                    &mut server_w,
                                    &Frame::data(0, resp.to_string().into_bytes()),
                                )
                                .await
                                .unwrap();
                                break;
                            }
                        }
                        other => panic!("unexpected rpc method {other}"),
                    }
                }
            }
            assert_eq!(credited_bytes as usize, ev_bytes.len());
            assert_eq!(doc_value["theme_hint"], "obsidian");
            assert_eq!(doc_value["spaces"][0]["id"], "s1");
        });

        let client = ProtocolClient::connect(client_r, client_w, HandshakeConfig::default())
            .await
            .unwrap();
        let mut sub = client
            .events_subscribe(&EventsSubscribeParams::default())
            .await
            .unwrap();
        let notif = sub.next().await.unwrap().unwrap();
        match notif {
            EventNotification::Event(ev) => {
                assert_eq!(
                    ev.kind,
                    EventKind::Doc {
                        name: "herdr-app".into(),
                        version: 2
                    }
                );
            }
            other => panic!("unexpected notification: {other:?}"),
        }

        let (doc, new_version) = update_herdr_app_doc(
            &client,
            None,
            DocCasConfig::default(),
            |doc: &mut Document| {
                if doc.spaces.iter().all(|s| s.id != "s1") {
                    doc.spaces.push(SharedSpace {
                        id: "s1".into(),
                        name: "main".into(),
                        folder: "/repo".into(),
                        tabs: vec![SharedTab {
                            id: "tab1".into(),
                            name: "shell".into(),
                            root: LayoutNode::terminal("p1", "t1"),
                            rest: serde_json::Map::new(),
                        }],
                        rest: serde_json::Map::new(),
                    });
                }
                CasDecision::Commit
            },
        )
        .await
        .unwrap();

        assert_eq!(new_version, 3);
        assert_eq!(doc.spaces.len(), 1);
        server.await.unwrap();
    }

    #[tokio::test]
    async fn per_channel_credit_window_sustains_transfers_above_256_kib_only_upon_consumption() {
        let (client_io, server_io) = tokio::io::duplex(64 * 1024);
        let (client_r, client_w) = tokio::io::split(client_io);
        let (server_r, mut server_w) = tokio::io::split(server_io);

        let total_bytes: usize = 512 * 1024;
        let chunk_size: usize = 16 * 1024;
        let (window_filled_tx, window_filled_rx) = oneshot::channel::<()>();

        let server = tokio::spawn(async move {
            let mut reader = BufReader::new(server_r);
            let mut line = String::new();
            reader.read_line(&mut line).await.unwrap();
            write_plain_json(&mut server_w, &hello_ok_json(&[FEATURE_FRAMED]))
                .await
                .unwrap();

            let attach_req = read_frame(&mut reader).await.unwrap().unwrap();
            let req: Value = serde_json::from_slice(&attach_req.payload).unwrap();
            let reply = json!({
                "jsonrpc": "2.0",
                "id": req["id"],
                "result": {
                    "channel": 2,
                    "terminal": fake_terminal_json("t1"),
                    "resize_notifications": false,
                    "automatic_input": false
                }
            });
            write_frame(
                &mut server_w,
                &Frame::data(0, reply.to_string().into_bytes()),
            )
            .await
            .unwrap();

            let mut credit = INITIAL_CREDIT_WINDOW as usize;
            let mut sent = 0usize;
            let mut window_filled_tx = Some(window_filled_tx);

            while sent < total_bytes {
                while credit > 0 && sent < total_bytes {
                    let take = chunk_size.min(credit).min(total_bytes - sent);
                    let byte = ((sent / chunk_size) & 0xff) as u8;
                    write_frame(&mut server_w, &Frame::data(2, vec![byte; take]))
                        .await
                        .unwrap();
                    sent += take;
                    credit -= take;
                }
                if let Some(tx) = window_filled_tx.take() {
                    // Initial 256 KiB exhausted; notify client to start draining.
                    assert_eq!(sent, INITIAL_CREDIT_WINDOW as usize);
                    let _ = tx.send(());
                }
                if sent < total_bytes {
                    let frame = read_frame(&mut reader).await.unwrap().unwrap();
                    assert_eq!(frame.channel, 2);
                    assert_eq!(frame.kind, FrameKind::Credit);
                    credit += frame.parse_credit().unwrap() as usize;
                }
            }
            write_frame(&mut server_w, &Frame::close(2, Vec::new()))
                .await
                .unwrap();
        });

        let client = ProtocolClient::connect(client_r, client_w, HandshakeConfig::default())
            .await
            .unwrap();
        let mut attached = client
            .terminal_attach(&TerminalAttachParams::interactive("t1", 80, 24))
            .await
            .unwrap();

        // Wait until server exhausts the initial 256 KiB window before reading anything.
        window_filled_rx.await.unwrap();

        let mut received = 0usize;
        while let Some(ev) = attached.recv().await {
            match ev {
                TerminalStreamEvent::Data(bytes) => received += bytes.len(),
                TerminalStreamEvent::Closed(_) => break,
                other => panic!("unexpected stream event: {other:?}"),
            }
        }
        assert_eq!(received, total_bytes);
        server.await.unwrap();
    }

    #[tokio::test]
    async fn disconnect_fails_inflight_calls_notifies_streams_and_automatic_input_uses_kind_six() {
        let (client_io, server_io) = tokio::io::duplex(8192);
        let (client_r, client_w) = tokio::io::split(client_io);
        let (server_r, mut server_w) = tokio::io::split(server_io);

        let server = tokio::spawn(async move {
            let mut reader = BufReader::new(server_r);
            let mut line = String::new();
            reader.read_line(&mut line).await.unwrap();
            write_plain_json(
                &mut server_w,
                &hello_ok_json(&[FEATURE_FRAMED, FEATURE_AUTOMATIC_INPUT]),
            )
            .await
            .unwrap();

            let attach_req = read_frame(&mut reader).await.unwrap().unwrap();
            let req: Value = serde_json::from_slice(&attach_req.payload).unwrap();
            let reply = json!({
                "jsonrpc": "2.0",
                "id": req["id"],
                "result": {
                    "channel": 4,
                    "terminal": fake_terminal_json("t1"),
                    "resize_notifications": true,
                    "automatic_input": true
                }
            });
            write_frame(
                &mut server_w,
                &Frame::data(0, reply.to_string().into_bytes()),
            )
            .await
            .unwrap();

            // Both frames may arrive in either order because channel 0 control preempts data.
            let mut saw_auto = false;
            let mut saw_rpc = false;
            while !saw_auto || !saw_rpc {
                let frame = read_frame(&mut reader).await.unwrap().unwrap();
                if frame.channel == 4 {
                    assert_eq!(frame.kind, FrameKind::AutomaticInput);
                    assert_eq!(frame.payload, b"\x1b[48;24;80t");
                    saw_auto = true;
                } else {
                    assert_eq!(frame.channel, CONTROL_CHANNEL);
                    saw_rpc = true;
                }
            }
            drop(server_w);
            drop(reader);
        });

        let client = ProtocolClient::connect(client_r, client_w, HandshakeConfig::default())
            .await
            .unwrap();
        let mut attached = client
            .terminal_attach(&TerminalAttachParams::interactive("t1", 80, 24))
            .await
            .unwrap();
        assert!(attached.supports_automatic_input());
        attached.send_automatic_input(b"\x1b[48;24;80t").unwrap();

        let inflight_err = client.server_status().await.unwrap_err();
        assert!(matches!(inflight_err, ProtocolError::Closed));
        assert_eq!(attached.recv().await, Some(TerminalStreamEvent::Lost));
        client.closed().await;
        assert!(client.is_closed());
        server.await.unwrap();
    }

    #[tokio::test]
    async fn cas_abort_skips_write_and_exhausted_conflicts_return_conflict_exhausted() {
        let (client_io, server_io) = tokio::io::duplex(16384);
        let (client_r, client_w) = tokio::io::split(client_io);
        let (server_r, mut server_w) = tokio::io::split(server_io);

        let server = tokio::spawn(async move {
            let mut reader = BufReader::new(server_r);
            let mut line = String::new();
            reader.read_line(&mut line).await.unwrap();
            write_plain_json(&mut server_w, &hello_ok_json(&[FEATURE_FRAMED]))
                .await
                .unwrap();

            let mut set_calls = 0usize;
            while let Some(frame) = read_frame(&mut reader).await.unwrap() {
                let req: Value = serde_json::from_slice(&frame.payload).unwrap();
                let id = req["id"].clone();
                match req["method"].as_str().unwrap() {
                    "doc.get" => {
                        let resp = json!({
                            "jsonrpc": "2.0",
                            "id": id,
                            "result": { "value": {"spaces": []}, "version": 4 }
                        });
                        write_frame(
                            &mut server_w,
                            &Frame::data(0, resp.to_string().into_bytes()),
                        )
                        .await
                        .unwrap();
                    }
                    "doc.set" => {
                        set_calls += 1;
                        let resp = json!({
                            "jsonrpc": "2.0",
                            "id": id,
                            "error": {
                                "code": -32000,
                                "message": "conflict",
                                "data": { "kind": "conflict" }
                            }
                        });
                        write_frame(
                            &mut server_w,
                            &Frame::data(0, resp.to_string().into_bytes()),
                        )
                        .await
                        .unwrap();
                        if set_calls == 2 {
                            break;
                        }
                    }
                    other => panic!("unexpected method {other}"),
                }
            }
            assert_eq!(set_calls, 2);
        });

        let client = ProtocolClient::connect(client_r, client_w, HandshakeConfig::default())
            .await
            .unwrap();

        // Abort performs only doc.get and zero doc.set calls.
        let (aborted_doc, version) =
            update_herdr_app_doc(&client, None, DocCasConfig { max_attempts: 2 }, |_| {
                CasDecision::Abort
            })
            .await
            .unwrap();
        assert_eq!(version, 4);
        assert!(aborted_doc.spaces.is_empty());

        // Continuous conflicts fail cleanly with ConflictExhausted.
        let err = update_herdr_app_doc(&client, None, DocCasConfig { max_attempts: 2 }, |_| {
            CasDecision::Commit
        })
        .await
        .unwrap_err();
        assert!(matches!(
            err,
            ProtocolError::ConflictExhausted { attempts: 2 }
        ));
        server.await.unwrap();
    }
}
