//! Terminal selection, Copy Mode endpoint adjustment, and formatted plain-text extraction.

use std::ffi::c_int;
use std::ptr;

use crate::check;
use crate::ffi;
use crate::types::{SelectionAdjust, ViewportPos, VtError};

fn viewport_grid_ref(
    term: ffi::GhosttyTerminal,
    pos: ViewportPos,
) -> Result<ffi::GhosttyGridRef, VtError> {
    let point = ffi::GhosttyPoint {
        tag: ffi::GHOSTTY_POINT_TAG_VIEWPORT,
        value: ffi::GhosttyPointValue {
            coordinate: ffi::GhosttyPointCoordinate {
                x: pos.col,
                y: u32::from(pos.row),
            },
        },
    };
    let mut grid_ref = ffi::GhosttyGridRef::default();
    check(unsafe { ffi::ghostty_terminal_grid_ref(term, point, &raw mut grid_ref) })?;
    Ok(grid_ref)
}

fn install_selection(
    term: ffi::GhosttyTerminal,
    selection: &ffi::GhosttySelection,
) -> Result<(), VtError> {
    check(unsafe {
        ffi::ghostty_terminal_set(
            term,
            ffi::GHOSTTY_TERMINAL_OPT_SELECTION,
            (selection as *const ffi::GhosttySelection).cast(),
        )
    })
}

fn active_selection(term: ffi::GhosttyTerminal) -> Result<Option<ffi::GhosttySelection>, VtError> {
    let mut sel = ffi::GhosttySelection::default();
    let res = unsafe {
        ffi::ghostty_terminal_get(
            term,
            ffi::GHOSTTY_TERMINAL_DATA_SELECTION,
            (&raw mut sel).cast(),
        )
    };
    if res == ffi::GHOSTTY_NO_VALUE {
        Ok(None)
    } else {
        check(res)?;
        Ok(Some(sel))
    }
}

pub(crate) fn select_cells(
    term: ffi::GhosttyTerminal,
    start: ViewportPos,
    end: ViewportPos,
    rectangle: bool,
) -> Result<(), VtError> {
    let selection = ffi::GhosttySelection {
        start: viewport_grid_ref(term, start)?,
        end: viewport_grid_ref(term, end)?,
        rectangle,
    };
    install_selection(term, &selection)
}

pub(crate) fn select_word(term: ffi::GhosttyTerminal, pos: ViewportPos) -> Result<bool, VtError> {
    let opts = ffi::GhosttyTerminalSelectWordOptions {
        size: std::mem::size_of::<ffi::GhosttyTerminalSelectWordOptions>(),
        ref_: viewport_grid_ref(term, pos)?,
        boundary_codepoints: ptr::null(),
        boundary_codepoints_len: 0,
    };
    let mut sel = ffi::GhosttySelection::default();
    let res = unsafe { ffi::ghostty_terminal_select_word(term, &raw const opts, &raw mut sel) };
    if res == ffi::GHOSTTY_NO_VALUE {
        return Ok(false);
    }
    check(res)?;
    install_selection(term, &sel)?;
    Ok(true)
}

pub(crate) fn select_line(term: ffi::GhosttyTerminal, pos: ViewportPos) -> Result<bool, VtError> {
    let opts = ffi::GhosttyTerminalSelectLineOptions {
        size: std::mem::size_of::<ffi::GhosttyTerminalSelectLineOptions>(),
        ref_: viewport_grid_ref(term, pos)?,
        whitespace: ptr::null(),
        whitespace_len: 0,
        semantic_prompt_boundary: false,
    };
    let mut sel = ffi::GhosttySelection::default();
    let res = unsafe { ffi::ghostty_terminal_select_line(term, &raw const opts, &raw mut sel) };
    if res == ffi::GHOSTTY_NO_VALUE {
        return Ok(false);
    }
    check(res)?;
    install_selection(term, &sel)?;
    Ok(true)
}

pub(crate) fn select_all(term: ffi::GhosttyTerminal) -> Result<bool, VtError> {
    let mut sel = ffi::GhosttySelection::default();
    let res = unsafe { ffi::ghostty_terminal_select_all(term, &raw mut sel) };
    if res == ffi::GHOSTTY_NO_VALUE {
        return Ok(false);
    }
    check(res)?;
    install_selection(term, &sel)?;
    Ok(true)
}

