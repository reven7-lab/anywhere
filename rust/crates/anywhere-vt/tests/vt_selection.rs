use anywhere_vt::{SelectionAdjust, ViewportPos, VtTerminal};

#[test]
fn selects_cells_words_lines_and_all_and_extracts_plain_text() {
    let mut term = VtTerminal::new(40, 6).expect("terminal creation succeeds");
    term.write(b"alpha beta_word gamma\r\nsecond line here\r\nthird line");

    assert!(!term.has_selection());
    assert_eq!(term.selected_text().expect("no selection text"), None);

    // Cell range selection: "beta_word" (cols 6..=14 on row 0).
    term.select_cells(ViewportPos::new(6, 0), ViewportPos::new(14, 0), false)
        .expect("cell selection");
    assert!(term.has_selection());
    assert_eq!(
        term.selected_text().expect("selected text").as_deref(),
        Some("beta_word")
    );

    let delta = term.extract_frame_delta().expect("frame delta");
    assert_eq!(delta.selection_ranges.len(), 1);
    assert_eq!(delta.selection_ranges[0].row, 0);
    assert_eq!(delta.selection_ranges[0].start_col, 6);
    assert_eq!(delta.selection_ranges[0].end_col, 14);

    // Word selection under col 9 ("beta_word").
    assert!(
        term.select_word(ViewportPos::new(9, 0))
            .expect("word selection")
    );
    assert_eq!(
        term.selected_text().expect("word text").as_deref(),
        Some("beta_word")
    );

    // Line selection on row 1 ("second line here").
    assert!(
        term.select_line(ViewportPos::new(3, 1))
            .expect("line selection")
    );
    assert_eq!(
        term.selected_text().expect("line text").as_deref(),
        Some("second line here")
    );

    // Select all covers every line.
    assert!(term.select_all().expect("select all"));
    let all = term
        .selected_text()
        .expect("all text")
        .expect("non-empty all text");
    assert!(all.contains("alpha beta_word gamma"));
    assert!(all.contains("second line here"));
    assert!(all.contains("third line"));

    // Clear selection removes active selection and overlay.
    term.clear_selection().expect("clear selection");
    assert!(!term.has_selection());
    assert_eq!(term.selected_text().expect("cleared text"), None);
    let after_clear = term.extract_frame_delta().expect("delta after clear");
    assert!(after_clear.selection_ranges.is_empty());
}

#[test]
fn adjusts_selection_endpoints_for_copy_mode_and_supports_alt_screen() {
    let mut term = VtTerminal::new(30, 5).expect("terminal creation succeeds");
    term.write(b"\x1b[?1049h\x1b[Hhello world\r\nnext row");

    // Start at single cell 'h' (col 0, row 0) and extend right by 4 cells -> "hello".
    term.select_cells(ViewportPos::new(0, 0), ViewportPos::new(0, 0), false)
        .expect("initial single-cell selection");
    for _ in 0..4 {
        assert!(
            term.adjust_selection(SelectionAdjust::Right)
                .expect("adjust right")
        );
    }
    assert_eq!(
        term.selected_text().expect("adjusted right").as_deref(),
        Some("hello")
    );

    // Extend to end of line -> "hello world".
    assert!(
        term.adjust_selection(SelectionAdjust::EndOfLine)
            .expect("adjust end of line")
    );
    assert_eq!(
        term.selected_text().expect("adjusted eol").as_deref(),
        Some("hello world")
    );

    // Extend down one row -> includes "next row".
    assert!(
        term.adjust_selection(SelectionAdjust::Down)
            .expect("adjust down")
    );
    let multi = term
        .selected_text()
        .expect("multi-row selection")
        .expect("selection text");
    assert!(multi.starts_with("hello world\n"));
    assert!(multi.contains("next row"));
}
