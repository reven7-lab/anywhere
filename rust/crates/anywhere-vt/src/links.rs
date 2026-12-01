//! Clickable target detection for OSC 8 hyperlinks, URLs, remote file paths, and terminal addresses.

use std::ffi::c_int;
use std::num::NonZeroU32;
use std::ops::Range;

use crate::ffi;
use crate::render::read_viewport_hyperlink_uri;
use crate::types::{
    FilePathTarget, LinkContext, LinkHit, LinkTarget, SelectionRange, TerminalAddressTarget,
    ViewportPos, VtError,
};
use crate::{VtTerminal, check};

const URL_SCHEMES: &[&str] = &[
    "https://",
    "http://",
    "mailto:",
    "ftp://",
    "file://",
    "ssh://",
    "git://",
    "vscode://",
    "cursor://",
    "tel:",
    "magnet:",
    "ipfs://",
    "ipns://",
    "gemini://",
    "gopher://",
    "news:",
];

/// Detects a clickable URL, terminal address, or file path covering `byte_offset` in `line`.
pub fn detect_clickable_target(
    line: &str,
    byte_offset: usize,
    ctx: &LinkContext<'_>,
) -> Option<(Range<usize>, LinkTarget)> {
    if byte_offset >= line.len() || !line.is_char_boundary(byte_offset) {
        return None;
    }

    if let Some((range, url)) = find_url_at(line, byte_offset) {
        return Some((range, LinkTarget::Url(url)));
    }

    if let Some((range, addr)) = find_terminal_address_at(line, byte_offset, ctx) {
        return Some((range, LinkTarget::TerminalAddress(addr)));
    }

    if let Some((range, path)) = find_file_path_at(line, byte_offset) {
        return Some((range, LinkTarget::FilePath(path)));
    }

    None
}

fn find_url_at(line: &str, at: usize) -> Option<(Range<usize>, String)> {
    let mut scan = 0usize;
    while scan < line.len() {
        let slice = &line[scan..];
        let mut best: Option<(usize, &str)> = None;
        for &scheme in URL_SCHEMES {
            if let Some(pos) = slice.find(scheme) {
                let abs = scan + pos;
                if abs > at {
                    continue;
                }
                // Ensure the scheme is not glued to an identifier character right before it.
                if abs > 0 {
                    let prev = line[..abs].chars().next_back().unwrap_or(' ');
                    if prev.is_ascii_alphanumeric() || prev == '_' {
                        continue;
                    }
                }
                if best.is_none_or(|(best_pos, _)| abs < best_pos) {
                    best = Some((abs, scheme));
                }
            }
        }
        let Some((start, scheme)) = best else {
            break;
        };

        let mut end = start + scheme.len();
        for (rel, ch) in line[end..].char_indices() {
            if !is_url_char(ch) {
                break;
            }
            end = start + scheme.len() + rel + ch.len_utf8();
        }

        let trimmed_end = trim_url_end(line, start, end);
        if trimmed_end > start + scheme.len() && at >= start && at < trimmed_end {
            return Some((start..trimmed_end, line[start..trimmed_end].to_owned()));
        }
        scan = end.max(start + 1);
    }
    None
}

fn is_url_char(ch: char) -> bool {
    ch.is_ascii_graphic() && !matches!(ch, '<' | '>' | '"' | '`' | '{' | '}' | '|' | '^')
}

fn trim_url_end(line: &str, start: usize, mut end: usize) -> usize {
    loop {
        let s = &line[start..end];
        let Some(last) = s.chars().next_back() else {
            break;
        };
        let strip = match last {
            '.' | ',' | ';' | ':' | '!' | '?' | '\'' => true,
            ')' => count_char(s, ')') > count_char(s, '('),
            ']' => count_char(s, ']') > count_char(s, '['),
            _ => false,
        };
        if strip {
            end -= last.len_utf8();
        } else {
            break;
        }
    }
    end
}

fn count_char(s: &str, target: char) -> usize {
    s.chars().filter(|&c| c == target).count()
}

