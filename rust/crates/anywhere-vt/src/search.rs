//! Incremental search across primary screen, alternate screen, and scrollback.

use std::ffi::c_int;
use std::ptr;

use crate::ffi;
use crate::types::{SearchHighlight, SearchScrollPolicy, SearchState, SearchStatus, VtError};
use crate::{VtTerminal, check};

/// Owned RAII wrapper around `GhosttySearch`.
pub(crate) struct SearchHandle {
    raw: ffi::GhosttySearch,
}

impl SearchHandle {
    pub(crate) fn new(terminal: ffi::GhosttyTerminal) -> Result<Self, VtError> {
        let mut raw: ffi::GhosttySearch = ptr::null_mut();
        check(unsafe { ffi::ghostty_search_new(ptr::null(), &raw mut raw, terminal) })?;
        Ok(Self { raw })
    }

    pub(crate) fn set_query(&mut self, query: Option<&str>) -> Result<(), VtError> {
        match query {
            Some(q) if !q.is_empty() => {
                let s = ffi::GhosttyString {
                    ptr: q.as_ptr(),
                    len: q.len(),
                };
                check(unsafe {
                    ffi::ghostty_search_set(
                        self.raw,
                        ffi::GHOSTTY_SEARCH_OPT_NEEDLE,
                        (&raw const s).cast(),
                    )
                })
            }
            _ => check(unsafe {
                ffi::ghostty_search_set(self.raw, ffi::GHOSTTY_SEARCH_OPT_NEEDLE, ptr::null())
            }),
        }
    }

    pub(crate) fn set_scroll_policy(&mut self, policy: SearchScrollPolicy) -> Result<(), VtError> {
        let raw_policy: c_int = match policy {
            SearchScrollPolicy::IfNeeded => ffi::GHOSTTY_SEARCH_SCROLL_IF_NEEDED,
            SearchScrollPolicy::None => ffi::GHOSTTY_SEARCH_SCROLL_NONE,
        };
        check(unsafe {
            ffi::ghostty_search_set(
                self.raw,
                ffi::GHOSTTY_SEARCH_OPT_SELECT_SCROLL,
                (&raw const raw_policy).cast(),
            )
        })
    }

    pub(crate) fn feed(&mut self) -> Result<(), VtError> {
        check(unsafe { ffi::ghostty_search_feed(self.raw) })
    }

    pub(crate) fn tick(&mut self) -> Result<SearchStatus, VtError> {
        let mut raw_status: c_int = ffi::GHOSTTY_SEARCH_STATUS_COMPLETE;
        check(unsafe { ffi::ghostty_search_tick(self.raw, &raw mut raw_status) })?;
        Ok(decode_status(raw_status))
    }

    pub(crate) fn run(&mut self) -> Result<SearchStatus, VtError> {
        check(unsafe { ffi::ghostty_search_run(self.raw) })?;
        self.status()
    }

    pub(crate) fn select_next(&mut self) -> Result<bool, VtError> {
        let res = unsafe { ffi::ghostty_search_select_next(self.raw) };
        if res == ffi::GHOSTTY_NO_VALUE {
            Ok(false)
        } else {
            check(res)?;
            Ok(true)
        }
    }

    pub(crate) fn select_prev(&mut self) -> Result<bool, VtError> {
        let res = unsafe { ffi::ghostty_search_select_prev(self.raw) };
        if res == ffi::GHOSTTY_NO_VALUE {
            Ok(false)
        } else {
            check(res)?;
            Ok(true)
        }
    }

    pub(crate) fn status(&self) -> Result<SearchStatus, VtError> {
        let mut raw_status: c_int = ffi::GHOSTTY_SEARCH_STATUS_COMPLETE;
        check(unsafe {
            ffi::ghostty_search_get(
                self.raw,
                ffi::GHOSTTY_SEARCH_DATA_STATUS,
                (&raw mut raw_status).cast(),
            )
        })?;
        Ok(decode_status(raw_status))
    }

    pub(crate) fn snapshot(&self, term: &VtTerminal) -> Result<SearchState, VtError> {
        let status = self.status()?;

        let mut raw_needle = ffi::GhosttyString {
            ptr: ptr::null(),
            len: 0,
        };
        let needle_res = unsafe {
            ffi::ghostty_search_get(
                self.raw,
                ffi::GHOSTTY_SEARCH_DATA_NEEDLE,
                (&raw mut raw_needle).cast(),
            )
        };
        let query = if needle_res == ffi::GHOSTTY_NO_VALUE {
            None
        } else {
            check(needle_res)?;
            Some(unsafe { ffi::ghostty_string_to_owned(raw_needle) })
        };

        let mut total_matches: usize = 0;
        check(unsafe {
            ffi::ghostty_search_get(
                self.raw,
                ffi::GHOSTTY_SEARCH_DATA_TOTAL_MATCHES,
                (&raw mut total_matches).cast(),
            )
        })?;

        let mut raw_selected_idx: usize = 0;
        let sel_idx_res = unsafe {
            ffi::ghostty_search_get(
                self.raw,
                ffi::GHOSTTY_SEARCH_DATA_SELECTED_INDEX,
                (&raw mut raw_selected_idx).cast(),
            )
        };
        let selected_index = if sel_idx_res == ffi::GHOSTTY_NO_VALUE {
            None
        } else {
            check(sel_idx_res)?;
            Some(raw_selected_idx)
        };

        let viewport_highlights = self.viewport_highlights(term)?;

        Ok(SearchState {
            query,
            status,
            total_matches,
            selected_index,
            viewport_highlights,
        })
    }

