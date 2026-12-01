//! Kitty graphics protocol PNG decoding, RGBA8888 frame cache, and animation ticking.

use std::collections::HashMap;
use std::ffi::{c_int, c_void};
use std::io::Cursor;
use std::panic::{AssertUnwindSafe, catch_unwind};
use std::ptr;
use std::sync::Once;

use crate::check;
use crate::ffi;
use crate::types::{ImagePlacement, KittyImageFrame, VtError};

const MAX_DECODED_IMAGE_BYTES: usize = 64 * 1024 * 1024;

/// Registers the process-global PNG decoder callback once for Kitty graphics (`f=100`).
pub(crate) fn ensure_png_decoder_installed() {
    static INIT: Once = Once::new();
    INIT.call_once(|| unsafe {
        let _ = ffi::ghostty_sys_set(
            ffi::GHOSTTY_SYS_OPT_DECODE_PNG,
            decode_png as ffi::GhosttySysDecodePngFn as *const c_void,
        );
    });
}

unsafe extern "C" fn decode_png(
    _userdata: *mut c_void,
    allocator: *const c_void,
    data: *const u8,
    data_len: usize,
    out: *mut ffi::GhosttySysImage,
) -> bool {
    if data.is_null() || data_len == 0 || out.is_null() {
        return false;
    }
    catch_unwind(AssertUnwindSafe(|| {
        let bytes = unsafe { std::slice::from_raw_parts(data, data_len) };
        let Some((width, height, rgba)) = decode_png_to_rgba(bytes) else {
            return false;
        };
        if rgba.is_empty() || rgba.len() > MAX_DECODED_IMAGE_BYTES {
            return false;
        }
        let dst = unsafe { ffi::ghostty_alloc(allocator, rgba.len()) };
        if dst.is_null() {
            return false;
        }
        unsafe {
            ptr::copy_nonoverlapping(rgba.as_ptr(), dst, rgba.len());
            *out = ffi::GhosttySysImage {
                width,
                height,
                data: dst,
                data_len: rgba.len(),
            };
        }
        true
    }))
    .unwrap_or(false)
}

fn decode_png_to_rgba(bytes: &[u8]) -> Option<(u32, u32, Vec<u8>)> {
    let mut decoder = png::Decoder::new(Cursor::new(bytes));
    decoder.set_transformations(
        png::Transformations::EXPAND | png::Transformations::STRIP_16 | png::Transformations::ALPHA,
    );
    let mut reader = decoder.read_info().ok()?;
    let buf_size = reader.output_buffer_size()?;
    if buf_size > MAX_DECODED_IMAGE_BYTES {
        return None;
    }
    let mut buf = vec![0u8; buf_size];
    let info = reader.next_frame(&mut buf).ok()?;
    let pixels = &buf[..info.buffer_size()];
    let rgba = match info.color_type {
        png::ColorType::Rgba => pixels.to_vec(),
        png::ColorType::Rgb => rgb_to_rgba(pixels),
        png::ColorType::GrayscaleAlpha => gray_alpha_to_rgba(pixels),
        png::ColorType::Grayscale => gray_to_rgba(pixels),
        _ => return None,
    };
    let expected = (info.width as usize)
        .checked_mul(info.height as usize)?
        .checked_mul(4)?;
    if rgba.len() != expected {
        return None;
    }
    Some((info.width, info.height, rgba))
}

fn rgb_to_rgba(src: &[u8]) -> Vec<u8> {
    let mut out = Vec::with_capacity((src.len() / 3) * 4);
    for &[r, g, b] in src.as_chunks::<3>().0 {
        out.extend_from_slice(&[r, g, b, 255]);
    }
    out
}

fn gray_alpha_to_rgba(src: &[u8]) -> Vec<u8> {
    let mut out = Vec::with_capacity((src.len() / 2) * 4);
    for &[g, a] in src.as_chunks::<2>().0 {
        out.extend_from_slice(&[g, g, g, a]);
    }
    out
}

fn gray_to_rgba(src: &[u8]) -> Vec<u8> {
    let mut out = Vec::with_capacity(src.len() * 4);
    for &g in src {
        out.extend_from_slice(&[g, g, g, 255]);
    }
    out
}

/// Tracks `(image_id -> generation)` of emitted Kitty frames to avoid re-sending unchanged textures.
#[derive(Default)]
pub(crate) struct KittyFrameCache {
    last_storage_generation: u64,
    emitted: HashMap<u32, u64>,
}

impl KittyFrameCache {
    pub(crate) fn sync(
        &mut self,
        term: ffi::GhosttyTerminal,
        placements: &[ImagePlacement],
    ) -> Result<(Vec<KittyImageFrame>, Vec<u32>), VtError> {
        let Some(graphics) = get_graphics(term)? else {
            let removed = self.clear_all();
            return Ok((Vec::new(), removed));
        };

        let storage_gen = storage_generation(graphics)?;
        let mut frames = Vec::new();

        // Emit any referenced image whose generation has not yet been sent.
        for placement in placements {
            if self.emitted.get(&placement.image_id) == Some(&placement.image_generation) {
                continue;
            }
            if let Some(frame) = read_image_frame(graphics, placement.image_id)? {
                self.emitted.insert(frame.image_id, frame.generation);
                frames.push(frame);
            }
        }

        // Prune deleted images whenever storage generation changes.
        let mut removed = Vec::new();
        if storage_gen != self.last_storage_generation {
            self.last_storage_generation = storage_gen;
            self.emitted.retain(|&id, _| {
                let alive = !unsafe { ffi::ghostty_kitty_graphics_image(graphics, id) }.is_null();
                if !alive {
                    removed.push(id);
                }
                alive
            });
            removed.sort_unstable();
        }

        Ok((frames, removed))
    }

