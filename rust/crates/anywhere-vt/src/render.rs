//! Incremental dirty-row extraction from `GhosttyRenderState`.

use std::collections::HashMap;
use std::ffi::c_int;
use std::ptr;

use crate::ffi;
use crate::kitty::KittyFrameCache;
use crate::types::{
    CellStyle, CursorState, CursorStyle, DirtyKind, DirtyRow, ImageLayer, ImagePlacement,
    KittyPlacementKind, Rgb, SelectionRange, StyledRun, TerminalFrameDelta, TerminalScreen,
    UnderlineStyle, VtError,
};
use crate::{VtTerminal, check};

/// Reusable libghostty-vt render state and row/cell/image iterators owned by `VtTerminal`.
pub(crate) struct RenderState {
    state: ffi::GhosttyRenderState,
    row_iter: ffi::GhosttyRenderStateRowIterator,
    row_cells: ffi::GhosttyRenderStateRowCells,
    image_iter: ffi::GhosttyRenderStateImageIterator,
    kitty_cache: KittyFrameCache,
}

impl RenderState {
    pub(crate) fn new() -> Result<Self, VtError> {
        let mut state: ffi::GhosttyRenderState = ptr::null_mut();
        check(unsafe { ffi::ghostty_render_state_new(ptr::null(), &raw mut state) })?;

        let mut row_iter: ffi::GhosttyRenderStateRowIterator = ptr::null_mut();
        if let Err(err) = check(unsafe {
            ffi::ghostty_render_state_row_iterator_new(ptr::null(), &raw mut row_iter)
        }) {
            unsafe { ffi::ghostty_render_state_free(state) };
            return Err(err);
        }

        let mut row_cells: ffi::GhosttyRenderStateRowCells = ptr::null_mut();
        if let Err(err) = check(unsafe {
            ffi::ghostty_render_state_row_cells_new(ptr::null(), &raw mut row_cells)
        }) {
            unsafe {
                ffi::ghostty_render_state_row_iterator_free(row_iter);
                ffi::ghostty_render_state_free(state);
            }
            return Err(err);
        }

        let mut image_iter: ffi::GhosttyRenderStateImageIterator = ptr::null_mut();
        if let Err(err) = check(unsafe {
            ffi::ghostty_render_state_image_iterator_new(ptr::null(), &raw mut image_iter)
        }) {
            unsafe {
                ffi::ghostty_render_state_row_cells_free(row_cells);
                ffi::ghostty_render_state_row_iterator_free(row_iter);
                ffi::ghostty_render_state_free(state);
            }
            return Err(err);
        }

        Ok(Self {
            state,
            row_iter,
            row_cells,
            image_iter,
            kitty_cache: KittyFrameCache::default(),
        })
    }