fn find_terminal_address_at(
    line: &str,
    at: usize,
    ctx: &LinkContext<'_>,
) -> Option<(Range<usize>, TerminalAddressTarget)> {
    let allowed = |c: char| c.is_ascii_alphanumeric() || matches!(c, '-' | '_' | '/' | '.');
    if !line[at..].chars().next().is_some_and(allowed) {
        return None;
    }

    let mut start = line[..at]
        .char_indices()
        .rev()
        .find(|(_, c)| !allowed(*c))
        .map_or(0, |(i, c)| i + c.len_utf8());
    let mut end = line[at..]
        .char_indices()
        .find(|(_, c)| !allowed(*c))
        .map_or(line.len(), |(i, _)| at + i);

    while start < end && line.as_bytes()[start] == b'.' {
        start += 1;
    }
    while end > start && line.as_bytes()[end - 1] == b'.' {
        end -= 1;
    }
    if !(start <= at && at < end) {
        return None;
    }

    // Do not hijack a file path with an explicit :line or #L suffix (e.g. `box/t7:12`).
    if let Some(after) = line.get(end..)
        && (after.starts_with("#L")
            || (after.starts_with(':')
                && after[1..]
                    .bytes()
                    .next()
                    .is_some_and(|b| b.is_ascii_digit())))
    {
        return None;
    }

    let token = &line[start..end];
    let (machine, terminal_id) = if let Some((m, id)) = token.split_once('/') {
        if id.contains('/') || !is_machine_name(m) || !is_terminal_id(id) {
            return None;
        }
        (Some(m.to_owned()), id.to_owned())
    } else if is_terminal_id(token) {
        (ctx.current_machine.map(str::to_owned), token.to_owned())
    } else {
        return None;
    };

    let qualified = match &machine {
        Some(m) => format!("{m}/{terminal_id}"),
        None => terminal_id.clone(),
    };

    if let Some(live) = ctx.known_terminals
        && !live.iter().any(|&known| known == qualified)
    {
        return None;
    }

    Some((
        start..end,
        TerminalAddressTarget {
            machine,
            terminal_id,
            qualified,
        },
    ))
}

fn is_terminal_id(s: &str) -> bool {
    let Some(digits) = s.strip_prefix('t') else {
        return false;
    };
    !digits.is_empty() && digits.bytes().all(|b| b.is_ascii_digit())
}

fn is_machine_name(s: &str) -> bool {
    !s.is_empty()
        && s != "."
        && s != ".."
        && s.bytes().next().is_some_and(|b| b.is_ascii_alphanumeric())
        && s.bytes()
            .all(|b| b.is_ascii_alphanumeric() || matches!(b, b'-' | b'_' | b'.'))
}

fn find_file_path_at(line: &str, at: usize) -> Option<(Range<usize>, FilePathTarget)> {
    let is_token_char = |c: char| !c.is_whitespace() && !matches!(c, '<' | '>' | '"' | '\'' | '`');
    if !line[at..].chars().next().is_some_and(is_token_char) {
        return None;
    }

    let mut start = line[..at]
        .char_indices()
        .rev()
        .find(|(_, c)| !is_token_char(*c))
        .map_or(0, |(i, c)| i + c.len_utf8());
    let mut end = line[at..]
        .char_indices()
        .find(|(_, c)| !is_token_char(*c))
        .map_or(line.len(), |(i, _)| at + i);

    // Strip surrounding enclosure punctuation such as `(path:12)` or `[path]`.
    while start < end {
        let first = line[start..end].chars().next()?;
        if matches!(first, '(' | '[' | '{') {
            start += first.len_utf8();
        } else {
            break;
        }
    }
    while end > start {
        let last = line[start..end].chars().next_back()?;
        if matches!(last, ',' | ';' | ')' | ']' | '}' | ':' | '.') {
            end -= last.len_utf8();
        } else {
            break;
        }
    }

    if !(start <= at && at < end) {
        return None;
    }

    let raw = &line[start..end];
    let (bare, line_num, end_line, column) = split_path_location(raw);
    if !looks_like_file_path(bare, line_num.is_some()) {
        return None;
    }

    Some((
        start..end,
        FilePathTarget {
            path: bare.to_owned(),
            line: line_num,
            end_line,
            column,
        },
    ))
}

