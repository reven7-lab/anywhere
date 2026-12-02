//! `events.subscribe` cross-frame NDJSON line buffering, typed events, and snapshot tracking.

use crate::labels::seen_turn;
use crate::types::{Foreground, ProtocolError, Status, StatusState, SubscribeResult, Terminal};
use crate::wire::WireError;
use serde::{Deserialize, Serialize};
use serde_json::Value;
use std::collections::{BTreeMap, HashMap};

/// Default maximum buffered bytes for a single NDJSON event line (16 MiB).
pub const MAX_EVENT_LINE_BYTES: usize = 16 * 1024 * 1024;

/// Payload of `lost` and `finished` terminal lifecycle events.
#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize)]
pub struct TerminalEndData {
    #[serde(default)]
    pub reason: Option<String>,
    #[serde(default)]
    pub exit_code: Option<i32>,
    #[serde(default)]
    pub signal: Option<i32>,
    #[serde(default)]
    pub finished_ms: Option<u64>,
}

/// Payload of a `status` event.
#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize)]
pub struct StatusEventData {
    #[serde(default)]
    pub status: Option<Status>,
    #[serde(default)]
    pub records: BTreeMap<String, Status>,
    #[serde(default)]
    pub reported: bool,
    #[serde(default)]
    pub status_ms: Option<u64>,
}

/// Payload of a `labels` event.
#[derive(Debug, Clone, Default, PartialEq, Serialize, Deserialize)]
pub struct LabelsEventData {
    #[serde(default)]
    pub labels: BTreeMap<String, String>,
    #[serde(default)]
    pub record: Option<Box<Terminal>>,
}

/// Typed representation of all 13 event kinds plus forward-compatible unknown kinds.
#[derive(Debug, Clone, PartialEq)]
pub enum EventKind {
    Created(Box<Terminal>),
    Lost(TerminalEndData),
    Restarted(Box<Terminal>),
    Keep {
        keep: bool,
    },
    Finished(TerminalEndData),
    Removed,
    Status(StatusEventData),
    Turn {
        turn: u64,
        state: Option<StatusState>,
    },
    Title {
        title: String,
    },
    Labels(LabelsEventData),
    Size {
        cols: u16,
        rows: u16,
    },
    Foreground(Option<Foreground>),
    Doc {
        name: String,
        version: u64,
    },
    Unknown {
        event_type: String,
        data: Value,
    },
}

/// Single `event` notification emitted on an `events.subscribe` stream.
#[derive(Debug, Clone, PartialEq)]
pub struct CoreEvent {
    pub seq: u64,
    pub terminal: Option<String>,
    pub machine: Option<String>,
    pub kind: EventKind,
}

/// Any notification frame line emitted on an `events.subscribe` stream.
#[derive(Debug, Clone, PartialEq)]
pub enum EventNotification {
    Event(CoreEvent),
    Heartbeat { seq: u64 },
    Missed { seq: u64, terminals: Vec<Terminal> },
}

/// Buffers arbitrary `DATA` frame byte chunks and parses newline-delimited JSON notifications.
pub struct EventLineDecoder {
    pending: Vec<u8>,
    max_line_bytes: usize,
}

impl Default for EventLineDecoder {
    fn default() -> Self {
        Self::new(MAX_EVENT_LINE_BYTES)
    }
}

impl EventLineDecoder {
    pub fn new(max_line_bytes: usize) -> Self {
        Self {
            pending: Vec::new(),
            max_line_bytes,
        }
    }

    /// Feeds raw bytes from a `DATA` frame and returns every complete notification parsed so far.
    pub fn push_chunk(&mut self, bytes: &[u8]) -> Vec<Result<EventNotification, ProtocolError>> {
        self.pending.extend_from_slice(bytes);
        let mut out = Vec::new();
        let mut consumed = 0;

        for (idx, &byte) in self.pending.iter().enumerate() {
            if byte == b'\n' {
                let mut slice = &self.pending[consumed..idx];
                consumed = idx + 1;
                if slice.ends_with(b"\r") {
                    slice = &slice[..slice.len() - 1];
                }
                if slice.is_empty() {
                    continue;
                }
                if slice.len() > self.max_line_bytes {
                    out.push(Err(ProtocolError::Wire(WireError::LineTooLong {
                        max_len: self.max_line_bytes,
                    })));
                } else {
                    out.push(parse_notification_line(slice));
                }
            }
        }

        if consumed > 0 {
            self.pending.drain(..consumed);
        }
        if self.pending.len() > self.max_line_bytes {
            self.pending.clear();
            out.push(Err(ProtocolError::Wire(WireError::LineTooLong {
                max_len: self.max_line_bytes,
            })));
        }
        out
    }