    pub(crate) fn extract_delta(
        &mut self,
        term: &VtTerminal,
    ) -> Result<TerminalFrameDelta, VtError> {
        check(unsafe { ffi::ghostty_render_state_update(self.state, term.raw_handle()) })?;

        let mut cols: u16 = 0;
        let mut rows: u16 = 0;
        let mut raw_dirty: c_int = ffi::GHOSTTY_RENDER_STATE_DIRTY_FALSE;
        check(unsafe {
            ffi::ghostty_render_state_get(
                self.state,
                ffi::GHOSTTY_RENDER_STATE_DATA_COLS,
                (&raw mut cols).cast(),
            )
        })?;
        check(unsafe {
            ffi::ghostty_render_state_get(
                self.state,
                ffi::GHOSTTY_RENDER_STATE_DATA_ROWS,
                (&raw mut rows).cast(),
            )
        })?;
        check(unsafe {
            ffi::ghostty_render_state_get(
                self.state,
                ffi::GHOSTTY_RENDER_STATE_DATA_DIRTY,
                (&raw mut raw_dirty).cast(),
            )
        })?;

        let dirty = match raw_dirty {
            ffi::GHOSTTY_RENDER_STATE_DIRTY_PARTIAL => DirtyKind::Partial,
            ffi::GHOSTTY_RENDER_STATE_DIRTY_FULL => DirtyKind::Full,
            _ => DirtyKind::Clean,
        };

        let mut raw_cursor = ffi::GhosttyRenderStateCursor {
            size: std::mem::size_of::<ffi::GhosttyRenderStateCursor>(),
            viewport_has_value: false,
            viewport_x: 0,
            viewport_y: 0,
            wide_tail: false,
            visible: false,
            blinking: false,
            password_input: false,
            visual_style: ffi::GHOSTTY_CURSOR_STYLE_BLOCK,
        };
        check(unsafe {
            ffi::ghostty_render_state_get(
                self.state,
                ffi::GHOSTTY_RENDER_STATE_DATA_CURSOR,
                (&raw mut raw_cursor).cast(),
            )
        })?;

        let cursor = CursorState {
            visible: raw_cursor.visible,
            blinking: raw_cursor.blinking,
            password_input: raw_cursor.password_input,
            style: match raw_cursor.visual_style {
                ffi::GHOSTTY_CURSOR_STYLE_BAR => CursorStyle::Bar,
                ffi::GHOSTTY_CURSOR_STYLE_UNDERLINE => CursorStyle::Underline,
                ffi::GHOSTTY_CURSOR_STYLE_BLOCK_HOLLOW => CursorStyle::BlockHollow,
                _ => CursorStyle::Block,
            },
            viewport_pos: raw_cursor
                .viewport_has_value
                .then_some((raw_cursor.viewport_x, raw_cursor.viewport_y)),
            wide_tail: raw_cursor.viewport_has_value && raw_cursor.wide_tail,
        };

        let mut raw_colors = ffi::GhosttyRenderStateColors {
            size: std::mem::size_of::<ffi::GhosttyRenderStateColors>(),
            background: ffi::GhosttyColorRgb::default(),
            foreground: ffi::GhosttyColorRgb::default(),
            cursor: ffi::GhosttyColorRgb::default(),
            cursor_has_value: false,
            palette: [ffi::GhosttyColorRgb::default(); 256],
        };
        check(unsafe {
            ffi::ghostty_render_state_get(
                self.state,
                ffi::GHOSTTY_RENDER_STATE_DATA_COLORS,
                (&raw mut raw_colors).cast(),
            )
        })?;

        let mut hyperlinks = Vec::new();
        let mut hyperlink_map: HashMap<String, u32> = HashMap::new();
        let mut dirty_rows = Vec::new();
        let mut selection_ranges = Vec::new();

        // Collect viewport selection ranges across all rows so consumers have a full overlay even on Partial deltas.
        check(unsafe {
            ffi::ghostty_render_state_get(
                self.state,
                ffi::GHOSTTY_RENDER_STATE_DATA_ROW_ITERATOR,
                (&raw mut self.row_iter).cast(),
            )
        })?;
        let mut scan_y: u16 = 0;
        while unsafe { ffi::ghostty_render_state_row_iterator_next(self.row_iter) } {
            if let Some(sel) = read_row_selection(self.row_iter, scan_y)? {
                selection_ranges.push(sel);
            }
            scan_y = scan_y.saturating_add(1);
        }

        if dirty != DirtyKind::Clean {
            check(unsafe {
                ffi::ghostty_render_state_get(
                    self.state,
                    ffi::GHOSTTY_RENDER_STATE_DATA_ROW_ITERATOR,
                    (&raw mut self.row_iter).cast(),
                )
            })?;

            let mut y: u16 = 0;
            while unsafe {
                ffi::ghostty_render_state_row_iterator_next_dirty(self.row_iter, &raw mut y)
            } {
                let mut raw_row: ffi::GhosttyRow = 0;
                check(unsafe {
                    ffi::ghostty_render_state_row_get(
                        self.row_iter,
                        ffi::GHOSTTY_RENDER_STATE_ROW_DATA_RAW,
                        (&raw mut raw_row).cast(),
                    )
                })?;
                let mut wrapped = false;
                check(unsafe {
                    ffi::ghostty_row_get(
                        raw_row,
                        ffi::GHOSTTY_ROW_DATA_WRAP,
                        (&raw mut wrapped).cast(),
                    )
                })?;

                let row_selection = read_row_selection(self.row_iter, y)?;
                check(unsafe {
                    ffi::ghostty_render_state_row_get(
                        self.row_iter,
                        ffi::GHOSTTY_RENDER_STATE_ROW_DATA_CELLS,
                        (&raw mut self.row_cells).cast(),
                    )
                })?;

                let runs = extract_row_runs(
                    term.raw_handle(),
                    y,
                    self.row_cells,
                    &raw_colors.palette,
                    &mut hyperlinks,
                    &mut hyperlink_map,
                )?;

                dirty_rows.push(DirtyRow {
                    y,
                    wrapped,
                    selection: row_selection,
                    runs,
                });
            }
        }

        // Extract sorted image placements and sync Kitty RGBA8888 frame cache.
        let mut image_placements_generation: u64 = 0;
        let _ = unsafe {
            ffi::ghostty_render_state_get(
                self.state,
                ffi::GHOSTTY_RENDER_STATE_DATA_IMAGE_PLACEMENTS_GENERATION,
                (&raw mut image_placements_generation).cast(),
            )
        };
        let image_placements = extract_image_placements(self.state, self.image_iter)?;
        let (kitty_frames, removed_image_ids) = self
            .kitty_cache
            .sync(term.raw_handle(), &image_placements)?;

        // Consume dirty flags so the next unchanged update reports Clean.
        check(unsafe { ffi::ghostty_render_state_clean(self.state) })?;

        let search_matches = term.search_viewport_highlights()?;
        let scrollbar = term.scrollbar()?;
        Ok(TerminalFrameDelta {
            dirty,
            cols,
            rows,
            default_fg: raw_colors.foreground.into(),
            default_bg: raw_colors.background.into(),
            cursor_color: raw_colors
                .cursor_has_value
                .then(|| raw_colors.cursor.into()),
            cursor,
            dirty_rows,
            hyperlinks,
            selection_ranges,
            search_matches,
            scroll_offset: scrollbar.offset,
            total_lines: scrollbar.total,
            is_alt_screen: term.active_screen() == TerminalScreen::Alternate,
            image_placements_generation,
            image_placements,
            kitty_frames,
            removed_image_ids,
        })
    }
}

