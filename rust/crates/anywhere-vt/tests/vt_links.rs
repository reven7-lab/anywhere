use anywhere_vt::{
    FilePathTarget, LinkContext, LinkTarget, TerminalAddressTarget, ViewportPos, VtTerminal,
    detect_clickable_target,
};

#[test]
fn detects_urls_remote_file_paths_with_lines_and_terminal_addresses_in_text() {
    let ctx = LinkContext {
        current_machine: Some("devbox"),
        known_terminals: None,
    };

    // URL with balanced parentheses and trailing period stripped.
    let line = "See (https://en.wikipedia.org/wiki/Rust_(lang)).";
    let at = line.find("wikipedia").unwrap();
    let (range, target) = detect_clickable_target(line, at, &ctx).expect("URL detected");
    assert_eq!(&line[range], "https://en.wikipedia.org/wiki/Rust_(lang)");
    assert_eq!(
        target,
        LinkTarget::Url("https://en.wikipedia.org/wiki/Rust_(lang)".into())
    );

    // Remote file path with :line:column.
    let diag = "error at rust/crates/anywhere-vt/src/lib.rs:42:10: boom";
    let at = diag.find("lib.rs").unwrap();
    let (_, target) = detect_clickable_target(diag, at, &ctx).expect("path:line:col detected");
    assert_eq!(
        target,
        LinkTarget::FilePath(FilePathTarget {
            path: "rust/crates/anywhere-vt/src/lib.rs".into(),
            line: Some(42),
            end_line: None,
            column: Some(10),
        })
    );

    // Remote file path with #Lstart-Lend range.
    let anchor = "open /var/work/app/main.rs#L12-L34, please";
    let at = anchor.find("main.rs").unwrap();
    let (_, target) = detect_clickable_target(anchor, at, &ctx).expect("path#L range detected");
    assert_eq!(
        target,
        LinkTarget::FilePath(FilePathTarget {
            path: "/var/work/app/main.rs".into(),
            line: Some(12),
            end_line: Some(34),
            column: None,
        })
    );

    // Bare terminal address qualifies against current_machine.
    let msg = "Sub-agent finished on t7 (check output).";
    let at = msg.find("t7").unwrap();
    let (_, target) = detect_clickable_target(msg, at, &ctx).expect("bare terminal address");
    assert_eq!(
        target,
        LinkTarget::TerminalAddress(TerminalAddressTarget {
            machine: Some("devbox".into()),
            terminal_id: "t7".into(),
            qualified: "devbox/t7".into(),
        })
    );

    // Machine-qualified terminal address keeps its explicit machine.
    let remote = "Inspect prod-1/t42 now";
    let at = remote.find("t42").unwrap();
    let (_, target) =
        detect_clickable_target(remote, at, &ctx).expect("machine-qualified terminal address");
    assert_eq!(
        target,
        LinkTarget::TerminalAddress(TerminalAddressTarget {
            machine: Some("prod-1".into()),
            terminal_id: "t42".into(),
            qualified: "prod-1/t42".into(),
        })
    );

    // When known_terminals is provided, unknown terminal addresses are ignored.
    let live = ["devbox/t7"];
    let filtered_ctx = LinkContext {
        current_machine: Some("devbox"),
        known_terminals: Some(&live),
    };
    assert!(detect_clickable_target("check t7", 6, &filtered_ctx).is_some());
    assert!(detect_clickable_target("check t99", 6, &filtered_ctx).is_none());

    // Bare filename with line number matches, while IPv4:port does not false-positive as a file.
    let (_, file_target) =
        detect_clickable_target("see Cargo.toml:12", 5, &ctx).expect("bare filename:line");
    assert_eq!(
        file_target,
        LinkTarget::FilePath(FilePathTarget {
            path: "Cargo.toml".into(),
            line: Some(12),
            end_line: None,
            column: None,
        })
    );
    assert!(detect_clickable_target("listening on 127.0.0.1:8080", 16, &ctx).is_none());
}

#[test]
fn hit_tests_osc8_hyperlinks_and_soft_wrapped_urls_on_terminal_viewport() {
    let mut term = VtTerminal::new(24, 6).expect("terminal creation succeeds");
    let ctx = LinkContext {
        current_machine: Some("box"),
        known_terminals: None,
    };

    // Row 0: OSC 8 hyperlink labeled "click".
    term.write(b"go \x1b]8;;https://herdr.dev\x1b\\click\x1b]8;;\x1b\\ now\r\n");
    // Row 1..2: soft-wrapped URL longer than 24 columns.
    term.write(b"https://example.com/very/long/path\r\n");
    // Row 3: file path and terminal address.
    term.write(b"src/a.rs:9 box/t12");

    let osc_hit = term
        .hit_test_link(ViewportPos::new(4, 0), &ctx)
        .expect("hit test OSC 8")
        .expect("OSC 8 hit present");
    assert_eq!(
        osc_hit.target,
        LinkTarget::Osc8Hyperlink("https://herdr.dev".into())
    );
    assert_eq!(osc_hit.raw_text, "click");
    assert_eq!(osc_hit.spans.len(), 1);
    assert_eq!(
        (osc_hit.spans[0].start_col, osc_hit.spans[0].end_col),
        (3, 7)
    );

    // Clicking on the wrapped second row (row 2, col 2) recovers the complete URL across rows 1 and 2.
    let wrapped_hit = term
        .hit_test_link(ViewportPos::new(2, 2), &ctx)
        .expect("hit test wrapped URL")
        .expect("wrapped URL hit present");
    assert_eq!(
        wrapped_hit.target,
        LinkTarget::Url("https://example.com/very/long/path".into())
    );
    assert_eq!(wrapped_hit.spans.len(), 2);
    assert_eq!(wrapped_hit.spans[0].row, 1);
    assert_eq!(wrapped_hit.spans[1].row, 2);

    // Row 3: path:line hit and machine/tN hit.
    let path_hit = term
        .hit_test_link(ViewportPos::new(4, 3), &ctx)
        .expect("hit test path")
        .expect("path hit present");
    assert_eq!(
        path_hit.target,
        LinkTarget::FilePath(FilePathTarget {
            path: "src/a.rs".into(),
            line: Some(9),
            end_line: None,
            column: None,
        })
    );

    let term_hit = term
        .hit_test_link(ViewportPos::new(15, 3), &ctx)
        .expect("hit test terminal address")
        .expect("terminal address hit present");
    assert_eq!(
        term_hit.target,
        LinkTarget::TerminalAddress(TerminalAddressTarget {
            machine: Some("box".into()),
            terminal_id: "t12".into(),
            qualified: "box/t12".into(),
        })
    );
}
