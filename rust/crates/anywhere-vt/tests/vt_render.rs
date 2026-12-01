use anywhere_vt::{CursorStyle, DirtyKind, Rgb, UnderlineStyle, VtTerminal};

#[test]
fn emits_full_then_clean_then_partial_dirty_rows() {
    let mut term = VtTerminal::new(40, 6).expect("terminal creation succeeds");
    term.write(b"row0\r\nrow1\r\nrow2");

    let first = term.extract_frame_delta().expect("initial frame delta");
    assert_eq!(first.dirty, DirtyKind::Full);
    assert_eq!(first.cols, 40);
    assert_eq!(first.rows, 6);
    assert_eq!(first.dirty_rows.len(), 6);
    assert_eq!(first.dirty_rows[0].runs[0].text, "row0");
    assert_eq!(first.dirty_rows[1].runs[0].text, "row1");
    assert_eq!(first.dirty_rows[2].runs[0].text, "row2");

    // Second extract without new writes must be Clean with zero dirty rows.
    let clean = term.extract_frame_delta().expect("clean frame delta");
    assert_eq!(clean.dirty, DirtyKind::Clean);
    assert!(clean.dirty_rows.is_empty());

    // Mutate row 1 while moving cursor from row 2 -> row 1: both row 1 and vacated cursor row 2 are dirty.
    term.write(b"\x1b[2;1Hupdated");
    let partial = term.extract_frame_delta().expect("partial frame delta");
    assert_eq!(partial.dirty, DirtyKind::Partial);
    let dirty_ys: Vec<u16> = partial.dirty_rows.iter().map(|r| r.y).collect();
    assert_eq!(dirty_ys, vec![1, 2]);
    assert_eq!(partial.dirty_rows[0].runs[0].text, "updated");

    // In-place edit on the cursor's current row marks only that single row dirty.
    term.write(b"\x1b[2;1Hsingle ");
    let single = term
        .extract_frame_delta()
        .expect("single row partial delta");
    assert_eq!(single.dirty, DirtyKind::Partial);
    assert_eq!(single.dirty_rows.len(), 1);
    assert_eq!(single.dirty_rows[0].y, 1);
    assert_eq!(single.dirty_rows[0].runs[0].text, "single ");
}

#[test]
fn extracts_truecolor_styles_underlines_and_osc8_hyperlinks() {
    let mut term = VtTerminal::new(80, 6).expect("terminal creation succeeds");

    // Truecolor fg/bg/underline + bold + italic + curly underline.
    term.write(b"\x1b[1;3;4:3;38;2;255;128;64;48;2;10;20;30;58;2;200;50;100mErr\x1b[0m ");
    // Double underline and dashed underline.
    term.write(b"\x1b[4:2mdbl\x1b[0m \x1b[4:5mdsh\x1b[0m ");
    // OSC 8 hyperlink.
    term.write(b"\x1b]8;;https://example.com/docs\x1b\\docs\x1b]8;;\x1b\\");

    let delta = term.extract_frame_delta().expect("frame delta");
    let runs = &delta.dirty_rows[0].runs;

    let err_run = runs
        .iter()
        .find(|r| r.text == "Err")
        .expect("Err run present");
    assert_eq!(err_run.start_col, 0);
    assert_eq!(err_run.col_width, 3);
    assert!(err_run.style.bold);
    assert!(err_run.style.italic);
    assert_eq!(err_run.style.underline, UnderlineStyle::Curly);
    assert_eq!(err_run.style.fg, Some(Rgb::new(255, 128, 64)));
    assert_eq!(err_run.style.bg, Some(Rgb::new(10, 20, 30)));
    assert_eq!(err_run.style.underline_color, Some(Rgb::new(200, 50, 100)));

    let dbl_run = runs
        .iter()
        .find(|r| r.text == "dbl")
        .expect("dbl run present");
    assert_eq!(dbl_run.style.underline, UnderlineStyle::Double);

    let dsh_run = runs
        .iter()
        .find(|r| r.text == "dsh")
        .expect("dsh run present");
    assert_eq!(dsh_run.style.underline, UnderlineStyle::Dashed);

    let link_run = runs
        .iter()
        .find(|r| r.text == "docs")
        .expect("docs hyperlink run present");
    let link_id = link_run.hyperlink_id.expect("hyperlink_id set on docs run");
    assert_eq!(
        delta.hyperlinks.get(link_id as usize).map(String::as_str),
        Some("https://example.com/docs")
    );
}

#[test]
fn preserves_wide_cjk_emoji_and_dec_2027_grapheme_clusters() {
    let mut term = VtTerminal::new(40, 4).expect("terminal creation succeeds");

    // Enable DEC mode 2027 grapheme clustering.
    term.write(b"\x1b[?2027h");
    assert!(term.mode(2027, false).expect("mode 2027 query"));

    // ASCII + 2 CJK wide chars + ZWJ family emoji + combining acute e + ASCII tail.
    term.write("A中文👨‍👩‍👧‍👦e\u{0301}Z".as_bytes());

    let delta = term.extract_frame_delta().expect("frame delta");
    let runs = &delta.dirty_rows[0].runs;

    let joined: String = runs.iter().map(|r| r.text.as_str()).collect();
    assert_eq!(joined, "A中文👨‍👩‍👧‍👦e\u{0301}Z");

    // Verify exact column alignment:
    // col 0: 'A' (1)
    // col 1..5: '中文' (4)
    // col 5..7: family ZWJ emoji (2)
    // col 7..8: 'e\u{0301}' (1)
    // col 8..9: 'Z' (1)
    let cjk = runs.iter().find(|r| r.text == "中文").expect("CJK run");
    assert_eq!(cjk.start_col, 1);
    assert_eq!(cjk.col_width, 4);
    assert!(cjk.wide);

    let family = runs
        .iter()
        .find(|r| r.text == "👨‍👩‍👧‍👦")
        .expect("ZWJ emoji grapheme cluster run");
    assert_eq!(family.start_col, 5);
    assert_eq!(family.col_width, 2);
    assert!(family.wide);
    assert!(family.grapheme);

    let combining = runs
        .iter()
        .find(|r| r.text == "e\u{0301}")
        .expect("combining grapheme cluster run");
    assert_eq!(combining.start_col, 7);
    assert_eq!(combining.col_width, 1);
    assert!(!combining.wide);
    assert!(combining.grapheme);

    let tail = runs.iter().find(|r| r.text == "Z").expect("tail Z run");
    assert_eq!(tail.start_col, 8);
    assert_eq!(tail.col_width, 1);
}

#[test]
fn reports_cursor_style_visibility_and_position() {
    let mut term = VtTerminal::new(40, 10).expect("terminal creation succeeds");
    // Move to row 3, col 5 (1-based -> 0-based y=2, x=4) and set blinking bar cursor (DECSCUSR 5).
    term.write(b"\x1b[3;5H\x1b[5 q");

    let delta = term.extract_frame_delta().expect("frame delta");
    assert!(delta.cursor.visible);
    assert!(delta.cursor.blinking);
    assert_eq!(delta.cursor.style, CursorStyle::Bar);
    assert_eq!(delta.cursor.viewport_pos, Some((4, 2)));

    // Hide cursor (DECTCEM reset) and switch to steady underline (DECSCUSR 4).
    term.write(b"\x1b[?25l\x1b[4 q");
    let delta2 = term.extract_frame_delta().expect("second frame delta");
    assert!(!delta2.cursor.visible);
    assert!(!delta2.cursor.blinking);
    assert_eq!(delta2.cursor.style, CursorStyle::Underline);
}