impl Drop for RenderState {
    fn drop(&mut self) {
        unsafe {
            ffi::ghostty_render_state_image_iterator_free(self.image_iter);
            ffi::ghostty_render_state_row_cells_free(self.row_cells);
            ffi::ghostty_render_state_row_iterator_free(self.row_iter);
            ffi::ghostty_render_state_free(self.state);
        }
    }
}

fn extract_image_placements(
    state: ffi::GhosttyRenderState,
    mut image_iter: ffi::GhosttyRenderStateImageIterator,
) -> Result<Vec<ImagePlacement>, VtError> {
    let res = unsafe {
        ffi::ghostty_render_state_get(
            state,
            ffi::GHOSTTY_RENDER_STATE_DATA_IMAGE_ITERATOR,
            (&raw mut image_iter).cast(),
        )
    };
    if res == ffi::GHOSTTY_UNSUPPORTED || res == ffi::GHOSTTY_NO_VALUE {
        return Ok(Vec::new());
    }
    check(res)?;

    let mut placements = Vec::new();
    while unsafe { ffi::ghostty_render_state_image_iterator_next(image_iter) } {
        let mut protocol: c_int = 0;
        check(unsafe {
            ffi::ghostty_render_state_image_get(
                image_iter,
                ffi::GHOSTTY_RENDER_STATE_IMAGE_DATA_PROTOCOL,
                (&raw mut protocol).cast(),
            )
        })?;
        if protocol != ffi::GHOSTTY_IMAGE_PROTOCOL_KITTY {
            continue;
        }

        let mut image_id: u32 = 0;
        let mut image_generation: u64 = 0;
        let mut raw_layer: c_int = ffi::GHOSTTY_IMAGE_LAYER_ABOVE_TEXT;
        let mut z: i32 = 0;
        let mut viewport_col: i32 = 0;
        let mut viewport_row: i32 = 0;
        let mut grid_cols: u32 = 0;
        let mut grid_rows: u32 = 0;
        let mut cell_offset_x: u32 = 0;
        let mut cell_offset_y: u32 = 0;
        let mut pixel_width: u32 = 0;
        let mut pixel_height: u32 = 0;
        let mut source_x: u32 = 0;
        let mut source_y: u32 = 0;
        let mut source_width: u32 = 0;
        let mut source_height: u32 = 0;
        let mut placement_id: u32 = 0;
        let mut raw_kind: c_int = ffi::GHOSTTY_RENDER_STATE_KITTY_PLACEMENT_KIND_FIXED;

        unsafe {
            check(ffi::ghostty_render_state_image_get(
                image_iter,
                ffi::GHOSTTY_RENDER_STATE_IMAGE_DATA_IMAGE_ID,
                (&raw mut image_id).cast(),
            ))?;
            check(ffi::ghostty_render_state_image_get(
                image_iter,
                ffi::GHOSTTY_RENDER_STATE_IMAGE_DATA_IMAGE_GENERATION,
                (&raw mut image_generation).cast(),
            ))?;
            check(ffi::ghostty_render_state_image_get(
                image_iter,
                ffi::GHOSTTY_RENDER_STATE_IMAGE_DATA_LAYER,
                (&raw mut raw_layer).cast(),
            ))?;
            check(ffi::ghostty_render_state_image_get(
                image_iter,
                ffi::GHOSTTY_RENDER_STATE_IMAGE_DATA_Z,
                (&raw mut z).cast(),
            ))?;
            check(ffi::ghostty_render_state_image_get(
                image_iter,
                ffi::GHOSTTY_RENDER_STATE_IMAGE_DATA_VIEWPORT_COL,
                (&raw mut viewport_col).cast(),
            ))?;
            check(ffi::ghostty_render_state_image_get(
                image_iter,
                ffi::GHOSTTY_RENDER_STATE_IMAGE_DATA_VIEWPORT_ROW,
                (&raw mut viewport_row).cast(),
            ))?;
            check(ffi::ghostty_render_state_image_get(
                image_iter,
                ffi::GHOSTTY_RENDER_STATE_IMAGE_DATA_GRID_COLS,
                (&raw mut grid_cols).cast(),
            ))?;
            check(ffi::ghostty_render_state_image_get(
                image_iter,
                ffi::GHOSTTY_RENDER_STATE_IMAGE_DATA_GRID_ROWS,
                (&raw mut grid_rows).cast(),
            ))?;
            check(ffi::ghostty_render_state_image_get(
                image_iter,
                ffi::GHOSTTY_RENDER_STATE_IMAGE_DATA_CELL_OFFSET_X,
                (&raw mut cell_offset_x).cast(),
            ))?;
            check(ffi::ghostty_render_state_image_get(
                image_iter,
                ffi::GHOSTTY_RENDER_STATE_IMAGE_DATA_CELL_OFFSET_Y,
                (&raw mut cell_offset_y).cast(),
            ))?;
            check(ffi::ghostty_render_state_image_get(
                image_iter,
                ffi::GHOSTTY_RENDER_STATE_IMAGE_DATA_PIXEL_WIDTH,
                (&raw mut pixel_width).cast(),
            ))?;
            check(ffi::ghostty_render_state_image_get(
                image_iter,
                ffi::GHOSTTY_RENDER_STATE_IMAGE_DATA_PIXEL_HEIGHT,
                (&raw mut pixel_height).cast(),
            ))?;
            check(ffi::ghostty_render_state_image_get(
                image_iter,
                ffi::GHOSTTY_RENDER_STATE_IMAGE_DATA_SOURCE_X,
                (&raw mut source_x).cast(),
            ))?;
            check(ffi::ghostty_render_state_image_get(
                image_iter,
                ffi::GHOSTTY_RENDER_STATE_IMAGE_DATA_SOURCE_Y,
                (&raw mut source_y).cast(),
            ))?;
            check(ffi::ghostty_render_state_image_get(
                image_iter,
                ffi::GHOSTTY_RENDER_STATE_IMAGE_DATA_SOURCE_WIDTH,
                (&raw mut source_width).cast(),
            ))?;
            check(ffi::ghostty_render_state_image_get(
                image_iter,
                ffi::GHOSTTY_RENDER_STATE_IMAGE_DATA_SOURCE_HEIGHT,
                (&raw mut source_height).cast(),
            ))?;
            check(ffi::ghostty_render_state_image_get(
                image_iter,
                ffi::GHOSTTY_RENDER_STATE_IMAGE_DATA_KITTY_PLACEMENT_ID,
                (&raw mut placement_id).cast(),
            ))?;
            check(ffi::ghostty_render_state_image_get(
                image_iter,
                ffi::GHOSTTY_RENDER_STATE_IMAGE_DATA_KITTY_KIND,
                (&raw mut raw_kind).cast(),
            ))?;
        }

        let layer = match raw_layer {
            ffi::GHOSTTY_IMAGE_LAYER_BELOW_BACKGROUND => ImageLayer::BelowBackground,
            ffi::GHOSTTY_IMAGE_LAYER_BELOW_TEXT => ImageLayer::BelowText,
            _ => ImageLayer::AboveText,
        };
        let kind = match raw_kind {
            ffi::GHOSTTY_RENDER_STATE_KITTY_PLACEMENT_KIND_VIRTUAL => KittyPlacementKind::Virtual,
            ffi::GHOSTTY_RENDER_STATE_KITTY_PLACEMENT_KIND_RELATIVE => KittyPlacementKind::Relative,
            _ => KittyPlacementKind::Fixed,
        };

        placements.push(ImagePlacement {
            image_id,
            image_generation,
            placement_id,
            kind,
            layer,
            z,
            viewport_col,
            viewport_row,
            grid_cols,
            grid_rows,
            cell_offset_x,
            cell_offset_y,
            pixel_width,
            pixel_height,
            source_x,
            source_y,
            source_width,
            source_height,
        });
    }

    // Bottom-up draw order: layer ascending, then z-index ascending.
    placements.sort_by_key(|p| (p.layer, p.z, p.image_id, p.placement_id));
    Ok(placements)
}

