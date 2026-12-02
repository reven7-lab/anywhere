use anywhere_vt::{
    FocusEvent, KeyCode, KeyInput, Modifiers, OscCommand, OscParser, OscTerminator, PasteSource,
    VtTerminal, encode_focus, encode_paste_bytes, paste_is_safe,
};

#[test]
fn encodes_keys_according_to_legacy_cursor_and_kitty_keyboard_modes() {
    let mut term = VtTerminal::new(80, 24).expect("terminal creation succeeds");

    // Normal mode ArrowUp -> CSI A.
    let up = term
        .encode_key(&KeyInput::press(KeyCode::ArrowUp))
        .expect("encode ArrowUp");
    assert_eq!(up, b"\x1b[A");

    // Ctrl+C in legacy mode -> ETX (0x03).
    let ctrl_c = term
        .encode_key(
            &KeyInput::press(KeyCode::C)
                .with_mods(Modifiers::CTRL)
                .with_unshifted('c'),
        )
        .expect("encode Ctrl+C");
    assert_eq!(ctrl_c, b"\x03");

    // Enable DECCKM application cursor keys (?1h) -> SS3 A.
    term.write(b"\x1b[?1h");
    let app_up = term
        .encode_key(&KeyInput::press(KeyCode::ArrowUp))
        .expect("encode app ArrowUp");
    assert_eq!(app_up, b"\x1bOA");

    // Enable Kitty keyboard protocol disambiguate flag (CSI > 1 u) -> CSI 99 ; 5 u for Ctrl+C.
    term.write(b"\x1b[>1u");
    let kitty_ctrl_c = term
        .encode_key(
            &KeyInput::press(KeyCode::C)
                .with_mods(Modifiers::CTRL)
                .with_unshifted('c'),
        )
        .expect("encode Kitty Ctrl+C");
    assert_eq!(kitty_ctrl_c, b"\x1b[99;5u");
}

#[test]
fn validates_and_encodes_plain_and_bracketed_pastes_and_focus_events() {
    assert!(paste_is_safe("echo hello"));
    assert!(!paste_is_safe("rm -rf /\n"));
    assert!(!paste_is_safe("safe\x1b[201~evil"));

    let plain = encode_paste_bytes("line1\nline2", false).expect("encode plain paste");
    assert_eq!(plain, b"line1\rline2");

    let bracketed = encode_paste_bytes("line1\nline2", true).expect("encode bracketed paste");
    assert_eq!(bracketed, b"\x1b[200~line1\nline2\x1b[201~");

    // Terminal-aware paste checks mode 2004 and unsafe confirmation.
    let mut term = VtTerminal::new(80, 24).expect("terminal creation succeeds");
    assert_eq!(
        term.encode_paste("a\nb")
            .expect("unbracketed terminal paste"),
        b"a\rb"
    );

    // Unsafe newline paste without bracketed paste is rejected until allow_unsafe=true.
    let rejected = term.paste_text("ls\n", PasteSource::Clipboard, false);
    assert!(rejected.expect_err("unsafe paste rejected").is_rejected());
    assert!(term.drain_replies().is_empty());

    assert!(
        term.paste_text("ls\n", PasteSource::Clipboard, true)
            .expect("confirmed unsafe paste succeeds")
    );
    assert_eq!(term.drain_replies(), b"ls\r");

    // Enable bracketed paste mode (?2004h) -> multiline paste is safe and bracketed.
    term.write(b"\x1b[?2004h");
    assert_eq!(
        term.encode_paste("a\nb").expect("bracketed terminal paste"),
        b"\x1b[200~a\nb\x1b[201~"
    );
    assert!(
        term.paste_text("a\nb", PasteSource::Clipboard, false)
            .expect("bracketed multiline paste allowed")
    );
    assert_eq!(term.drain_replies(), b"\x1b[200~a\nb\x1b[201~");

    // Focus reporting encoding.
    assert_eq!(
        encode_focus(FocusEvent::Gained).expect("focus gained"),
        b"\x1b[I"
    );
    assert_eq!(
        encode_focus(FocusEvent::Lost).expect("focus lost"),
        b"\x1b[O"
    );
}

#[test]
fn parses_standard_program_status_and_unknown_osc_sequences() {
    let mut parser = OscParser::new().expect("create OSC parser");
    parser
        .set_unknown_max_bytes(256)
        .expect("configure unknown max bytes");

    let title = parser
        .parse(b"2;Build Runner", OscTerminator::Bel)
        .expect("parse title OSC");
    assert_eq!(title, OscCommand::ChangeWindowTitle("Build Runner".into()));

    let status = parser
        .parse(b"7501;state=working:app=pi", OscTerminator::St)
        .expect("parse OSC 7501");
    assert_eq!(status, OscCommand::ProgramStatus);

    let unknown = parser
        .parse(b"9999;custom=payload", OscTerminator::Bel)
        .expect("parse unknown OSC");
    assert_eq!(
        unknown,
        OscCommand::Unknown {
            content: b"9999;custom=payload".to_vec(),
            truncated: false,
            terminator: OscTerminator::Bel,
        }
    );
}