    pub fn pending_len(&self) -> usize {
        self.pending.len()
    }
}

/// Summary of state changes produced when applying one or more notifications.
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct EventApplyDelta {
    pub terminals_changed: bool,
    pub docs_dirty: bool,
    pub heartbeat: bool,
    pub missed: bool,
    pub changed_docs: Vec<(Option<String>, String, u64)>,
}

/// Tracks the live terminal snapshot and sequence counter for an `events.subscribe` stream.
#[derive(Debug, Clone, Default)]
pub struct EventState {
    seq: u64,
    terminals: Vec<Terminal>,
    seen_highwater: HashMap<String, u64>,
    resynced: bool,
}

impl EventState {
    pub fn from_snapshot(snapshot: SubscribeResult) -> Self {
        Self {
            seq: snapshot.seq,
            terminals: snapshot.terminals,
            seen_highwater: HashMap::new(),
            resynced: true,
        }
    }

    pub fn seq(&self) -> u64 {
        self.seq
    }

    pub fn terminals(&self) -> &[Terminal] {
        &self.terminals
    }

    pub fn live_terminals(&self) -> Vec<&Terminal> {
        self.terminals
            .iter()
            .filter(|t| t.state == "live")
            .collect()
    }

    /// Takes the highest `herdr.seen` turn observed per terminal since the last call,
    /// along with whether a full snapshot replacement occurred.
    pub fn take_seen_highwater(&mut self) -> (HashMap<String, u64>, bool) {
        (
            std::mem::take(&mut self.seen_highwater),
            std::mem::take(&mut self.resynced),
        )
    }

    /// Applies one decoded notification, ignoring stale sequence numbers.
    pub fn apply(&mut self, notification: EventNotification) -> EventApplyDelta {
        let mut delta = EventApplyDelta::default();
        match notification {
            EventNotification::Heartbeat { .. } => {
                delta.heartbeat = true;
            }
            EventNotification::Missed { seq, terminals } => {
                self.seq = seq;
                self.terminals = terminals;
                self.resynced = true;
                delta.missed = true;
                delta.terminals_changed = true;
                delta.docs_dirty = true;
            }
            EventNotification::Event(event) => {
                if event.seq <= self.seq {
                    return delta;
                }
                self.seq = event.seq;
                match event.kind {
                    EventKind::Doc { name, version } => {
                        delta.docs_dirty = true;
                        delta.changed_docs.push((event.machine, name, version));
                    }
                    kind => {
                        let Some(address) = event.terminal.as_deref() else {
                            return delta;
                        };
                        delta.terminals_changed = self.apply_terminal_event(address, kind);
                    }
                }
            }
        }
        delta
    }

    fn note_seen(&mut self, address: &str, labels: &BTreeMap<String, String>) {
        let Some(turn) = seen_turn(labels) else {
            return;
        };
        let high = self.seen_highwater.entry(address.to_owned()).or_default();
        *high = (*high).max(turn);
    }