fn read_row_selection(
    row_iter: ffi::GhosttyRenderStateRowIterator,
    row: u16,
) -> Result<Option<SelectionRange>, VtError> {
    let mut sel = ffi::GhosttyRenderStateRowSelection {
        size: std::mem::size_of::<ffi::GhosttyRenderStateRowSelection>(),
        start_x: 0,
        end_x: 0,
    };
    let res = unsafe {
        ffi::ghostty_render_state_row_get(
            row_iter,
            ffi::GHOSTTY_RENDER_STATE_ROW_DATA_SELECTION,
            (&raw mut sel).cast(),
        )
    };
    if res == ffi::GHOSTTY_NO_VALUE {
        Ok(None)
    } else {
        check(res)?;
        Ok(Some(SelectionRange {
            row,
            start_col: sel.start_x,
            end_col: sel.end_x,
        }))
    }
}

fn extract_row_runs(
    term: ffi::GhosttyTerminal,
    y: u16,
    row_cells: ffi::GhosttyRenderStateRowCells,
    palette: &[ffi::GhosttyColorRgb; 256],
    hyperlinks: &mut Vec<String>,
    hyperlink_map: &mut HashMap<String, u32>,
) -> Result<Vec<StyledRun>, VtError> {
    let mut runs: Vec<StyledRun> = Vec::new();
    let mut x: u16 = 0;

    while unsafe { ffi::ghostty_render_state_row_cells_next(row_cells) } {
        let col = x;
        x = x.saturating_add(1);

        let mut raw_cell: ffi::GhosttyCell = 0;
        check(unsafe {
            ffi::ghostty_render_state_row_cells_get(
                row_cells,
                ffi::GHOSTTY_RENDER_STATE_ROW_CELLS_DATA_RAW,
                (&raw mut raw_cell).cast(),
            )
        })?;

        let mut wide: c_int = ffi::GHOSTTY_CELL_WIDE_NARROW;
        let mut content_tag: c_int = 0;
        let mut has_text = false;
        let mut has_styling = false;
        let mut has_hyperlink = false;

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
                ffi::GHOSTTY_CELL_DATA_CONTENT_TAG,
                (&raw mut content_tag).cast(),
            ))?;
            check(ffi::ghostty_cell_get(
                raw_cell,
                ffi::GHOSTTY_CELL_DATA_HAS_TEXT,
                (&raw mut has_text).cast(),
            ))?;
            check(ffi::ghostty_cell_get(
                raw_cell,
                ffi::GHOSTTY_CELL_DATA_HAS_STYLING,
                (&raw mut has_styling).cast(),
            ))?;
            check(ffi::ghostty_cell_get(
                raw_cell,
                ffi::GHOSTTY_CELL_DATA_HAS_HYPERLINK,
                (&raw mut has_hyperlink).cast(),
            ))?;
        }

        let has_bg_only = content_tag == ffi::GHOSTTY_CELL_CONTENT_BG_COLOR_PALETTE
            || content_tag == ffi::GHOSTTY_CELL_CONTENT_BG_COLOR_RGB;

        let style = if has_styling || has_bg_only {
            read_cell_style(row_cells, has_styling, palette)?
        } else {
            CellStyle::default()
        };

        let hyperlink_id = if has_hyperlink {
            read_hyperlink_id(term, col, y, hyperlinks, hyperlink_map)?
        } else {
            None
        };

        let is_spacer_head = wide == ffi::GHOSTTY_CELL_WIDE_SPACER_HEAD;
        if is_spacer_head || !has_text {
            if style == CellStyle::default() && hyperlink_id.is_none() {
                continue;
            }
            append_run(&mut runs, col, 1, " ", style, hyperlink_id, false, false);
            continue;
        }

        let text = read_cell_utf8(row_cells)?;
        if text.is_empty() {
            continue;
        }

        let is_wide = wide == ffi::GHOSTTY_CELL_WIDE_WIDE;
        let col_width = if is_wide { 2 } else { 1 };
        let is_grapheme = content_tag == ffi::GHOSTTY_CELL_CONTENT_CODEPOINT_GRAPHEME;

        append_run(
            &mut runs,
            col,
            col_width,
            &text,
            style,
            hyperlink_id,
            is_wide,
            is_grapheme,
        );
    }

    Ok(runs)
}

