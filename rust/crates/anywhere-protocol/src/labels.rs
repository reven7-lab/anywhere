//! Shared terminal label helpers (`herdr.seen`, `herdr.pinned`, `herdr.space`, `herdr.tab`).

use std::collections::BTreeMap;

pub const LABEL_SEEN: &str = "herdr.seen";
pub const LABEL_PINNED: &str = "herdr.pinned";
pub const LABEL_SPACE: &str = "herdr.space";
pub const LABEL_TAB: &str = "herdr.tab";

/// Returns the parsed `herdr.seen` turn when present and numeric.
/// A missing label returns `None` rather than `Some(0)`.
pub fn seen_turn(labels: &BTreeMap<String, String>) -> Option<u64> {
    labels.get(LABEL_SEEN)?.parse::<u64>().ok()
}

/// Builds a `terminal.label` patch setting `herdr.seen=<turn>`.
pub fn set_seen_patch(turn: u64) -> BTreeMap<String, String> {
    BTreeMap::from([(LABEL_SEEN.to_owned(), turn.to_string())])
}

/// Builds a `herdr.seen` write only when the label is missing or `turn` is higher than recorded.
pub fn raise_seen_patch(
    labels: &BTreeMap<String, String>,
    turn: u64,
) -> Option<BTreeMap<String, String>> {
    match seen_turn(labels) {
        Some(current) if turn <= current => None,
        _ => Some(set_seen_patch(turn)),
    }
}

/// Builds the mark-unread downward write (`herdr.seen=<turn - 1>`).
/// Returns `None` at turn 0 because no turn has completed yet.
pub fn mark_unread_patch(turn: u64) -> Option<BTreeMap<String, String>> {
    turn.checked_sub(1).map(set_seen_patch)
}

/// Returns `true` when `herdr.pinned` is present and non-empty.
pub fn is_pinned(labels: &BTreeMap<String, String>) -> bool {
    labels.get(LABEL_PINNED).is_some_and(|v| !v.is_empty())
}

/// Builds a `terminal.label` patch that sets (`"1"`) or clears (`""`) `herdr.pinned`.
pub fn set_pinned_patch(pinned: bool) -> BTreeMap<String, String> {
    let value = if pinned { "1" } else { "" };
    BTreeMap::from([(LABEL_PINNED.to_owned(), value.to_owned())])
}

/// Returns the non-empty `herdr.space` label value if present.
pub fn space_label(labels: &BTreeMap<String, String>) -> Option<&str> {
    labels
        .get(LABEL_SPACE)
        .map(String::as_str)
        .filter(|s| !s.is_empty())
}

/// Returns the non-empty `herdr.tab` label value if present.
pub fn tab_label(labels: &BTreeMap<String, String>) -> Option<&str> {
    labels
        .get(LABEL_TAB)
        .map(String::as_str)
        .filter(|s| !s.is_empty())
}

/// Builds optional placement labels (`herdr.space` / `herdr.tab`) for newly launched terminals.
pub fn placement_labels(space: Option<&str>, tab: Option<&str>) -> BTreeMap<String, String> {
    let mut labels = BTreeMap::new();
    if let Some(space) = space.filter(|s| !s.is_empty()) {
        labels.insert(LABEL_SPACE.to_owned(), space.to_owned());
    }
    if let Some(tab) = tab.filter(|s| !s.is_empty()) {
        labels.insert(LABEL_TAB.to_owned(), tab.to_owned());
    }
    labels
}

/// Builds initial labels for a client-launched terminal (`herdr.seen=0` plus optional space/tab).
pub fn initial_agent_labels(space: Option<&str>, tab: Option<&str>) -> BTreeMap<String, String> {
    let mut labels = placement_labels(space, tab);
    labels.insert(LABEL_SEEN.to_owned(), "0".to_owned());
    labels
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn missing_seen_label_is_none_not_zero() {
        let empty = BTreeMap::new();
        assert_eq!(seen_turn(&empty), None);

        let zero = BTreeMap::from([(LABEL_SEEN.into(), "0".into())]);
        assert_eq!(seen_turn(&zero), Some(0));

        let invalid = BTreeMap::from([(LABEL_SEEN.into(), "not-a-number".into())]);
        assert_eq!(seen_turn(&invalid), None);
    }

    #[test]
    fn raise_seen_only_writes_when_missing_or_strictly_higher() {
        let empty = BTreeMap::new();
        assert_eq!(
            raise_seen_patch(&empty, 0),
            Some(BTreeMap::from([(LABEL_SEEN.into(), "0".into())]))
        );

        let current = BTreeMap::from([(LABEL_SEEN.into(), "3".into())]);
        assert_eq!(raise_seen_patch(&current, 2), None);
        assert_eq!(raise_seen_patch(&current, 3), None);
        assert_eq!(
            raise_seen_patch(&current, 4),
            Some(BTreeMap::from([(LABEL_SEEN.into(), "4".into())]))
        );
    }

    #[test]
    fn mark_unread_lowers_turn_by_one_and_ignores_turn_zero() {
        assert_eq!(mark_unread_patch(0), None);
        assert_eq!(
            mark_unread_patch(1),
            Some(BTreeMap::from([(LABEL_SEEN.into(), "0".into())]))
        );
        assert_eq!(
            mark_unread_patch(7),
            Some(BTreeMap::from([(LABEL_SEEN.into(), "6".into())]))
        );
    }

    #[test]
    fn pinned_and_placement_labels_follow_empty_string_removal_contract() {
        let empty = BTreeMap::new();
        assert!(!is_pinned(&empty));

        let cleared = set_pinned_patch(false);
        assert_eq!(cleared.get(LABEL_PINNED).map(String::as_str), Some(""));
        assert!(!is_pinned(&cleared));

        let pinned = set_pinned_patch(true);
        assert_eq!(pinned.get(LABEL_PINNED).map(String::as_str), Some("1"));
        assert!(is_pinned(&pinned));

        let placed = initial_agent_labels(Some("space-a"), Some("tab-b"));
        assert_eq!(seen_turn(&placed), Some(0));
        assert_eq!(space_label(&placed), Some("space-a"));
        assert_eq!(tab_label(&placed), Some("tab-b"));

        let blank = placement_labels(Some(""), None);
        assert!(blank.is_empty());
        assert_eq!(space_label(&blank), None);
        assert_eq!(tab_label(&blank), None);
    }
}