    fn clear_all(&mut self) -> Vec<u32> {
        let mut removed: Vec<u32> = self.emitted.drain().map(|(id, _)| id).collect();
        removed.sort_unstable();
        self.last_storage_generation = 0;
        removed
    }
}

pub(crate) fn get_graphics(
    term: ffi::GhosttyTerminal,
) -> Result<Option<ffi::GhosttyKittyGraphics>, VtError> {
    let mut graphics: ffi::GhosttyKittyGraphics = ptr::null_mut();
    let res = unsafe {
        ffi::ghostty_terminal_get(
            term,
            ffi::GHOSTTY_TERMINAL_DATA_KITTY_GRAPHICS,
            (&raw mut graphics).cast(),
        )
    };
    if res == ffi::GHOSTTY_UNSUPPORTED || res == ffi::GHOSTTY_NO_VALUE {
        return Ok(None);
    }
    check(res)?;
    if graphics.is_null() {
        Ok(None)
    } else {
        Ok(Some(graphics))
    }
}

pub(crate) fn storage_generation(graphics: ffi::GhosttyKittyGraphics) -> Result<u64, VtError> {
    let mut generation: u64 = 0;
    check(unsafe {
        ffi::ghostty_kitty_graphics_get(
            graphics,
            ffi::GHOSTTY_KITTY_GRAPHICS_DATA_GENERATION,
            (&raw mut generation).cast(),
        )
    })?;
    Ok(generation)
}

pub(crate) fn tick_animations(
    term: ffi::GhosttyTerminal,
    now_ms: u64,
) -> Result<Option<u64>, VtError> {
    let Some(graphics) = get_graphics(term)? else {
        return Ok(None);
    };
    let mut next_ms: u64 = 0;
    let res =
        unsafe { ffi::ghostty_kitty_graphics_animation_tick(graphics, now_ms, &raw mut next_ms) };
    if res == ffi::GHOSTTY_NO_VALUE || res == ffi::GHOSTTY_UNSUPPORTED {
        return Ok(None);
    }
    check(res)?;
    Ok(Some(next_ms))
}

pub(crate) fn read_image_frame(
    graphics: ffi::GhosttyKittyGraphics,
    image_id: u32,
) -> Result<Option<KittyImageFrame>, VtError> {
    let image = unsafe { ffi::ghostty_kitty_graphics_image(graphics, image_id) };
    if image.is_null() {
        return Ok(None);
    }

    let mut width: u32 = 0;
    let mut height: u32 = 0;
    let mut format: c_int = ffi::GHOSTTY_KITTY_IMAGE_FORMAT_RGBA;
    let mut generation: u64 = 0;
    let mut pixels = ffi::GhosttyString {
        ptr: ptr::null(),
        len: 0,
    };

    unsafe {
        check(ffi::ghostty_kitty_graphics_image_get(
            image,
            ffi::GHOSTTY_KITTY_GRAPHICS_IMAGE_DATA_WIDTH,
            (&raw mut width).cast(),
        ))?;
        check(ffi::ghostty_kitty_graphics_image_get(
            image,
            ffi::GHOSTTY_KITTY_GRAPHICS_IMAGE_DATA_HEIGHT,
            (&raw mut height).cast(),
        ))?;
        check(ffi::ghostty_kitty_graphics_image_get(
            image,
            ffi::GHOSTTY_KITTY_GRAPHICS_IMAGE_DATA_FORMAT,
            (&raw mut format).cast(),
        ))?;
        check(ffi::ghostty_kitty_graphics_image_get(
            image,
            ffi::GHOSTTY_KITTY_GRAPHICS_IMAGE_DATA_GENERATION,
            (&raw mut generation).cast(),
        ))?;
        let px_res = ffi::ghostty_kitty_graphics_image_get(
            image,
            ffi::GHOSTTY_KITTY_GRAPHICS_IMAGE_DATA_PIXELS,
            (&raw mut pixels).cast(),
        );
        if px_res == ffi::GHOSTTY_NO_VALUE {
            return Ok(None);
        }
        check(px_res)?;
    }

    let raw = if pixels.ptr.is_null() || pixels.len == 0 {
        &[][..]
    } else {
        unsafe { std::slice::from_raw_parts(pixels.ptr, pixels.len) }
    };

    let rgba = match format {
        ffi::GHOSTTY_KITTY_IMAGE_FORMAT_RGBA => raw.to_vec(),
        ffi::GHOSTTY_KITTY_IMAGE_FORMAT_RGB => rgb_to_rgba(raw),
        ffi::GHOSTTY_KITTY_IMAGE_FORMAT_GRAY_ALPHA => gray_alpha_to_rgba(raw),
        ffi::GHOSTTY_KITTY_IMAGE_FORMAT_GRAY => gray_to_rgba(raw),
        _ => return Ok(None),
    };

    Ok(Some(KittyImageFrame {
        image_id,
        generation,
        width,
        height,
        rgba,
    }))
}