#[allow(clippy::too_many_arguments)]
fn append_run(
    runs: &mut Vec<StyledRun>,
    col: u16,
    col_width: u16,
    text: &str,
    style: CellStyle,
    hyperlink_id: Option<u32>,
    wide: bool,
    grapheme: bool,
) {
    if !grapheme
        && let Some(prev) = runs.last_mut()
        && !prev.grapheme
        && prev.start_col.saturating_add(prev.col_width) == col
        && prev.style == style
        && prev.hyperlink_id == hyperlink_id
        && prev.wide == wide
    {
        prev.text.push_str(text);
        prev.col_width = prev.col_width.saturating_add(col_width);
        return;
    }

    runs.push(StyledRun {
        start_col: col,
        col_width,
        text: text.to_owned(),
        style,
        hyperlink_id,
        wide,
        grapheme,
    });
}

fn read_cell_style(
    row_cells: ffi::GhosttyRenderStateRowCells,
    has_styling: bool,
    palette: &[ffi::GhosttyColorRgb; 256],
) -> Result<CellStyle, VtError> {
    let mut style = CellStyle::default();

    let mut raw_fg = ffi::GhosttyColorRgb::default();
    let fg_res = unsafe {
        ffi::ghostty_render_state_row_cells_get(
            row_cells,
            ffi::GHOSTTY_RENDER_STATE_ROW_CELLS_DATA_FG_COLOR,
            (&raw mut raw_fg).cast(),
        )
    };
    if fg_res == ffi::GHOSTTY_SUCCESS {
        style.fg = Some(raw_fg.into());
    } else if fg_res != ffi::GHOSTTY_NO_VALUE {
        check(fg_res)?;
    }

    let mut raw_bg = ffi::GhosttyColorRgb::default();
    let bg_res = unsafe {
        ffi::ghostty_render_state_row_cells_get(
            row_cells,
            ffi::GHOSTTY_RENDER_STATE_ROW_CELLS_DATA_BG_COLOR,
            (&raw mut raw_bg).cast(),
        )
    };
    if bg_res == ffi::GHOSTTY_SUCCESS {
        style.bg = Some(raw_bg.into());
    } else if bg_res != ffi::GHOSTTY_NO_VALUE {
        check(bg_res)?;
    }

    if has_styling {
        let mut raw_style = ffi::GhosttyStyle::default();
        check(unsafe {
            ffi::ghostty_render_state_row_cells_get(
                row_cells,
                ffi::GHOSTTY_RENDER_STATE_ROW_CELLS_DATA_STYLE,
                (&raw mut raw_style).cast(),
            )
        })?;

        let flags = raw_style.flags;
        style.bold = (flags & ffi::GHOSTTY_STYLE_FLAG_BOLD) != 0;
        style.italic = (flags & ffi::GHOSTTY_STYLE_FLAG_ITALIC) != 0;
        style.faint = (flags & ffi::GHOSTTY_STYLE_FLAG_FAINT) != 0;
        style.blink = (flags & ffi::GHOSTTY_STYLE_FLAG_BLINK) != 0;
        style.inverse = (flags & ffi::GHOSTTY_STYLE_FLAG_INVERSE) != 0;
        style.invisible = (flags & ffi::GHOSTTY_STYLE_FLAG_INVISIBLE) != 0;
        style.strikethrough = (flags & ffi::GHOSTTY_STYLE_FLAG_STRIKETHROUGH) != 0;
        style.overline = (flags & ffi::GHOSTTY_STYLE_FLAG_OVERLINE) != 0;

        let underline_bits =
            (flags & ffi::GHOSTTY_STYLE_UNDERLINE_MASK) >> ffi::GHOSTTY_STYLE_UNDERLINE_SHIFT;
        style.underline = match underline_bits {
            ffi::GHOSTTY_SGR_UNDERLINE_NONE => UnderlineStyle::None,
            ffi::GHOSTTY_SGR_UNDERLINE_SINGLE => UnderlineStyle::Single,
            ffi::GHOSTTY_SGR_UNDERLINE_DOUBLE => UnderlineStyle::Double,
            ffi::GHOSTTY_SGR_UNDERLINE_CURLY => UnderlineStyle::Curly,
            ffi::GHOSTTY_SGR_UNDERLINE_DOTTED => UnderlineStyle::Dotted,
            ffi::GHOSTTY_SGR_UNDERLINE_DASHED => UnderlineStyle::Dashed,
            _ => UnderlineStyle::None,
        };

        style.underline_color = resolve_style_color(raw_style.underline_color, palette);
    }

    Ok(style)
}