    pub(crate) fn viewport_highlights(
        &self,
        term: &VtTerminal,
    ) -> Result<Vec<SearchHighlight>, VtError> {
        let mut probe = ffi::GhosttySelectionBuffer {
            ptr: ptr::null_mut(),
            cap: 0,
            len: 0,
        };
        let res = unsafe {
            ffi::ghostty_search_get(
                self.raw,
                ffi::GHOSTTY_SEARCH_DATA_VIEWPORT_MATCHES,
                (&raw mut probe).cast(),
            )
        };
        if res == ffi::GHOSTTY_SUCCESS && probe.len == 0 {
            return Ok(Vec::new());
        }
        if res != ffi::GHOSTTY_OUT_OF_SPACE {
            check(res)?;
        }

        let mut matches = vec![ffi::GhosttySelection::default(); probe.len];
        let mut buf = ffi::GhosttySelectionBuffer {
            ptr: matches.as_mut_ptr(),
            cap: matches.len(),
            len: 0,
        };
        check(unsafe {
            ffi::ghostty_search_get(
                self.raw,
                ffi::GHOSTTY_SEARCH_DATA_VIEWPORT_MATCHES,
                (&raw mut buf).cast(),
            )
        })?;
        matches.truncate(buf.len);

        let mut selected_match = ffi::GhosttySelection::default();
        let has_selected = unsafe {
            ffi::ghostty_search_get(
                self.raw,
                ffi::GHOSTTY_SEARCH_DATA_SELECTED_MATCH,
                (&raw mut selected_match).cast(),
            )
        } == ffi::GHOSTTY_SUCCESS;

        let cols = term.cols();
        let rows = term.rows();
        if cols == 0 || rows == 0 {
            return Ok(Vec::new());
        }
        let scrollbar = term.scrollbar()?;
        let viewport_top = scrollbar.offset;
        let viewport_bottom = viewport_top.saturating_add(u64::from(rows).saturating_sub(1));

        let mut highlights = Vec::new();
        for m in &matches {
            let mut is_selected = false;
            if has_selected {
                let _ = unsafe {
                    ffi::ghostty_terminal_selection_equal(
                        term.raw_handle(),
                        m,
                        &raw const selected_match,
                        &raw mut is_selected,
                    )
                };
            }

            let mut ordered = ffi::GhosttySelection::default();
            if unsafe {
                ffi::ghostty_terminal_selection_ordered(
                    term.raw_handle(),
                    m,
                    ffi::GHOSTTY_SELECTION_ORDER_FORWARD,
                    &raw mut ordered,
                )
            } != ffi::GHOSTTY_SUCCESS
            {
                continue;
            }

            let mut start_screen = ffi::GhosttyPointCoordinate::default();
            let mut end_screen = ffi::GhosttyPointCoordinate::default();
            if unsafe {
                ffi::ghostty_terminal_point_from_grid_ref(
                    term.raw_handle(),
                    &raw const ordered.start,
                    ffi::GHOSTTY_POINT_TAG_SCREEN,
                    &raw mut start_screen,
                )
            } != ffi::GHOSTTY_SUCCESS
            {
                continue;
            }
            if unsafe {
                ffi::ghostty_terminal_point_from_grid_ref(
                    term.raw_handle(),
                    &raw const ordered.end,
                    ffi::GHOSTTY_POINT_TAG_SCREEN,
                    &raw mut end_screen,
                )
            } != ffi::GHOSTTY_SUCCESS
            {
                continue;
            }

            let sy = u64::from(start_screen.y);
            let ey = u64::from(end_screen.y);
            if ey < viewport_top || sy > viewport_bottom {
                continue;
            }

            let clamped_start_y = sy.max(viewport_top);
            let clamped_end_y = ey.min(viewport_bottom);
            let last_col = cols.saturating_sub(1);

            for screen_y in clamped_start_y..=clamped_end_y {
                let viewport_row = (screen_y - viewport_top) as u16;
                let start_col = if screen_y == sy {
                    start_screen.x.min(last_col)
                } else {
                    0
                };
                let end_col = if screen_y == ey {
                    end_screen.x.min(last_col)
                } else {
                    last_col
                };
                highlights.push(SearchHighlight {
                    row: viewport_row,
                    start_col,
                    end_col,
                    is_selected,
                });
            }
        }

        highlights.sort_by_key(|h| (h.row, h.start_col, h.end_col));
        Ok(highlights)
    }
}

impl Drop for SearchHandle {
    fn drop(&mut self) {
        unsafe { ffi::ghostty_search_free(self.raw) };
    }
}

fn decode_status(raw: c_int) -> SearchStatus {
    match raw {
        ffi::GHOSTTY_SEARCH_STATUS_RUNNING => SearchStatus::Running,
        ffi::GHOSTTY_SEARCH_STATUS_FEED_REQUIRED => SearchStatus::FeedRequired,
        _ => SearchStatus::Complete,
    }
}
