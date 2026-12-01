//! Plain NDJSON and binary framed wire codec.

use serde::{Deserialize, Serialize};
use thiserror::Error;
use tokio::io::{
    AsyncBufRead, AsyncBufReadExt, AsyncRead, AsyncReadExt, AsyncWrite, AsyncWriteExt,
};

/// Fixed binary frame header length in bytes: 4-byte channel + 1-byte kind + 4-byte length.
pub const HEADER_LEN: usize = 9;
/// Maximum permitted payload length per binary frame (16 MiB).
pub const MAX_FRAME_LEN: u32 = 16 * 1024 * 1024;
/// Initial per-channel flow-control credit window (256 KiB).
pub const INITIAL_CREDIT_WINDOW: u32 = 256 * 1024;
/// Reserved channel ID for the OpenRPC control plane.
pub const CONTROL_CHANNEL: u32 = 0;

/// Binary frame kinds multiplexed on a framed connection.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash)]
#[repr(u8)]
pub enum FrameKind {
    Data = 0,
    Credit = 1,
    Close = 2,
    Resize = 3,
    Focus = 4,
    Facts = 5,
    AutomaticInput = 6,
}

impl FrameKind {
    pub fn as_u8(self) -> u8 {
        self as u8
    }
}

impl TryFrom<u8> for FrameKind {
    type Error = WireError;

    fn try_from(value: u8) -> Result<Self, Self::Error> {
        match value {
            0 => Ok(Self::Data),
            1 => Ok(Self::Credit),
            2 => Ok(Self::Close),
            3 => Ok(Self::Resize),
            4 => Ok(Self::Focus),
            5 => Ok(Self::Facts),
            6 => Ok(Self::AutomaticInput),
            other => Err(WireError::UnknownFrameKind(other)),
        }
    }
}

/// Reason payload carried in a core-to-client `CLOSE` frame.
#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize)]
pub struct ClosePayload {
    #[serde(default)]
    pub reason: Option<String>,
    #[serde(default)]
    pub exit_code: Option<i32>,
    #[serde(default)]
    pub signal: Option<i32>,
}

/// A single decoded binary frame.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Frame {
    pub channel: u32,
    pub kind: FrameKind,
    pub payload: Vec<u8>,
}

impl Frame {
    pub fn data(channel: u32, payload: Vec<u8>) -> Self {
        Self {
            channel,
            kind: FrameKind::Data,
            payload,
        }
    }

    pub fn credit(channel: u32, bytes: u32) -> Self {
        Self {
            channel,
            kind: FrameKind::Credit,
            payload: bytes.to_le_bytes().to_vec(),
        }
    }

    pub fn close(channel: u32, payload: Vec<u8>) -> Self {
        Self {
            channel,
            kind: FrameKind::Close,
            payload,
        }
    }

    pub fn resize(channel: u32, cols: u16, rows: u16) -> Self {
        let mut payload = Vec::with_capacity(4);
        payload.extend_from_slice(&cols.to_le_bytes());
        payload.extend_from_slice(&rows.to_le_bytes());
        Self {
            channel,
            kind: FrameKind::Resize,
            payload,
        }
    }

    pub fn focus(channel: u32, focused: bool) -> Self {
        Self {
            channel,
            kind: FrameKind::Focus,
            payload: vec![u8::from(focused)],
        }
    }

    pub fn facts<T: Serialize>(channel: u32, display: &T) -> Result<Self, WireError> {
        Ok(Self {
            channel,
            kind: FrameKind::Facts,
            payload: serde_json::to_vec(display)?,
        })
    }

    pub fn automatic_input(channel: u32, payload: Vec<u8>) -> Self {
        Self {
            channel,
            kind: FrameKind::AutomaticInput,
            payload,
        }
    }

    pub fn parse_credit(&self) -> Result<u32, WireError> {
        let bytes: [u8; 4] =
            self.payload
                .as_slice()
                .try_into()
                .map_err(|_| WireError::InvalidPayload {
                    kind: FrameKind::Credit,
                    reason: "expected 4-byte little-endian u32",
                })?;
        Ok(u32::from_le_bytes(bytes))
    }

    pub fn parse_resize(&self) -> Result<(u16, u16), WireError> {
        let bytes: [u8; 4] =
            self.payload
                .as_slice()
                .try_into()
                .map_err(|_| WireError::InvalidPayload {
                    kind: FrameKind::Resize,
                    reason: "expected 4-byte cols/rows u16 pair",
                })?;
        let cols = u16::from_le_bytes([bytes[0], bytes[1]]);
        let rows = u16::from_le_bytes([bytes[2], bytes[3]]);
        Ok((cols, rows))
    }

    pub fn parse_close_payload(&self) -> Option<ClosePayload> {
        if self.payload.is_empty() {
            return None;
        }
        serde_json::from_slice(&self.payload).ok()
    }
}