fn resolve_style_color(
    color: ffi::GhosttyStyleColor,
    palette: &[ffi::GhosttyColorRgb; 256],
) -> Option<Rgb> {
    match color.tag {
        ffi::GHOSTTY_STYLE_COLOR_PALETTE => {
            let idx = unsafe { color.value.palette } as usize;
            Some(palette[idx].into())
        }
        ffi::GHOSTTY_STYLE_COLOR_RGB => Some(unsafe { color.value.rgb }.into()),
        _ => None,
    }
}

fn read_cell_utf8(row_cells: ffi::GhosttyRenderStateRowCells) -> Result<String, VtError> {
    let mut stack = [0u8; 64];
    let mut buf = ffi::GhosttyBuffer {
        ptr: stack.as_mut_ptr(),
        cap: stack.len(),
        len: 0,
    };
    let res = unsafe {
        ffi::ghostty_render_state_row_cells_get(
            row_cells,
            ffi::GHOSTTY_RENDER_STATE_ROW_CELLS_DATA_GRAPHEMES_UTF8,
            (&raw mut buf).cast(),
        )
    };
    if res == ffi::GHOSTTY_SUCCESS {
        return Ok(String::from_utf8_lossy(&stack[..buf.len]).into_owned());
    }
    if res != ffi::GHOSTTY_OUT_OF_SPACE {
        check(res)?;
    }

    let mut heap = vec![0u8; buf.len];
    let mut heap_buf = ffi::GhosttyBuffer {
        ptr: heap.as_mut_ptr(),
        cap: heap.len(),
        len: 0,
    };
    check(unsafe {
        ffi::ghostty_render_state_row_cells_get(
            row_cells,
            ffi::GHOSTTY_RENDER_STATE_ROW_CELLS_DATA_GRAPHEMES_UTF8,
            (&raw mut heap_buf).cast(),
        )
    })?;
    Ok(String::from_utf8_lossy(&heap[..heap_buf.len]).into_owned())
}