fn split_path_location(raw: &str) -> (&str, Option<u32>, Option<u32>, Option<u32>) {
    // Handle `path#L12` or `path#L12-L34` or `path#L12-34`.
    if let Some((head, suffix)) = raw.rsplit_once("#L")
        && let Some((start_line, end_line)) = parse_line_range(suffix)
    {
        return (head, Some(start_line), end_line, None);
    }

    // Handle `path:12-34`.
    if let Some((head, suffix)) = raw.rsplit_once(':')
        && suffix.contains('-')
        && let Some((start_line, end_line)) = parse_line_range(suffix)
    {
        return (head, Some(start_line), end_line, None);
    }

    // Handle `path:line:col` or `path:line`.
    if let Some((head1, tail1)) = raw.rsplit_once(':')
        && let Some(n1) = parse_positive_u32(tail1)
    {
        if let Some((head2, tail2)) = head1.rsplit_once(':')
            && let Some(n2) = parse_positive_u32(tail2)
        {
            return (head2, Some(n2), None, Some(n1));
        }
        return (head1, Some(n1), None, None);
    }

    (raw, None, None, None)
}

fn parse_line_range(text: &str) -> Option<(u32, Option<u32>)> {
    if let Some((a, b)) = text.split_once('-') {
        let b = b.strip_prefix('L').unwrap_or(b);
        let start = parse_positive_u32(a)?;
        let end = parse_positive_u32(b)?;
        Some((start, Some(end)))
    } else {
        Some((parse_positive_u32(text)?, None))
    }
}

fn parse_positive_u32(s: &str) -> Option<u32> {
    if s.is_empty() || !s.bytes().all(|b| b.is_ascii_digit()) {
        return None;
    }
    s.parse::<NonZeroU32>().ok().map(NonZeroU32::get)
}

fn looks_like_file_path(path: &str, has_line: bool) -> bool {
    if path.is_empty() || path.contains("://") || path == "/" || path == "//" {
        return false;
    }
    if path.starts_with('/')
        || path.starts_with("./")
        || path.starts_with("../")
        || path.starts_with("~/")
    {
        return path.len() > 2 || (path.starts_with('/') && path.len() > 1);
    }
    if let Some(var) = path.strip_prefix('$')
        && let Some((name, rest)) = var.split_once('/')
        && !name.is_empty()
        && !rest.is_empty()
        && name.bytes().all(|b| b.is_ascii_alphanumeric() || b == b'_')
    {
        return true;
    }
    if let Some((_, file_part)) = path.rsplit_once('/') {
        if file_part.is_empty() {
            return false;
        }
        // Require either a file extension, an explicit line reference, or nested directories.
        return has_line || file_part.contains('.') || path.matches('/').count() >= 2;
    }
    // Bare filename such as `lib.rs:42` or `Cargo.toml#L5` (avoid matching IPv4:port like `127.0.0.1:8080`).
    if has_line
        && let Some((stem, ext)) = path.rsplit_once('.')
        && !stem.is_empty()
        && !ext.is_empty()
        && ext.bytes().any(|b| b.is_ascii_alphabetic())
    {
        return true;
    }
    false
}

#[derive(Clone, Copy)]
struct CellSpot {
    row: u16,
    col: u16,
    width: u16,
    byte_start: usize,
    byte_end: usize,
}

