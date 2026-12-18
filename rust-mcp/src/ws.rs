use std::io::{self, Read, Write};
use std::net::TcpStream;
use std::sync::{Arc, Mutex};

pub const MAX_PAYLOAD: usize = 4 * 1024 * 1024;

#[derive(Clone)]
pub struct WsWriter {
    stream: Arc<Mutex<TcpStream>>,
}

pub fn encode_frame(first_byte: u8, payload: &[u8]) -> Vec<u8> {
    let len = payload.len();
    let hdr_len = if len < 126 {
        2
    } else if len <= 65535 {
        4
    } else {
        10
    };
    let mut frame = Vec::with_capacity(hdr_len + len);
    frame.push(first_byte);
    if len < 126 {
        frame.push(len as u8);
    } else if len <= 65535 {
        frame.push(126);
        frame.extend_from_slice(&(len as u16).to_be_bytes());
    } else {
        frame.push(127);
        frame.extend_from_slice(&(len as u64).to_be_bytes());
    }
    frame.extend_from_slice(payload);
    frame
}

#[inline]
pub fn unmask_in_place(data: &mut [u8], mask: [u8; 4]) {
    let mask8 = u64::from_ne_bytes([
        mask[0], mask[1], mask[2], mask[3], mask[0], mask[1], mask[2], mask[3],
    ]);
    let mut chunks = data.chunks_exact_mut(8);
    for chunk in &mut chunks {
        let mut word = [0u8; 8];
        word.copy_from_slice(chunk);
        let xored = u64::from_ne_bytes(word) ^ mask8;
        chunk.copy_from_slice(&xored.to_ne_bytes());
    }
    for (i, byte) in chunks.into_remainder().iter_mut().enumerate() {
        *byte ^= mask[i & 3];
    }
}

impl WsWriter {
    pub fn new(stream: TcpStream) -> Self {
        Self {
            stream: Arc::new(Mutex::new(stream)),
        }
    }

    pub fn send_text(&self, text: &str) -> io::Result<()> {
        self.send_frame(0x81, text.as_bytes())
    }

    pub fn send_pong(&self, payload: &[u8]) -> io::Result<()> {
        self.send_frame(0x8A, payload)
    }

    pub fn send_close(&self, code: u16, reason: &str) {
        let mut body = Vec::with_capacity(2 + reason.len());
        body.extend_from_slice(&code.to_be_bytes());
        body.extend_from_slice(reason.as_bytes());
        let _ = self.send_frame(0x88, &body);
        if let Ok(s) = self.stream.lock() {
            let _ = s.shutdown(std::net::Shutdown::Both);
        }
    }

    fn send_frame(&self, first_byte: u8, payload: &[u8]) -> io::Result<()> {
        let frame = encode_frame(first_byte, payload);
        let mut s = self
            .stream
            .lock()
            .map_err(|_| io::Error::new(io::ErrorKind::Other, "lock poisoned"))?;
        // Single coalesced write avoids split header/payload TCP packets on loopback.
        s.write_all(&frame)
    }
}

pub enum WsEvent {
    Text(String),
    Ping(Vec<u8>),
    Pong,
    Close,
}