pub(crate) fn select_output(term: ffi::GhosttyTerminal, pos: ViewportPos) -> Result<bool, VtError> {
    let grid_ref = viewport_grid_ref(term, pos)?;
    let mut sel = ffi::GhosttySelection::default();
    let res =
        unsafe { ffi::ghostty_terminal_select_output(term, &raw const grid_ref, &raw mut sel) };
    if res == ffi::GHOSTTY_NO_VALUE {
        return Ok(false);
    }
    check(res)?;
    install_selection(term, &sel)?;
    Ok(true)
}

pub(crate) fn adjust_selection(
    term: ffi::GhosttyTerminal,
    adjustment: SelectionAdjust,
) -> Result<bool, VtError> {
    let Some(mut sel) = active_selection(term)? else {
        return Ok(false);
    };
    let raw_adj: c_int = match adjustment {
        SelectionAdjust::Left => ffi::GHOSTTY_SELECTION_ADJUST_LEFT,
        SelectionAdjust::Right => ffi::GHOSTTY_SELECTION_ADJUST_RIGHT,
        SelectionAdjust::Up => ffi::GHOSTTY_SELECTION_ADJUST_UP,
        SelectionAdjust::Down => ffi::GHOSTTY_SELECTION_ADJUST_DOWN,
        SelectionAdjust::Home => ffi::GHOSTTY_SELECTION_ADJUST_HOME,
        SelectionAdjust::End => ffi::GHOSTTY_SELECTION_ADJUST_END,
        SelectionAdjust::PageUp => ffi::GHOSTTY_SELECTION_ADJUST_PAGE_UP,
        SelectionAdjust::PageDown => ffi::GHOSTTY_SELECTION_ADJUST_PAGE_DOWN,
        SelectionAdjust::BeginningOfLine => ffi::GHOSTTY_SELECTION_ADJUST_BEGINNING_OF_LINE,
        SelectionAdjust::EndOfLine => ffi::GHOSTTY_SELECTION_ADJUST_END_OF_LINE,
    };
    check(unsafe { ffi::ghostty_terminal_selection_adjust(term, &raw mut sel, raw_adj) })?;
    install_selection(term, &sel)?;
    Ok(true)
}

pub(crate) fn clear_selection(term: ffi::GhosttyTerminal) -> Result<(), VtError> {
    check(unsafe {
        ffi::ghostty_terminal_set(term, ffi::GHOSTTY_TERMINAL_OPT_SELECTION, ptr::null())
    })
}

pub(crate) fn has_selection(term: ffi::GhosttyTerminal) -> bool {
    matches!(active_selection(term), Ok(Some(_)))
}

pub(crate) fn selected_text(term: ffi::GhosttyTerminal) -> Result<Option<String>, VtError> {
    let Some(sel) = active_selection(term)? else {
        return Ok(None);
    };

    let mut formatter: ffi::GhosttyFormatter = ptr::null_mut();
    check(unsafe { ffi::ghostty_formatter_terminal_new(ptr::null(), &raw mut formatter, term) })?;

    let emit = ffi::GHOSTTY_FORMATTER_FORMAT_PLAIN;
    let unwrap = true;
    let trim = true;

    let setup = unsafe {
        check(ffi::ghostty_formatter_set(
            formatter,
            ffi::GHOSTTY_FORMATTER_OPT_EMIT,
            (&raw const emit).cast(),
        ))
        .and_then(|()| {
            check(ffi::ghostty_formatter_set(
                formatter,
                ffi::GHOSTTY_FORMATTER_OPT_UNWRAP,
                (&raw const unwrap).cast(),
            ))
        })
        .and_then(|()| {
            check(ffi::ghostty_formatter_set(
                formatter,
                ffi::GHOSTTY_FORMATTER_OPT_TRIM,
                (&raw const trim).cast(),
            ))
        })
        .and_then(|()| {
            check(ffi::ghostty_formatter_set(
                formatter,
                ffi::GHOSTTY_FORMATTER_OPT_SELECTION,
                (&raw const sel).cast(),
            ))
        })
    };
    if let Err(err) = setup {
        unsafe { ffi::ghostty_formatter_free(formatter) };
        return Err(err);
    }

    let mut buf: *mut u8 = ptr::null_mut();
    let mut len: usize = 0;
    let res = unsafe {
        ffi::ghostty_formatter_format_alloc(formatter, ptr::null(), &raw mut buf, &raw mut len)
    };
    unsafe { ffi::ghostty_formatter_free(formatter) };
    check(res)?;

    let text = if buf.is_null() || len == 0 {
        String::new()
    } else {
        let slice = unsafe { std::slice::from_raw_parts(buf, len) };
        let s = String::from_utf8_lossy(slice).into_owned();
        unsafe { ffi::ghostty_free(ptr::null(), buf, len) };
        s
    };
    Ok(Some(text))
}
