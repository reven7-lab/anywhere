//! Shared `herdr-app` layout document model and optimistic CAS helpers.

use crate::types::ProtocolError;
use serde::{Deserialize, Serialize};
use serde_json::{Map, Value};

/// Document name used to synchronize Spaces, Tabs, and Pane layout trees.
pub const HERDR_APP_DOC: &str = "herdr-app";

/// Top-level `doc("herdr-app")` payload.
#[derive(Debug, Clone, Default, PartialEq, Serialize, Deserialize)]
pub struct Document {
    #[serde(default)]
    pub spaces: Vec<SharedSpace>,
    /// Unknown top-level fields preserved across read/write cycles.
    #[serde(flatten)]
    pub rest: Map<String, Value>,
}

/// Machine-owned Space stored inside `doc("herdr-app")`.
#[derive(Debug, Clone, Default, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct SharedSpace {
    pub id: String,
    pub name: String,
    pub folder: String,
    pub tabs: Vec<SharedTab>,
    /// Unknown fields (such as desktop accent colors) preserved across writes.
    #[serde(flatten)]
    pub rest: Map<String, Value>,
}

/// Shared Tab inside a `SharedSpace`.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct SharedTab {
    #[serde(default)]
    pub id: String,
    #[serde(default)]
    pub name: String,
    #[serde(default = "LayoutNode::empty_row")]
    pub root: LayoutNode,
    /// Unknown fields (such as desktop-only extensions) preserved across writes.
    #[serde(flatten)]
    pub rest: Map<String, Value>,
}

/// Content rendered by a leaf block inside a `LayoutNode` tree.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
#[serde(untagged)]
pub enum LayoutContent {
    Terminal {
        terminal: String,
    },
    Mod {
        #[serde(rename = "mod")]
        name: String,
        #[serde(default, skip_serializing_if = "Value::is_null")]
        props: Value,
        #[serde(flatten)]
        rest: Map<String, Value>,
    },
    Context {
        #[serde(alias = "context")]
        tab: String,
        #[serde(flatten)]
        rest: Map<String, Value>,
    },
    Agent {
        agent: String,
    },
    Unknown(Value),
}

/// Floating pane attached to a `LayoutNode`.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct LayoutFloat {
    pub id: String,
    pub content: LayoutContent,
    #[serde(flatten)]
    pub rest: Map<String, Value>,
}

/// Structural kind of a `LayoutNode`.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
#[serde(tag = "type", rename_all = "lowercase")]
pub enum LayoutKind {
    Block {
        content: LayoutContent,
    },
    Row {
        #[serde(default)]
        children: Vec<LayoutNode>,
    },
    Column {
        #[serde(default)]
        children: Vec<LayoutNode>,
    },
    Stack {
        #[serde(default)]
        children: Vec<LayoutNode>,
        #[serde(default, skip_serializing_if = "Option::is_none")]
        active: Option<String>,
        #[serde(flatten)]
        rest: Map<String, Value>,
    },
}

/// Recursive Tab layout tree node compatible with `herdr-app`.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct LayoutNode {
    #[serde(default)]
    pub id: String,
    #[serde(flatten)]
    pub kind: LayoutKind,
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub floating: Vec<LayoutFloat>,
    /// Visual and future node properties preserved across read/write cycles.
    #[serde(flatten)]
    pub rest: Map<String, Value>,
}

impl LayoutNode {
    pub fn empty_row() -> Self {
        Self::row("", Vec::new())
    }

    pub fn block(id: impl Into<String>, content: LayoutContent) -> Self {
        Self {
            id: id.into(),
            kind: LayoutKind::Block { content },
            floating: Vec::new(),
            rest: Map::new(),
        }
    }

    pub fn terminal(id: impl Into<String>, terminal: impl Into<String>) -> Self {
        Self::block(
            id,
            LayoutContent::Terminal {
                terminal: terminal.into(),
            },
        )
    }

    pub fn row(id: impl Into<String>, children: Vec<LayoutNode>) -> Self {
        Self {
            id: id.into(),
            kind: LayoutKind::Row { children },
            floating: Vec::new(),
            rest: Map::new(),
        }
    }

    pub fn column(id: impl Into<String>, children: Vec<LayoutNode>) -> Self {
        Self {
            id: id.into(),
            kind: LayoutKind::Column { children },
            floating: Vec::new(),
            rest: Map::new(),
        }
    }

    pub fn children(&self) -> &[LayoutNode] {
        match &self.kind {
            LayoutKind::Row { children }
            | LayoutKind::Column { children }
            | LayoutKind::Stack { children, .. } => children,
            LayoutKind::Block { .. } => &[],
        }
    }