/// Errors produced while encoding or decoding wire messages.
#[derive(Debug, Error)]
pub enum WireError {
    #[error("i/o error: {0}")]
    Io(#[from] std::io::Error),
    #[error("frame payload length {len} exceeds maximum {MAX_FRAME_LEN} bytes")]
    FrameTooLarge { len: usize },
    #[error("unknown frame kind {0}")]
    UnknownFrameKind(u8),
    #[error("invalid payload for frame kind {kind:?}: {reason}")]
    InvalidPayload {
        kind: FrameKind,
        reason: &'static str,
    },
    #[error("plain line exceeds maximum length {max_len} bytes")]
    LineTooLong { max_len: usize },
    #[error("plain line is not valid utf-8: {0}")]
    InvalidUtf8(#[from] std::string::FromUtf8Error),
    #[error("json serialization error: {0}")]
    Json(#[from] serde_json::Error),
}

pub fn encode_frame(frame: &Frame) -> Result<Vec<u8>, WireError> {
    if frame.payload.len() > MAX_FRAME_LEN as usize {
        return Err(WireError::FrameTooLarge {
            len: frame.payload.len(),
        });
    }
    let len = frame.payload.len() as u32;
    let mut out = Vec::with_capacity(HEADER_LEN + frame.payload.len());
    out.extend_from_slice(&frame.channel.to_le_bytes());
    out.push(frame.kind.as_u8());
    out.extend_from_slice(&len.to_le_bytes());
    out.extend_from_slice(&frame.payload);
    Ok(out)
}

pub async fn write_frame<W: AsyncWrite + Unpin>(
    writer: &mut W,
    frame: &Frame,
) -> Result<(), WireError> {
    let encoded = encode_frame(frame)?;
    writer.write_all(&encoded).await?;
    writer.flush().await?;
    Ok(())
}

pub async fn read_frame<R: AsyncRead + Unpin>(reader: &mut R) -> Result<Option<Frame>, WireError> {
    let mut header = [0u8; HEADER_LEN];
    let first = reader.read(&mut header[..1]).await?;
    if first == 0 {
        return Ok(None);
    }
    reader.read_exact(&mut header[1..]).await?;

    let channel = u32::from_le_bytes([header[0], header[1], header[2], header[3]]);
    let kind = FrameKind::try_from(header[4])?;
    let len = u32::from_le_bytes([header[5], header[6], header[7], header[8]]);
    if len > MAX_FRAME_LEN {
        return Err(WireError::FrameTooLarge { len: len as usize });
    }

    let mut payload = vec![0u8; len as usize];
    if !payload.is_empty() {
        reader.read_exact(&mut payload).await?;
    }
    Ok(Some(Frame {
        channel,
        kind,
        payload,
    }))
}

pub async fn write_plain_json<W: AsyncWrite + Unpin, T: Serialize>(
    writer: &mut W,
    msg: &T,
) -> Result<(), WireError> {
    let mut line = serde_json::to_vec(msg)?;
    line.push(b'\n');
    writer.write_all(&line).await?;
    writer.flush().await?;
    Ok(())
}

pub async fn read_plain_line<R: AsyncBufRead + Unpin>(
    reader: &mut R,
    max_len: usize,
) -> Result<Option<String>, WireError> {
    let mut buf = Vec::new();
    loop {
        let available = reader.fill_buf().await?;
        if available.is_empty() {
            if buf.is_empty() {
                return Ok(None);
            }
            break;
        }
        if let Some(pos) = available.iter().position(|&b| b == b'\n') {
            if buf.len() + pos > max_len {
                return Err(WireError::LineTooLong { max_len });
            }
            buf.extend_from_slice(&available[..pos]);
            reader.consume(pos + 1);
            break;
        }
        let chunk_len = available.len();
        if buf.len() + chunk_len > max_len {
            return Err(WireError::LineTooLong { max_len });
        }
        buf.extend_from_slice(available);
        reader.consume(chunk_len);
    }
    if buf.ends_with(b"\r") {
        buf.pop();
    }
    Ok(Some(String::from_utf8(buf)?))
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;
    use tokio::io::{AsyncWriteExt, BufReader};

    #[test]
    fn encodes_exact_nine_byte_little_endian_header_for_all_frame_kinds() {
        let cases = [
            (FrameKind::Data, 0u8),
            (FrameKind::Credit, 1),
            (FrameKind::Close, 2),
            (FrameKind::Resize, 3),
            (FrameKind::Focus, 4),
            (FrameKind::Facts, 5),
            (FrameKind::AutomaticInput, 6),
        ];
        for (kind, raw_kind) in cases {
            assert_eq!(FrameKind::try_from(raw_kind).unwrap(), kind);
            let frame = Frame {
                channel: 0x0102_0304,
                kind,
                payload: vec![0xaa, 0xbb, 0xcc],
            };
            let bytes = encode_frame(&frame).unwrap();
            assert_eq!(
                bytes,
                vec![
                    0x04, 0x03, 0x02, 0x01,     // channel LE
                    raw_kind, // kind
                    0x03, 0x00, 0x00, 0x00, // length LE
                    0xaa, 0xbb, 0xcc,
                ]
            );
        }
        assert!(matches!(
            FrameKind::try_from(7),
            Err(WireError::UnknownFrameKind(7))
        ));
    }

    #[test]
    fn rejects_frames_exceeding_sixteen_mib_limit() {
        let huge = Frame::data(1, vec![0u8; MAX_FRAME_LEN as usize + 1]);
        assert!(matches!(
            encode_frame(&huge),
            Err(WireError::FrameTooLarge { .. })
        ));
    }

    #[test]
    fn builds_and_parses_typed_control_payloads() {
        let credit = Frame::credit(3, INITIAL_CREDIT_WINDOW);
        assert_eq!(credit.payload, 262_144u32.to_le_bytes());
        assert_eq!(credit.parse_credit().unwrap(), INITIAL_CREDIT_WINDOW);

        let resize = Frame::resize(4, 120, 42);
        assert_eq!(resize.payload, vec![120, 0, 42, 0]);
        assert_eq!(resize.parse_resize().unwrap(), (120, 42));

        assert_eq!(Frame::focus(5, true).payload, vec![1]);
        assert_eq!(Frame::focus(5, false).payload, vec![0]);

        let close = Frame::close(
            6,
            br#"{"reason":"exited","exit_code":0,"signal":null}"#.to_vec(),
        );
        let parsed = close.parse_close_payload().unwrap();
        assert_eq!(parsed.reason.as_deref(), Some("exited"));
        assert_eq!(parsed.exit_code, Some(0));
        assert_eq!(parsed.signal, None);
        assert!(Frame::close(6, vec![]).parse_close_payload().is_none());
    }

    #[tokio::test]
    async fn reads_and_writes_frames_over_duplex_including_clean_eof_and_truncation() {
        let (mut client, mut server) = tokio::io::duplex(4096);
        let first = Frame::data(0, br#"{"jsonrpc":"2.0"}"#.to_vec());
        let second = Frame::automatic_input(9, b"\x1b[48;24;80t".to_vec());
        write_frame(&mut client, &first).await.unwrap();
        write_frame(&mut client, &second).await.unwrap();
        client.shutdown().await.unwrap();

        assert_eq!(read_frame(&mut server).await.unwrap(), Some(first));
        assert_eq!(read_frame(&mut server).await.unwrap(), Some(second));
        assert_eq!(read_frame(&mut server).await.unwrap(), None);

        let (mut bad_w, mut bad_r) = tokio::io::duplex(64);
        bad_w
            .write_all(&[1, 0, 0, 0, 0, 10, 0, 0, 0, 1, 2])
            .await
            .unwrap();
        bad_w.shutdown().await.unwrap();
        assert!(matches!(
            read_frame(&mut bad_r).await,
            Err(WireError::Io(_))
        ));

        let (mut big_w, mut big_r) = tokio::io::duplex(64);
        let mut hdr = [0u8; HEADER_LEN];
        hdr[5..9].copy_from_slice(&(MAX_FRAME_LEN + 1).to_le_bytes());
        big_w.write_all(&hdr).await.unwrap();
        assert!(matches!(
            read_frame(&mut big_r).await,
            Err(WireError::FrameTooLarge { .. })
        ));
    }

    #[tokio::test]
    async fn reads_and_writes_plain_ndjson_lines_with_length_limit() {
        let (mut writer, reader) = tokio::io::duplex(1024);
        let mut buf_reader = BufReader::new(reader);

        write_plain_json(&mut writer, &json!({"jsonrpc": "2.0", "id": 1}))
            .await
            .unwrap();
        writer
            .write_all(b"banner line with crlf\r\n")
            .await
            .unwrap();
        writer.write_all(b"oversized-line-payload\n").await.unwrap();
        writer.shutdown().await.unwrap();

        let line1 = read_plain_line(&mut buf_reader, 1024)
            .await
            .unwrap()
            .unwrap();
        let parsed: serde_json::Value = serde_json::from_str(&line1).unwrap();
        assert_eq!(parsed["id"], 1);

        let line2 = read_plain_line(&mut buf_reader, 1024)
            .await
            .unwrap()
            .unwrap();
        assert_eq!(line2, "banner line with crlf");

        assert!(matches!(
            read_plain_line(&mut buf_reader, 8).await,
            Err(WireError::LineTooLong { max_len: 8 })
        ));
    }
}
