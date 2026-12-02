use anywhere_vt::{ImageLayer, VtTerminal};

fn base64_encode(input: &[u8]) -> String {
    const TABLE: &[u8; 64] = b"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
    let mut out = String::with_capacity(input.len().div_ceil(3) * 4);
    for chunk in input.chunks(3) {
        let b0 = chunk[0];
        let b1 = *chunk.get(1).unwrap_or(&0);
        let b2 = *chunk.get(2).unwrap_or(&0);
        out.push(TABLE[(b0 >> 2) as usize] as char);
        out.push(TABLE[(((b0 & 0x03) << 4) | (b1 >> 4)) as usize] as char);
        if chunk.len() > 1 {
            out.push(TABLE[(((b1 & 0x0F) << 2) | (b2 >> 6)) as usize] as char);
        } else {
            out.push('=');
        }
        if chunk.len() > 2 {
            out.push(TABLE[(b2 & 0x3F) as usize] as char);
        } else {
            out.push('=');
        }
    }
    out
}

fn make_rgba_png(width: u32, height: u32, rgba: &[u8]) -> Vec<u8> {
    let mut out = Vec::new();
    {
        let mut encoder = png::Encoder::new(&mut out, width, height);
        encoder.set_color(png::ColorType::Rgba);
        encoder.set_depth(png::BitDepth::Eight);
        let mut writer = encoder.write_header().expect("png header");
        writer.write_image_data(rgba).expect("png pixels");
    }
    out
}

#[test]
fn decodes_static_rgb_kitty_image_caches_by_generation_and_handles_deletion() {
    let mut term = VtTerminal::new(40, 12).expect("terminal creation succeeds");
    term.resize(40, 12, 8, 16).expect("resize succeeds");

    // 2x1 RGB image: red pixel (255,0,0) and blue pixel (0,0,255).
    let rgb = [255u8, 0, 0, 0, 0, 255];
    let payload = base64_encode(&rgb);
    let seq = format!("\x1b_Ga=T,f=24,i=7,p=1,s=2,v=1,z=5;{payload}\x1b\\");
    term.write(seq.as_bytes());

    let storage_gen = term
        .kitty_graphics_generation()
        .expect("storage generation query");
    assert!(storage_gen > 0);

    let delta = term.extract_frame_delta().expect("frame delta");
    assert_eq!(delta.image_placements.len(), 1);
    let placement = &delta.image_placements[0];
    assert_eq!(placement.image_id, 7);
    assert_eq!(placement.placement_id, 1);
    assert_eq!(placement.layer, ImageLayer::AboveText);
    assert_eq!(placement.z, 5);
    assert_eq!(placement.viewport_col, 0);
    assert_eq!(placement.viewport_row, 0);
    assert_eq!(placement.pixel_width, 2);
    assert_eq!(placement.pixel_height, 1);

    assert_eq!(delta.kitty_frames.len(), 1);
    let frame = &delta.kitty_frames[0];
    assert_eq!(frame.image_id, 7);
    assert_eq!(frame.generation, placement.image_generation);
    assert_eq!((frame.width, frame.height), (2, 1));
    assert_eq!(frame.rgba, vec![255, 0, 0, 255, 0, 0, 255, 255]);

    // Subsequent extraction with no changes must not re-emit the already cached image frame.
    let second = term.extract_frame_delta().expect("second delta");
    assert!(second.kitty_frames.is_empty());
    assert_eq!(second.image_placements.len(), 1);

    // Delete all placements & images.
    term.write(b"\x1b_Ga=d,d=A;\x1b\\");
    let after_delete = term.extract_frame_delta().expect("delta after delete");
    assert!(after_delete.image_placements.is_empty());
    assert_eq!(after_delete.removed_image_ids, vec![7]);
}

#[test]
fn decodes_static_png_kitty_image_via_registered_png_decoder() {
    let mut term = VtTerminal::new(40, 12).expect("terminal creation succeeds");
    term.resize(40, 12, 8, 16).expect("resize succeeds");

    let rgba = [10u8, 20, 30, 255, 40, 50, 60, 128];
    let png_bytes = make_rgba_png(2, 1, &rgba);
    let payload = base64_encode(&png_bytes);
    let seq = format!("\x1b_Ga=T,f=100,i=11,q=1;{payload}\x1b\\");
    term.write(seq.as_bytes());

    let delta = term.extract_frame_delta().expect("frame delta");
    assert_eq!(delta.image_placements.len(), 1);
    assert_eq!(delta.kitty_frames.len(), 1);
    let frame = &delta.kitty_frames[0];
    assert_eq!(frame.image_id, 11);
    assert_eq!((frame.width, frame.height), (2, 1));
    assert_eq!(frame.rgba, rgba);
}

#[test]
fn advances_animated_kitty_image_frames_on_animation_tick() {
    let mut term = VtTerminal::new(40, 12).expect("terminal creation succeeds");
    term.resize(40, 12, 8, 16).expect("resize succeeds");

    // Frame 1: 1x1 red RGBA, gap 40ms.
    let frame1 = base64_encode(&[255, 0, 0, 255]);
    // Frame 2: 1x1 green RGBA, gap 40ms.
    let frame2 = base64_encode(&[0, 255, 0, 255]);

    term.write(format!("\x1b_Ga=T,f=32,i=42,s=1,v=1,z=40;{frame1}\x1b\\").as_bytes());
    term.write(format!("\x1b_Ga=f,f=32,i=42,s=1,v=1,z=40;{frame2}\x1b\\").as_bytes());
    // Start animation running (s=3) with infinite loop (v=1).
    term.write(b"\x1b_Ga=a,i=42,s=3,v=1;\x1b\\");

    let initial = term.extract_frame_delta().expect("initial animation frame");
    assert_eq!(initial.kitty_frames.len(), 1);
    assert_eq!(initial.kitty_frames[0].rgba, vec![255, 0, 0, 255]);
    let gen1 = initial.kitty_frames[0].generation;

    // First tick establishes clock anchor and returns when frame 2 is due.
    let next_ms = term
        .tick_animations(1_000)
        .expect("animation tick")
        .expect("animation should report next frame timestamp");
    assert!(next_ms >= 1_000);

    // Advancing clock to next_ms switches to frame 2 with a new generation and green pixel.
    let after_ms = term
        .tick_animations(next_ms)
        .expect("second animation tick");
    assert!(after_ms.is_some());

    let next_delta = term
        .extract_frame_delta()
        .expect("delta after animation frame advance");
    assert_eq!(next_delta.kitty_frames.len(), 1);
    assert_ne!(next_delta.kitty_frames[0].generation, gen1);
    assert_eq!(next_delta.kitty_frames[0].rgba, vec![0, 255, 0, 255]);
}