    pub fn children_mut(&mut self) -> Option<&mut Vec<LayoutNode>> {
        match &mut self.kind {
            LayoutKind::Row { children }
            | LayoutKind::Column { children }
            | LayoutKind::Stack { children, .. } => Some(children),
            LayoutKind::Block { .. } => None,
        }
    }

    /// Collects all terminal addresses referenced in blocks and floating panes in depth-first order.
    pub fn terminal_addresses(&self) -> Vec<&str> {
        let mut out = Vec::new();
        self.collect_terminals(&mut out);
        out
    }

    fn collect_terminals<'a>(&'a self, out: &mut Vec<&'a str>) {
        if let LayoutKind::Block {
            content: LayoutContent::Terminal { terminal },
        } = &self.kind
        {
            out.push(terminal.as_str());
        }
        for float in &self.floating {
            if let LayoutContent::Terminal { terminal } = &float.content {
                out.push(terminal.as_str());
            }
        }
        for child in self.children() {
            child.collect_terminals(out);
        }
    }

    /// Rewrites node, terminal, active-stack, and float identities without touching mod props.
    pub fn map_identities(&mut self, map: &impl Fn(&str) -> String) {
        self.id = map(&self.id);
        match &mut self.kind {
            LayoutKind::Block {
                content: LayoutContent::Terminal { terminal },
            } => *terminal = map(terminal),
            LayoutKind::Stack {
                active: Some(active),
                ..
            } => *active = map(active),
            _ => {}
        }
        for float in &mut self.floating {
            float.id = map(&float.id);
            if let LayoutContent::Terminal { terminal } = &mut float.content {
                *terminal = map(terminal);
            }
        }
        if let Some(children) = self.children_mut() {
            for child in children {
                child.map_identities(map);
            }
        }
    }
}

impl Document {
    /// Parses a JSON value returned by `doc.get`, treating `null` as an empty document.
    pub fn parse_value(value: &Value) -> Result<Self, ProtocolError> {
        if value.is_null() {
            return Ok(Self::default());
        }
        Ok(serde_json::from_value(value.clone())?)
    }
}

/// Qualifies a local identity with a machine prefix (`machine/id`).
pub fn qualify(id: &str, machine: Option<&str>) -> String {
    match machine {
        Some(machine) if !machine.is_empty() => format!("{machine}/{id}"),
        _ => id.to_owned(),
    }
}

/// Strips a matching `machine/` prefix from an identity.
pub fn local<'a>(id: &'a str, machine: Option<&str>) -> &'a str {
    machine
        .and_then(|m| id.strip_prefix(m)?.strip_prefix('/'))
        .unwrap_or(id)
}

/// Configuration for optimistic compare-and-swap document updates.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct DocCasConfig {
    pub max_attempts: usize,
}

impl Default for DocCasConfig {
    fn default() -> Self {
        Self { max_attempts: 5 }
    }
}

/// Decision returned by a CAS mutator closure.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum CasDecision {
    /// Persist the mutated document with `doc.set`.
    Commit,
    /// Stop without writing and return the latest fetched document and version.
    Abort,
}

/// Generic optimistic compare-and-swap read-modify-write loop over caller-provided `get`/`set`
/// callbacks, shared by `ProtocolClient` and transport adapters.
pub async fn run_doc_cas<T, E, GetFn, GetFut, SetFn, SetFut, IsConflict, Mutator>(
    config: DocCasConfig,
    mut get: GetFn,
    mut set: SetFn,
    is_conflict: IsConflict,
    mut mutator: Mutator,
) -> Result<(T, u64), E>
where
    T: Default + Serialize + serde::de::DeserializeOwned,
    E: From<ProtocolError>,
    GetFn: FnMut() -> GetFut,
    GetFut: std::future::Future<Output = Result<crate::types::DocGetResult, E>>,
    SetFn: FnMut(Value, u64) -> SetFut,
    SetFut: std::future::Future<Output = Result<crate::types::DocSetResult, E>>,
    IsConflict: Fn(&E) -> bool,
    Mutator: FnMut(&mut T) -> CasDecision,
{
    let attempts = config.max_attempts.max(1);
    for _ in 0..attempts {
        let current = get().await?;
        let mut doc: T = if current.value.is_null() {
            T::default()
        } else {
            serde_json::from_value(current.value).map_err(ProtocolError::from)?
        };
        if mutator(&mut doc) == CasDecision::Abort {
            return Ok((doc, current.version));
        }
        let encoded = serde_json::to_value(&doc).map_err(ProtocolError::from)?;
        match set(encoded, current.version).await {
            Ok(saved) => return Ok((doc, saved.version)),
            Err(ref err) if is_conflict(err) => continue,
            Err(err) => return Err(err),
        }
    }
    Err(ProtocolError::ConflictExhausted { attempts }.into())
}