    fn apply_terminal_event(&mut self, address: &str, kind: EventKind) -> bool {
        match &kind {
            EventKind::Created(term) | EventKind::Restarted(term) => {
                self.note_seen(address, &term.labels);
            }
            EventKind::Labels(data) => {
                let labels = data
                    .record
                    .as_ref()
                    .map(|r| &r.labels)
                    .unwrap_or(&data.labels);
                self.note_seen(address, labels);
            }
            _ => {}
        }

        let pos = self.terminals.iter().position(|t| t.address == address);
        match kind {
            EventKind::Created(term) | EventKind::Restarted(term) => {
                match pos {
                    Some(idx) => self.terminals[idx] = *term,
                    None => self.terminals.push(*term),
                }
                true
            }
            EventKind::Labels(LabelsEventData {
                record: Some(mut record),
                ..
            }) => {
                match pos {
                    Some(idx) => {
                        let prev = &self.terminals[idx];
                        let same_state = prev.status.as_ref().map(|s| &s.state)
                            == record.status.as_ref().map(|s| &s.state);
                        if same_state {
                            record.status_ms = match (prev.status_ms, record.status_ms) {
                                (Some(a), Some(b)) => Some(a.max(b)),
                                (Some(a), None) => Some(a),
                                (None, b) => b,
                            };
                        }
                        self.terminals[idx] = *record;
                    }
                    None => self.terminals.push(*record),
                }
                true
            }
            EventKind::Removed => {
                if let Some(idx) = pos {
                    self.terminals.remove(idx);
                    true
                } else {
                    false
                }
            }
            other => {
                let Some(idx) = pos else {
                    return false;
                };
                let term = &mut self.terminals[idx];
                match other {
                    EventKind::Lost(end) => {
                        term.state = "live".to_owned();
                        term.pid = None;
                        term.reason = end.reason;
                        term.exit_code = end.exit_code;
                        term.signal = end.signal;
                        term.finished_ms = end.finished_ms;
                        term.foreground = None;
                    }
                    EventKind::Finished(end) => {
                        term.state = "finished".to_owned();
                        term.reason = end.reason;
                        term.exit_code = end.exit_code;
                        term.signal = end.signal;
                        term.finished_ms = end.finished_ms;
                        term.foreground = None;
                    }
                    EventKind::Keep { keep } => term.keep = keep,
                    EventKind::Status(data) => {
                        term.status = data.status;
                        term.records = data.records;
                        term.reported = data.reported;
                        if let Some(ms) = data.status_ms.filter(|&ms| ms > 0) {
                            term.status_ms = Some(ms);
                        }
                    }
                    EventKind::Turn { turn, .. } => term.turn = turn,
                    EventKind::Title { title } => term.title = title,
                    EventKind::Labels(data) => term.labels = data.labels,
                    EventKind::Size { cols, rows } => {
                        term.cols = cols;
                        term.rows = rows;
                    }
                    EventKind::Foreground(fg) => term.foreground = fg,
                    EventKind::Unknown { .. }
                    | EventKind::Doc { .. }
                    | EventKind::Created(_)
                    | EventKind::Restarted(_)
                    | EventKind::Removed => return false,
                }
                true
            }
        }
    }
}