/// Performs viewport link hit-testing on a live terminal (OSC 8 hyperlinks + logical wrapped lines).
pub(crate) fn hit_test_viewport(
    term: &VtTerminal,
    pos: ViewportPos,
    ctx: &LinkContext<'_>,
) -> Result<Option<LinkHit>, VtError> {
    let cols = term.cols();
    let rows = term.rows();
    if pos.col >= cols || pos.row >= rows || cols == 0 || rows == 0 {
        return Ok(None);
    }

    let (start_row, end_row) = logical_line_viewport_bounds(term.raw_handle(), pos.row, rows)?;
    let (logical_text, spots) = read_logical_line(term.raw_handle(), start_row, end_row, cols)?;

    let target_idx = spots
        .iter()
        .position(|s| s.row == pos.row && pos.col >= s.col && pos.col < s.col + s.width);
    let Some(idx) = target_idx else {
        return Ok(None);
    };

    // OSC 8 hyperlink takes precedence over heuristic text detection.
    if let Some(uri) =
        read_viewport_hyperlink_uri(term.raw_handle(), spots[idx].col, spots[idx].row)?
    {
        let mut left = idx;
        while left > 0 {
            let prev = spots[left - 1];
            if read_viewport_hyperlink_uri(term.raw_handle(), prev.col, prev.row)?.as_deref()
                == Some(uri.as_str())
            {
                left -= 1;
            } else {
                break;
            }
        }
        let mut right = idx;
        while right + 1 < spots.len() {
            let next = spots[right + 1];
            if read_viewport_hyperlink_uri(term.raw_handle(), next.col, next.row)?.as_deref()
                == Some(uri.as_str())
            {
                right += 1;
            } else {
                break;
            }
        }
        let byte_start = spots[left].byte_start;
        let byte_end = spots[right].byte_end;
        let spans = spots_to_spans(&spots[left..=right]);
        return Ok(Some(LinkHit {
            target: LinkTarget::Osc8Hyperlink(uri),
            raw_text: logical_text[byte_start..byte_end].to_owned(),
            spans,
        }));
    }

    let byte_offset = spots[idx].byte_start;
    let Some((range, target)) = detect_clickable_target(&logical_text, byte_offset, ctx) else {
        return Ok(None);
    };
    let matching_spots: Vec<CellSpot> = spots
        .iter()
        .copied()
        .filter(|s| s.byte_end > range.start && s.byte_start < range.end)
        .collect();
    let spans = spots_to_spans(&matching_spots);

    Ok(Some(LinkHit {
        target,
        raw_text: logical_text[range].to_owned(),
        spans,
    }))
}

fn row_wrap_flags(term: ffi::GhosttyTerminal, row: u16) -> Result<(bool, bool), VtError> {
    let point = ffi::GhosttyPoint {
        tag: ffi::GHOSTTY_POINT_TAG_VIEWPORT,
        value: ffi::GhosttyPointValue {
            coordinate: ffi::GhosttyPointCoordinate {
                x: 0,
                y: u32::from(row),
            },
        },
    };
    let mut grid_ref = ffi::GhosttyGridRef::default();
    check(unsafe { ffi::ghostty_terminal_grid_ref(term, point, &raw mut grid_ref) })?;
    let mut raw_row: ffi::GhosttyRow = 0;
    check(unsafe { ffi::ghostty_grid_ref_row(&raw const grid_ref, &raw mut raw_row) })?;

    let mut wrap = false;
    let mut wrap_cont = false;
    unsafe {
        check(ffi::ghostty_row_get(
            raw_row,
            ffi::GHOSTTY_ROW_DATA_WRAP,
            (&raw mut wrap).cast(),
        ))?;
        check(ffi::ghostty_row_get(
            raw_row,
            ffi::GHOSTTY_ROW_DATA_WRAP_CONTINUATION,
            (&raw mut wrap_cont).cast(),
        ))?;
    }
    Ok((wrap, wrap_cont))
}

fn logical_line_viewport_bounds(
    term: ffi::GhosttyTerminal,
    row: u16,
    total_rows: u16,
) -> Result<(u16, u16), VtError> {
    let mut start = row;
    while start > 0 {
        let (_, wrap_cont) = row_wrap_flags(term, start)?;
        if !wrap_cont {
            break;
        }
        start -= 1;
    }

    let mut end = row;
    while end + 1 < total_rows {
        let (wrap, _) = row_wrap_flags(term, end)?;
        if !wrap {
            break;
        }
        end += 1;
    }
    Ok((start, end))
}