pub fn read_ws_message<R: Read>(reader: &mut R) -> io::Result<WsEvent> {
    let mut assembled = Vec::new();
    let mut is_text = true;

    loop {
        let mut hdr = [0u8; 2];
        reader.read_exact(&mut hdr)?;
        let fin = (hdr[0] & 0x80) != 0;
        let opcode = hdr[0] & 0x0F;
        let masked = (hdr[1] & 0x80) != 0;
        let mut len = (hdr[1] & 0x7F) as usize;

        if len == 126 {
            let mut b = [0u8; 2];
            reader.read_exact(&mut b)?;
            len = u16::from_be_bytes(b) as usize;
        } else if len == 127 {
            let mut b = [0u8; 8];
            reader.read_exact(&mut b)?;
            let raw = u64::from_be_bytes(b);
            if raw > MAX_PAYLOAD as u64 {
                return Err(io::Error::new(
                    io::ErrorKind::InvalidData,
                    "WebSocket payload limit exceeded",
                ));
            }
            len = raw as usize;
        }

        let total = assembled.len().checked_add(len).ok_or_else(|| {
            io::Error::new(io::ErrorKind::InvalidData, "WebSocket payload overflow")
        })?;
        if len > MAX_PAYLOAD || total > MAX_PAYLOAD {
            return Err(io::Error::new(
                io::ErrorKind::InvalidData,
                "WebSocket payload limit exceeded",
            ));
        }

        let mut mask = [0u8; 4];
        if masked {
            reader.read_exact(&mut mask)?;
        }

        let mut data = vec![0u8; len];
        if len > 0 {
            reader.read_exact(&mut data)?;
        }
        if masked {
            unmask_in_place(&mut data, mask);
        }

        match opcode {
            0x8 => return Ok(WsEvent::Close),
            0x9 => return Ok(WsEvent::Ping(data)),
            0xA => return Ok(WsEvent::Pong),
            0x1 => {
                is_text = true;
                assembled.extend_from_slice(&data);
                if fin {
                    let s = String::from_utf8(assembled).map_err(|_| {
                        io::Error::new(io::ErrorKind::InvalidData, "Invalid UTF-8")
                    })?;
                    return Ok(WsEvent::Text(s));
                }
            }
            0x2 => {
                is_text = false;
                assembled.extend_from_slice(&data);
                if fin {
                    let s = String::from_utf8_lossy(&assembled).into_owned();
                    return Ok(WsEvent::Text(s));
                }
            }
            0x0 => {
                assembled.extend_from_slice(&data);
                if fin {
                    let s = if is_text {
                        String::from_utf8(assembled).map_err(|_| {
                            io::Error::new(io::ErrorKind::InvalidData, "Invalid UTF-8")
                        })?
                    } else {
                        String::from_utf8_lossy(&assembled).into_owned()
                    };
                    return Ok(WsEvent::Text(s));
                }
            }
            _ => {}
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::io::Cursor;

    #[test]
    fn encode_frame_coalesces_header_and_payload() {
        let f = encode_frame(0x81, b"hello");
        assert_eq!(&f[..2], &[0x81, 5]);
        assert_eq!(&f[2..], b"hello");

        let medium = vec![b'x'; 300];
        let f2 = encode_frame(0x81, &medium);
        assert_eq!(f2.len(), 4 + 300);
        assert_eq!(f2[1], 126);
        assert_eq!(u16::from_be_bytes([f2[2], f2[3]]), 300);
    }

    #[test]
    fn masked_fragmented_text_round_trips() {
        let mask = [0x37, 0xFA, 0x21, 0x3D];
        let mut p1 = b"Hello, ".to_vec();
        let mut p2 = b"Dex Ultimate!".to_vec();
        unmask_in_place(&mut p1, mask);
        unmask_in_place(&mut p2, mask);

        let mut wire = Vec::new();
        wire.extend_from_slice(&[0x01, 0x80 | p1.len() as u8]);
        wire.extend_from_slice(&mask);
        wire.extend_from_slice(&p1);
        wire.extend_from_slice(&[0x80, 0x80 | p2.len() as u8]);
        wire.extend_from_slice(&mask);
        wire.extend_from_slice(&p2);

        let mut cur = Cursor::new(wire);
        match read_ws_message(&mut cur).unwrap() {
            WsEvent::Text(t) => assert_eq!(t, "Hello, Dex Ultimate!"),
            _ => panic!("expected text event"),
        }
    }

    #[test]
    fn rejects_oversized_frame() {
        let mut wire = vec![0x81, 127];
        wire.extend_from_slice(&((MAX_PAYLOAD as u64) + 1).to_be_bytes());
        let mut cur = Cursor::new(wire);
        assert!(read_ws_message(&mut cur).is_err());
    }
}
