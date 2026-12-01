use anywhere_vt::{
    ClipboardLocation, ColorScheme, ProgramStatusKind, ProgramStatusState, Rgb, ScrollViewport,
    TerminalScreen, TerminalTheme, VtTerminal,
};

#[test]
fn captures_emulator_replies_for_queries() {
    let mut term = VtTerminal::new(80, 24).expect("terminal creation succeeds");
    term.resize(80, 24, 9, 18).expect("resize succeeds");
    term.set_color_scheme(ColorScheme::Dark);

    // Cursor position report, DA1, XTWINOPS text size, and color scheme query.
    term.write(b"abc\x1b[6n\x1b[c\x1b[18t\x1b[?996n");

    let replies = String::from_utf8(term.drain_replies()).expect("replies are valid UTF-8");
    assert!(
        replies.contains("\x1b[1;4R"),
        "expected CPR at row 1 col 4, got {replies:?}"
    );
    assert!(
        replies.contains("\x1b[?62;"),
        "expected DA1 response, got {replies:?}"
    );
    assert!(
        replies.contains("\x1b[8;24;80t"),
        "expected XTWINOPS size response, got {replies:?}"
    );
    assert!(
        replies.contains("\x1b[?997;1n"),
        "expected dark color scheme response, got {replies:?}"
    );
    assert!(
        term.drain_replies().is_empty(),
        "draining replies clears pending buffer"
    );
}

#[test]
fn handles_osc_7501_program_status_reports_and_support_query() {
    let mut term = VtTerminal::new(80, 24).expect("terminal creation succeeds");

    // Support query triggers automatic OSC 7501 capability reply.
    term.write(b"\x1b]7501;?\x1b\\");
    let reply = String::from_utf8(term.drain_replies()).expect("valid UTF-8 reply");
    assert!(
        reply.contains("7501;?:states="),
        "expected OSC 7501 capability reply, got {reply:?}"
    );

    // Blocked report with permission kind and base64 message ("Apply?").
    term.write(b"\x1b]7501;state=blocked:kind=permission:app=codex:id=sub/1:msg=QXBwbHk/\x07");
    // Clear report.
    term.write(b"\x1b]7501;state=clear:id=sub\x1b\\");

    let events = term.drain_program_status();
    assert_eq!(events.len(), 2);

    assert_eq!(events[0].state, ProgramStatusState::Blocked);
    assert_eq!(events[0].kind, ProgramStatusKind::Permission);
    assert_eq!(events[0].progress, None);
    assert_eq!(events[0].id, "sub/1");
    assert_eq!(events[0].app, "codex");
    assert_eq!(events[0].message, "Apply?");

    assert_eq!(events[1].state, ProgramStatusState::Clear);
    assert_eq!(events[1].id, "sub");
    assert!(term.drain_program_status().is_empty());
}

#[test]
fn handles_osc_52_clipboard_writes_and_clear() {
    let mut term = VtTerminal::new(80, 24).expect("terminal creation succeeds");

    // "hello world" in base64 = aGVsbG8gd29ybGQ=
    term.write(b"\x1b]52;c;aGVsbG8gd29ybGQ=\x07");
    // Empty payload clears the clipboard.
    term.write(b"\x1b]52;c;\x1b\\");

    let writes = term.drain_clipboard_writes();
    assert_eq!(writes.len(), 2);
    assert_eq!(writes[0].location, ClipboardLocation::Standard);
    assert_eq!(writes[0].text(), Some("hello world"));
    assert!(!writes[0].clear);

    assert_eq!(writes[1].location, ClipboardLocation::Standard);
    assert!(writes[1].clear);
}

#[test]
fn tracks_title_pwd_bell_render_hold_screen_and_scrollback() {
    let mut term = VtTerminal::new(40, 4).expect("terminal creation succeeds");

    term.write(b"\x1b]2;Agent Session\x07\x1b]7;file://devbox/repo\x1b\\\x07");
    assert_eq!(term.title(), "Agent Session");
    assert_eq!(term.pwd(), "file://devbox/repo");
    assert_eq!(term.take_bell_count(), 1);
    assert_eq!(term.take_bell_count(), 0);

    // Synchronized output hold (DEC mode 2026).
    term.write(b"\x1b[?2026h");
    assert!(term.render_held());
    term.write(b"\x1b[?2026l");
    assert!(!term.render_held());

    // Scrollback generation and viewport scrolling.
    for i in 0..10 {
        term.write(format!("line {i}\r\n").as_bytes());
    }
    let bar = term.scrollbar().expect("scrollbar state");
    assert!(bar.total > bar.len, "scrollback should accumulate rows");
    assert_eq!(bar.len, 4);
    assert_eq!(term.active_screen(), TerminalScreen::Primary);

    term.scroll_viewport(ScrollViewport::Top)
        .expect("scroll to top");
    assert_eq!(term.scrollbar().expect("scrollbar").offset, 0);

    term.scroll_viewport(ScrollViewport::Bottom)
        .expect("scroll to bottom");
    let at_bottom = term.scrollbar().expect("scrollbar");
    assert_eq!(at_bottom.offset + at_bottom.len, at_bottom.total);

    // Alternate screen switch.
    term.write(b"\x1b[?1049h");
    assert_eq!(term.active_screen(), TerminalScreen::Alternate);
    term.write(b"\x1b[?1049l");
    assert_eq!(term.active_screen(), TerminalScreen::Primary);

    // Theme application succeeds.
    term.set_theme(&TerminalTheme {
        foreground: Rgb::new(0xE6, 0xE8, 0xEB),
        background: Rgb::new(0x11, 0x13, 0x17),
        cursor: Some(Rgb::new(0x3B, 0x82, 0xF6)),
        palette: None,
    })
    .expect("theme update succeeds");

    // Full reset clears title and screen.
    term.reset();
    assert_eq!(term.title(), "");
}