fn read_logical_line(
    term: ffi::GhosttyTerminal,
    start_row: u16,
    end_row: u16,
    cols: u16,
) -> Result<(String, Vec<CellSpot>), VtError> {
    let mut text = String::new();
    let mut spots = Vec::new();

    for row in start_row..=end_row {
        for col in 0..cols {
            let point = ffi::GhosttyPoint {
                tag: ffi::GHOSTTY_POINT_TAG_VIEWPORT,
                value: ffi::GhosttyPointValue {
                    coordinate: ffi::GhosttyPointCoordinate {
                        x: col,
                        y: u32::from(row),
                    },
                },
            };
            let mut grid_ref = ffi::GhosttyGridRef::default();
            if unsafe { ffi::ghostty_terminal_grid_ref(term, point, &raw mut grid_ref) }
                != ffi::GHOSTTY_SUCCESS
            {
                continue;
            }

            let mut raw_cell: ffi::GhosttyCell = 0;
            check(unsafe { ffi::ghostty_grid_ref_cell(&raw const grid_ref, &raw mut raw_cell) })?;

            let mut wide: c_int = ffi::GHOSTTY_CELL_WIDE_NARROW;
            let mut has_text = false;
            unsafe {
                check(ffi::ghostty_cell_get(
                    raw_cell,
                    ffi::GHOSTTY_CELL_DATA_WIDE,
                    (&raw mut wide).cast(),
                ))?;
                if wide == ffi::GHOSTTY_CELL_WIDE_SPACER_TAIL {
                    continue;
                }
                check(ffi::ghostty_cell_get(
                    raw_cell,
                    ffi::GHOSTTY_CELL_DATA_HAS_TEXT,
                    (&raw mut has_text).cast(),
                ))?;
            }

            let width = if wide == ffi::GHOSTTY_CELL_WIDE_WIDE {
                2
            } else {
                1
            };
            let byte_start = text.len();
            if wide == ffi::GHOSTTY_CELL_WIDE_SPACER_HEAD {
                continue;
            } else if !has_text {
                text.push(' ');
            } else {
                append_grid_ref_graphemes(&grid_ref, &mut text)?;
            }
            let byte_end = text.len();
            spots.push(CellSpot {
                row,
                col,
                width,
                byte_start,
                byte_end,
            });
        }
    }

    Ok((text, spots))
}

fn append_grid_ref_graphemes(
    grid_ref: &ffi::GhosttyGridRef,
    out: &mut String,
) -> Result<(), VtError> {
    let mut stack = [0u32; 16];
    let mut count: usize = 0;
    let res = unsafe {
        ffi::ghostty_grid_ref_graphemes(grid_ref, stack.as_mut_ptr(), stack.len(), &raw mut count)
    };
    if res == ffi::GHOSTTY_SUCCESS {
        for &cp in &stack[..count] {
            if let Some(ch) = char::from_u32(cp) {
                out.push(ch);
            }
        }
        return Ok(());
    }
    if res != ffi::GHOSTTY_OUT_OF_SPACE {
        check(res)?;
    }

    let mut heap = vec![0u32; count];
    let mut written: usize = 0;
    check(unsafe {
        ffi::ghostty_grid_ref_graphemes(grid_ref, heap.as_mut_ptr(), heap.len(), &raw mut written)
    })?;
    for &cp in &heap[..written] {
        if let Some(ch) = char::from_u32(cp) {
            out.push(ch);
        }
    }
    Ok(())
}

fn spots_to_spans(spots: &[CellSpot]) -> Vec<SelectionRange> {
    let mut spans: Vec<SelectionRange> = Vec::new();
    for spot in spots {
        let end_col = spot.col.saturating_add(spot.width.saturating_sub(1));
        if let Some(last) = spans.last_mut()
            && last.row == spot.row
            && spot.col <= last.end_col.saturating_add(1)
        {
            last.end_col = last.end_col.max(end_col);
        } else {
            spans.push(SelectionRange {
                row: spot.row,
                start_col: spot.col,
                end_col,
            });
        }
    }
    spans
}
