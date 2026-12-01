use anywhere_vt::{SearchStatus, VtTerminal};

#[test]
fn incrementally_searches_active_and_scrollback_and_emits_viewport_highlights() {
    let mut term = VtTerminal::new(40, 4).expect("terminal creation succeeds");

    // Push lines into scrollback so older matches live above the viewport.
    term.write(b"alpha match first\r\n");
    for i in 0..8 {
        term.write(format!("filler line {i}\r\n").as_bytes());
    }
    term.write(b"second MATCH in active");

    term.search_set_query(Some("match"))
        .expect("set search query");

    // Drive search incrementally via feed + tick until Complete.
    let mut iterations = 0;
    loop {
        iterations += 1;
        assert!(
            iterations < 128,
            "incremental search should converge quickly"
        );
        let state = term.search_state().expect("search state");
        match state.status {
            SearchStatus::FeedRequired => term.search_feed().expect("search feed"),
            SearchStatus::Running => {
                let _ = term.search_tick().expect("search tick");
            }
            SearchStatus::Complete => break,
        }
    }

    let state = term.search_state().expect("completed search state");
    assert_eq!(state.query.as_deref(), Some("match"));
    assert_eq!(state.total_matches, 2);
    assert_eq!(state.selected_index, None);
    assert_eq!(state.viewport_highlights.len(), 1);
    assert_eq!(state.viewport_highlights[0].start_col, 7);
    assert_eq!(state.viewport_highlights[0].end_col, 11);
    assert!(!state.viewport_highlights[0].is_selected);

    // Selecting next selects the newest match (index 0, in active area).
    assert!(term.search_select_next().expect("select newest match"));
    let delta = term.extract_frame_delta().expect("frame delta");
    assert_eq!(delta.search_matches.len(), 1);
    assert!(delta.search_matches[0].is_selected);

    // Selecting next again scrolls up into scrollback to reveal the oldest match (index 1).
    assert!(term.search_select_next().expect("select older match"));
    let state2 = term.search_state().expect("search state after scroll");
    assert_eq!(state2.selected_index, Some(1));
    assert_eq!(term.scrollbar().expect("scrollbar").offset, 0);
    assert!(
        state2
            .viewport_highlights
            .iter()
            .any(|h| h.is_selected && h.row == 0 && h.start_col == 6 && h.end_col == 10),
        "expected scrollback match selected at row 0 cols 6..=10, got {:?}",
        state2.viewport_highlights
    );

    // Selecting prev wraps back to index 0.
    assert!(term.search_select_prev().expect("select newer match"));
    assert_eq!(term.search_state().expect("state").selected_index, Some(0));

    // Clearing the query resets matches and highlights.
    term.search_set_query(None).expect("clear query");
    let cleared = term.search_state().expect("cleared search state");
    assert_eq!(cleared.query, None);
    assert_eq!(cleared.total_matches, 0);
    assert!(cleared.viewport_highlights.is_empty());
}

#[test]
fn searches_alternate_screen_independently_and_restores_primary_results() {
    let mut term = VtTerminal::new(40, 4).expect("terminal creation succeeds");
    term.write(b"primary target one\r\nprimary target two");

    term.search_set_query(Some("target")).expect("set query");
    assert_eq!(
        term.search_run().expect("run search on primary"),
        SearchStatus::Complete
    );
    assert_eq!(
        term.search_state().expect("primary matches").total_matches,
        2
    );

    // Enter alternate screen with only a single match.
    term.write(b"\x1b[?1049h\x1b[2J\x1b[Halt target only");
    assert_eq!(
        term.search_run().expect("run search on alternate"),
        SearchStatus::Complete
    );
    let alt_state = term.search_state().expect("alt screen matches");
    assert_eq!(alt_state.total_matches, 1);
    assert_eq!(alt_state.viewport_highlights.len(), 1);
    assert_eq!(alt_state.viewport_highlights[0].row, 0);
    assert_eq!(alt_state.viewport_highlights[0].start_col, 4);
    assert_eq!(alt_state.viewport_highlights[0].end_col, 9);

    // Leave alternate screen and feed: primary results are preserved.
    term.write(b"\x1b[?1049l");
    term.search_feed().expect("reconcile search on return");
    assert_eq!(
        term.search_state()
            .expect("restored primary matches")
            .total_matches,
        2
    );
}