/// Parses a single JSON notification line from `events.subscribe`.
pub fn parse_notification_line(line: &[u8]) -> Result<EventNotification, ProtocolError> {
    let raw: Value = serde_json::from_slice(line)?;
    let method =
        raw.get("method")
            .and_then(Value::as_str)
            .ok_or_else(|| ProtocolError::InvalidPayload {
                context: "events.subscribe".into(),
                detail: "notification missing method field".into(),
            })?;
    let params = raw.get("params").cloned().unwrap_or(Value::Null);

    match method {
        "heartbeat" => {
            let seq = params.get("seq").and_then(Value::as_u64).unwrap_or(0);
            Ok(EventNotification::Heartbeat { seq })
        }
        "missed" => {
            #[derive(Deserialize)]
            struct MissedParams {
                #[serde(default)]
                seq: u64,
                #[serde(default)]
                terminals: Vec<Terminal>,
            }
            let missed: MissedParams = serde_json::from_value(params)?;
            Ok(EventNotification::Missed {
                seq: missed.seq,
                terminals: missed.terminals,
            })
        }
        "event" => {
            let seq = params.get("seq").and_then(Value::as_u64).unwrap_or(0);
            let event_type = params.get("type").and_then(Value::as_str).ok_or_else(|| {
                ProtocolError::InvalidPayload {
                    context: "event".into(),
                    detail: "event notification missing type field".into(),
                }
            })?;
            let terminal = params
                .get("terminal")
                .and_then(Value::as_str)
                .map(str::to_owned);
            let machine = params
                .get("machine")
                .and_then(Value::as_str)
                .map(str::to_owned);
            let data = params.get("data").cloned().unwrap_or(Value::Null);

            let kind = match event_type {
                "created" => EventKind::Created(Box::new(serde_json::from_value(data)?)),
                "lost" => EventKind::Lost(serde_json::from_value(data)?),
                "restarted" => EventKind::Restarted(Box::new(serde_json::from_value(data)?)),
                "keep" => EventKind::Keep {
                    keep: data.get("keep").and_then(Value::as_bool).unwrap_or(false),
                },
                "finished" => EventKind::Finished(serde_json::from_value(data)?),
                "removed" => EventKind::Removed,
                "status" => EventKind::Status(serde_json::from_value(data)?),
                "turn" => EventKind::Turn {
                    turn: data.get("turn").and_then(Value::as_u64).unwrap_or(0),
                    state: data
                        .get("state")
                        .and_then(Value::as_str)
                        .map(StatusState::from),
                },
                "title" => EventKind::Title {
                    title: data
                        .get("title")
                        .and_then(Value::as_str)
                        .unwrap_or_default()
                        .to_owned(),
                },
                "labels" => EventKind::Labels(serde_json::from_value(data)?),
                "size" => EventKind::Size {
                    cols: data.get("cols").and_then(Value::as_u64).unwrap_or(0) as u16,
                    rows: data.get("rows").and_then(Value::as_u64).unwrap_or(0) as u16,
                },
                "foreground" => EventKind::Foreground(if data.is_null() {
                    None
                } else {
                    Some(serde_json::from_value(data)?)
                }),
                "doc" => EventKind::Doc {
                    name: data
                        .get("name")
                        .and_then(Value::as_str)
                        .unwrap_or_default()
                        .to_owned(),
                    version: data.get("version").and_then(Value::as_u64).unwrap_or(0),
                },
                other => EventKind::Unknown {
                    event_type: other.to_owned(),
                    data,
                },
            };

            Ok(EventNotification::Event(CoreEvent {
                seq,
                terminal,
                machine,
                kind,
            }))
        }
        other => Err(ProtocolError::InvalidPayload {
            context: "events.subscribe".into(),
            detail: format!("unknown notification method `{other}`"),
        }),
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::types::BlockedKind;
    use serde_json::json;

    fn sample_terminal(address: &str) -> Terminal {
        serde_json::from_value(json!({
            "address": address,
            "labels": {},
            "argv": ["sh"],
            "cwd": "/tmp",
            "state": "live",
            "pid": 100,
            "created_ms": 1_000,
            "screen": "exact",
            "cols": 80,
            "rows": 24,
            "title": "",
            "keep": false,
            "reported": false,
            "turn": 0
        }))
        .unwrap()
    }

    fn event_line(seq: u64, event_type: &str, terminal: Option<&str>, data: Value) -> Vec<u8> {
        let mut params = json!({
            "seq": seq,
            "type": event_type,
            "data": data,
        });
        if let Some(addr) = terminal {
            params["terminal"] = json!(addr);
        }
        format!(
            "{}\n",
            json!({"jsonrpc": "2.0", "method": "event", "params": params})
        )
        .into_bytes()
    }

    #[test]
    fn decoder_reassembles_lines_across_every_possible_byte_boundary_and_multibyte_utf8() {
        let line = event_line(42, "title", Some("t1"), json!({"title": "编译完成 🚀"}));
        for split_at in 1..line.len() {
            let mut decoder = EventLineDecoder::default();
            assert!(decoder.push_chunk(&line[..split_at]).is_empty());
            let mut got = decoder.push_chunk(&line[split_at..]);
            assert_eq!(got.len(), 1);
            assert_eq!(decoder.pending_len(), 0);
            let EventNotification::Event(ev) = got.pop().unwrap().unwrap() else {
                panic!("expected event");
            };
            assert_eq!(ev.seq, 42);
            assert_eq!(
                ev.kind,
                EventKind::Title {
                    title: "编译完成 🚀".into()
                }
            );
        }

        // Multiple notifications inside one chunk + tiny 3-byte chunks.
        let mut combined = Vec::new();
        combined
            .extend_from_slice(br#"{"jsonrpc":"2.0","method":"heartbeat","params":{"seq":42}}"#);
        combined.push(b'\n');
        combined.extend_from_slice(
            br#"{"jsonrpc":"2.0","method":"event","params":{"seq":43,"type":"doc","machine":"box","data":{"name":"herdr-app","version":7}}}"#,
        );
        combined.push(b'\n');

        let mut decoder = EventLineDecoder::default();
        let mut out = Vec::new();
        for chunk in combined.chunks(3) {
            out.extend(decoder.push_chunk(chunk));
        }
        assert_eq!(out.len(), 2);
        assert_eq!(
            out[0].as_ref().unwrap(),
            &EventNotification::Heartbeat { seq: 42 }
        );
        let EventNotification::Event(doc_ev) = out[1].as_ref().unwrap() else {
            panic!("expected doc event");
        };
        assert_eq!(doc_ev.machine.as_deref(), Some("box"));
        assert_eq!(
            doc_ev.kind,
            EventKind::Doc {
                name: "herdr-app".into(),
                version: 7
            }
        );
    }

    #[test]
    fn event_state_applies_all_thirteen_event_types_stale_filter_heartbeat_and_missed_recovery() {
        let mut state = EventState::from_snapshot(SubscribeResult {
            seq: 5,
            terminals: vec![sample_terminal("t1")],
            channel: Some(1),
        });
        assert_eq!(state.take_seen_highwater(), (HashMap::new(), true));

        // Stale event (seq <= 5) is ignored.
        let stale = parse_notification_line(&event_line(
            5,
            "title",
            Some("t1"),
            json!({"title": "stale"}),
        ))
        .unwrap();
        assert!(!state.apply(stale).terminals_changed);
        assert_eq!(state.terminals()[0].title, "");

        // 1. created
        let t2 = sample_terminal("t2");
        let created = parse_notification_line(&event_line(
            6,
            "created",
            Some("t2"),
            serde_json::to_value(&t2).unwrap(),
        ))
        .unwrap();
        assert!(state.apply(created).terminals_changed);
        assert_eq!(state.terminals().len(), 2);

        // 2. title
        let title = parse_notification_line(&event_line(
            7,
            "title",
            Some("t1"),
            json!({"title": "build"}),
        ))
        .unwrap();
        assert!(state.apply(title).terminals_changed);
        assert_eq!(state.terminals()[0].title, "build");

        // 3. status (sets status_ms, then preserves it when omitted by older cores)
        let status1 = parse_notification_line(&event_line(
            8,
            "status",
            Some("t2"),
            json!({
                "status": {"state": "blocked", "kind": "permission", "app": "pi"},
                "records": {"sub": {"state": "working"}},
                "reported": true,
                "status_ms": 5000
            }),
        ))
        .unwrap();
        assert!(state.apply(status1).terminals_changed);
        assert_eq!(
            state.terminals()[1].status.as_ref().unwrap().kind,
            Some(BlockedKind::Permission)
        );
        assert_eq!(state.terminals()[1].status_ms, Some(5000));

        let status2 = parse_notification_line(&event_line(
            9,
            "status",
            Some("t2"),
            json!({
                "status": {"state": "working", "app": "pi"},
                "records": {},
                "reported": true
            }),
        ))
        .unwrap();
        assert!(state.apply(status2).terminals_changed);
        assert_eq!(state.terminals()[1].status_ms, Some(5000));

        // 4. turn
        let turn = parse_notification_line(&event_line(
            10,
            "turn",
            Some("t2"),
            json!({"turn": 3, "state": "done"}),
        ))
        .unwrap();
        assert!(state.apply(turn).terminals_changed);
        assert_eq!(state.terminals()[1].turn, 3);

        // 5. labels (tracks highest herdr.seen even when a later mark-unread lowers it)
        let lbl1 = parse_notification_line(&event_line(
            11,
            "labels",
            Some("t2"),
            json!({"labels": {"herdr.seen": "3", "herdr.pinned": "1"}}),
        ))
        .unwrap();
        let lbl2 = parse_notification_line(&event_line(
            12,
            "labels",
            Some("t2"),
            json!({"labels": {"herdr.seen": "2", "herdr.pinned": "1"}}),
        ))
        .unwrap();
        state.apply(lbl1);
        state.apply(lbl2);
        assert_eq!(
            state.terminals()[1]
                .labels
                .get("herdr.seen")
                .map(String::as_str),
            Some("2")
        );
        assert_eq!(
            state.take_seen_highwater(),
            (HashMap::from([("t2".into(), 3)]), false)
        );

        // 6. keep
        let keep =
            parse_notification_line(&event_line(13, "keep", Some("t2"), json!({"keep": true})))
                .unwrap();
        assert!(state.apply(keep).terminals_changed);
        assert!(state.terminals()[1].keep);

        // 7. size
        let size = parse_notification_line(&event_line(
            14,
            "size",
            Some("t2"),
            json!({"cols": 132, "rows": 40}),
        ))
        .unwrap();
        assert!(state.apply(size).terminals_changed);
        assert_eq!(
            (state.terminals()[1].cols, state.terminals()[1].rows),
            (132, 40)
        );

        // 8. foreground
        let fg = parse_notification_line(&event_line(
            15,
            "foreground",
            Some("t2"),
            json!({"pid": 999, "name": "codex", "argv": ["codex"], "cwd": "/repo"}),
        ))
        .unwrap();
        assert!(state.apply(fg).terminals_changed);
        assert_eq!(
            state.terminals()[1].foreground.as_ref().unwrap().cwd,
            "/repo"
        );

        // 9. lost (kept terminal remains live, pid/foreground cleared)
        let lost = parse_notification_line(&event_line(
            16,
            "lost",
            Some("t2"),
            json!({"reason": "holder_lost", "exit_code": null, "signal": null, "finished_ms": null}),
        ))
        .unwrap();
        assert!(state.apply(lost).terminals_changed);
        assert_eq!(state.terminals()[1].state, "live");
        assert_eq!(state.terminals()[1].pid, None);
        assert_eq!(state.terminals()[1].foreground, None);

        // 10. restarted
        let mut restarted_term = sample_terminal("t2");
        restarted_term.pid = Some(222);
        let restarted = parse_notification_line(&event_line(
            17,
            "restarted",
            Some("t2"),
            serde_json::to_value(&restarted_term).unwrap(),
        ))
        .unwrap();
        assert!(state.apply(restarted).terminals_changed);
        assert_eq!(state.terminals()[1].pid, Some(222));

        // 11. finished
        let finished = parse_notification_line(&event_line(
            18,
            "finished",
            Some("t1"),
            json!({"reason": "exited", "exit_code": 0, "signal": null, "finished_ms": 9999}),
        ))
        .unwrap();
        assert!(state.apply(finished).terminals_changed);
        assert_eq!(state.terminals()[0].state, "finished");
        assert_eq!(state.live_terminals().len(), 1);

        // 12. removed
        let removed =
            parse_notification_line(&event_line(19, "removed", Some("t1"), json!({}))).unwrap();
        assert!(state.apply(removed).terminals_changed);
        assert_eq!(state.terminals().len(), 1);

        // 13. doc
        let doc = parse_notification_line(&event_line(
            20,
            "doc",
            None,
            json!({"name": "herdr-app", "version": 4}),
        ))
        .unwrap();
        let doc_delta = state.apply(doc);
        assert!(doc_delta.docs_dirty);
        assert_eq!(doc_delta.changed_docs, vec![(None, "herdr-app".into(), 4)]);

        // heartbeat
        let hb = state.apply(EventNotification::Heartbeat { seq: 20 });
        assert!(hb.heartbeat);
        assert!(!hb.terminals_changed);

        // missed replaces snapshot and marks docs dirty
        let missed = state.apply(EventNotification::Missed {
            seq: 50,
            terminals: vec![sample_terminal("t9")],
        });
        assert!(missed.missed && missed.terminals_changed && missed.docs_dirty);
        assert_eq!(state.seq(), 50);
        assert_eq!(state.terminals().len(), 1);
        assert_eq!(state.terminals()[0].address, "t9");
        assert!(state.take_seen_highwater().1);
    }
}