pub(crate) fn read_viewport_hyperlink_uri(
    term: ffi::GhosttyTerminal,
    col: u16,
    row: u16,
) -> Result<Option<String>, VtError> {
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
    let res = unsafe { ffi::ghostty_terminal_grid_ref(term, point, &raw mut grid_ref) };
    if res != ffi::GHOSTTY_SUCCESS {
        return Ok(None);
    }

    let mut needed: usize = 0;
    let res = unsafe {
        ffi::ghostty_grid_ref_hyperlink_uri(
            &raw const grid_ref,
            ptr::null_mut(),
            0,
            &raw mut needed,
        )
    };
    if res == ffi::GHOSTTY_SUCCESS && needed == 0 {
        return Ok(None);
    }
    if res != ffi::GHOSTTY_OUT_OF_SPACE {
        check(res)?;
    }

    let mut uri_bytes = vec![0u8; needed];
    let mut written: usize = 0;
    check(unsafe {
        ffi::ghostty_grid_ref_hyperlink_uri(
            &raw const grid_ref,
            uri_bytes.as_mut_ptr(),
            uri_bytes.len(),
            &raw mut written,
        )
    })?;
    Ok(Some(
        String::from_utf8_lossy(&uri_bytes[..written]).into_owned(),
    ))
}

fn read_hyperlink_id(
    term: ffi::GhosttyTerminal,
    col: u16,
    row: u16,
    hyperlinks: &mut Vec<String>,
    hyperlink_map: &mut HashMap<String, u32>,
) -> Result<Option<u32>, VtError> {
    let Some(uri) = read_viewport_hyperlink_uri(term, col, row)? else {
        return Ok(None);
    };
    if let Some(&id) = hyperlink_map.get(&uri) {
        return Ok(Some(id));
    }
    let id = hyperlinks.len() as u32;
    hyperlink_map.insert(uri.clone(), id);
    hyperlinks.push(uri);
    Ok(Some(id))
}