/// Runs an optimistic compare-and-swap read-modify-write loop on a typed document.
pub async fn update_doc_cas<T, F>(
    client: &crate::client::ProtocolClient,
    name: &str,
    on: Option<&str>,
    config: DocCasConfig,
    mutator: F,
) -> Result<(T, u64), ProtocolError>
where
    T: Default + Serialize + serde::de::DeserializeOwned,
    F: FnMut(&mut T) -> CasDecision,
{
    run_doc_cas(
        config,
        || client.doc_get(name, on),
        |value, version| client.doc_set(name, value, version, on),
        |err| matches!(err, ProtocolError::Rpc(rpc) if rpc.is_conflict()),
        mutator,
    )
    .await
}

/// Runs an optimistic compare-and-swap read-modify-write loop on `doc("herdr-app")`.
pub async fn update_herdr_app_doc<F>(
    client: &crate::client::ProtocolClient,
    on: Option<&str>,
    config: DocCasConfig,
    mutator: F,
) -> Result<(Document, u64), ProtocolError>
where
    F: FnMut(&mut Document) -> CasDecision,
{
    update_doc_cas(client, HERDR_APP_DOC, on, config, mutator).await
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;

    #[test]
    fn round_trips_herdr_app_document_preserving_unknown_fields_at_every_level() {
        let raw = json!({
            "schema_hint": 2,
            "spaces": [{
                "id": "s1",
                "name": "anywhere",
                "folder": "/work/anywhere",
                "color": "teal",
                "tabs": [{
                    "id": "t1",
                    "name": "main",
                    "floating": [{
                        "pane": {"id": "q1", "type": "block", "content": {"terminal": "t9"}},
                        "rect": [0.2, 0.2, 0.6, 0.6]
                    }],
                    "root": {
                        "id": "r1",
                        "type": "row",
                        "gap": 8.0,
                        "children": [
                            {
                                "id": "p1",
                                "type": "block",
                                "content": {"terminal": "t1"},
                                "size": {"weight": 2.0},
                                "floating": [{
                                    "id": "f1",
                                    "content": {"terminal": "t2"},
                                    "edge": "right",
                                    "peek": 24.0
                                }]
                            },
                            {
                                "id": "st1",
                                "type": "stack",
                                "active": "p2",
                                "header": {"content": "tabs", "height": 30.0},
                                "children": [
                                    {
                                        "id": "p2",
                                        "type": "block",
                                        "content": {"mod": "files", "props": {"terminal": "t1"}}
                                    }
                                ]
                            }
                        ]
                    }
                }]
            }]
        });

        let doc = Document::parse_value(&raw).unwrap();
        assert_eq!(doc.spaces.len(), 1);
        assert_eq!(doc.spaces[0].rest.get("color"), Some(&json!("teal")));
        assert_eq!(
            doc.spaces[0].tabs[0].root.terminal_addresses(),
            vec!["t1", "t2"]
        );

        let serialized = serde_json::to_value(&doc).unwrap();
        assert_eq!(serialized, raw);
        assert!(!serde_json::to_string(&doc).unwrap().contains("\"rest\""));
    }

    #[test]
    fn omitted_fields_and_null_value_default_cleanly() {
        assert_eq!(
            Document::parse_value(&Value::Null).unwrap(),
            Document::default()
        );
        assert_eq!(
            Document::parse_value(&json!({})).unwrap(),
            Document::default()
        );

        let minimal = Document::parse_value(&json!({
            "spaces": [{"id": "s1", "tabs": [{"id": "tab1"}]}]
        }))
        .unwrap();
        assert_eq!(minimal.spaces[0].name, "");
        assert_eq!(minimal.spaces[0].folder, "");
        assert_eq!(minimal.spaces[0].tabs[0].name, "");
        assert!(minimal.spaces[0].tabs[0].root.children().is_empty());
    }

    #[test]
    fn identity_mapping_qualifies_and_strips_without_altering_mod_props() {
        let mut root = LayoutNode::row(
            "r1",
            vec![
                LayoutNode::terminal("p1", "t1"),
                LayoutNode::block(
                    "m1",
                    LayoutContent::Mod {
                        name: "changes".into(),
                        props: json!({"terminal": "t1"}),
                        rest: Map::new(),
                    },
                ),
            ],
        );

        root.map_identities(&|id| qualify(id, Some("box")));
        assert_eq!(root.id, "box/r1");
        assert_eq!(root.terminal_addresses(), vec!["box/t1"]);
        match &root.children()[1].kind {
            LayoutKind::Block {
                content: LayoutContent::Mod { props, .. },
            } => assert_eq!(props["terminal"], "t1"),
            other => panic!("unexpected node kind: {other:?}"),
        }

        root.map_identities(&|id| local(id, Some("box")).to_owned());
        assert_eq!(root.id, "r1");
        assert_eq!(root.terminal_addresses(), vec!["t1"]);
    }
}
