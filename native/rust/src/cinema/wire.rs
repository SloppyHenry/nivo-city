//! What the game and the cinema browser (`native/cinema_browser`) say to each other.
//! Game to browser: one command per line on stdin. Browser to game: binary messages on stdout.

use std::io::{self, Read, Write};

use super::video_id::VideoId;

/// Largest message the game accepts: one 1920x1080 picture and some room.
const MAX_LEN: usize = 1920 * 1080 * 4 + 64;
const MAX_SECONDS: f64 = 48.0 * 3600.0;

#[derive(Clone, Copy, Debug, PartialEq)]
pub enum Command {
    Load(VideoId, f64),
    Play,
    Pause,
    Seek(f64),
    Rate(f64),
    Quit,
}

impl Command {
    pub fn to_line(self) -> String {
        match self {
            Self::Load(id, at) => format!("load {id} {at:.3}\n"),
            Self::Play => "play\n".into(),
            Self::Pause => "pause\n".into(),
            Self::Seek(at) => format!("seek {at:.3}\n"),
            Self::Rate(rate) => format!("rate {rate:.3}\n"),
            Self::Quit => "quit\n".into(),
        }
    }

    pub fn parse(line: &str) -> Option<Self> {
        let mut words = line.split_ascii_whitespace();
        let command = match words.next()? {
            "load" => Self::Load(VideoId::parse(words.next()?)?, seconds(words.next()?)?),
            "play" => Self::Play,
            "pause" => Self::Pause,
            "seek" => Self::Seek(seconds(words.next()?)?),
            "rate" => Self::Rate(number(words.next()?).filter(|r| (0.25..=2.0).contains(r))?),
            "quit" => Self::Quit,
            _ => return None,
        };
        words.next().is_none().then_some(command)
    }
}

fn number(text: &str) -> Option<f64> {
    text.parse().ok().filter(|n: &f64| n.is_finite())
}

fn seconds(text: &str) -> Option<f64> {
    number(text).filter(|n| (0.0..=MAX_SECONDS).contains(n))
}

#[derive(Clone, Debug, PartialEq)]
pub enum Message {
    /// Width, height and RGBA pixels.
    Picture(u16, u16, Vec<u8>),
    /// Sample rate and interleaved stereo samples (32-bit float, little endian).
    Sound(u32, Vec<u8>),
    /// JSON from the player page or the browser.
    Event(String),
}

impl Message {
    pub fn write(&self, out: &mut impl Write) -> io::Result<()> {
        match self {
            Self::Picture(w, h, pixels) => {
                header(out, 1, 4 + pixels.len())?;
                out.write_all(&w.to_le_bytes())?;
                out.write_all(&h.to_le_bytes())?;
                out.write_all(pixels)?;
            }
            Self::Sound(rate, samples) => {
                header(out, 2, 4 + samples.len())?;
                out.write_all(&rate.to_le_bytes())?;
                out.write_all(samples)?;
            }
            Self::Event(json) => {
                header(out, 3, json.len())?;
                out.write_all(json.as_bytes())?;
            }
        }
        out.flush()
    }

    pub fn read(input: &mut impl Read) -> io::Result<Self> {
        let mut head = [0u8; 5];
        input.read_exact(&mut head)?;
        let len = u32::from_le_bytes([head[1], head[2], head[3], head[4]]) as usize;
        let numbers = if head[0] == 3 { 0 } else { 4 };
        if len > MAX_LEN || len < numbers {
            return Err(invalid("length"));
        }
        let mut n = [0u8; 4];
        input.read_exact(&mut n[..numbers])?;
        let mut body = vec![0u8; len - numbers];
        input.read_exact(&mut body)?;
        Self::from_parts(head[0], n, body)
    }

    fn from_parts(kind: u8, n: [u8; 4], body: Vec<u8>) -> io::Result<Self> {
        match kind {
            1 => {
                let (w, h) = (
                    u16::from_le_bytes([n[0], n[1]]),
                    u16::from_le_bytes([n[2], n[3]]),
                );
                if body.is_empty() || body.len() != usize::from(w) * usize::from(h) * 4 {
                    return Err(invalid("picture size"));
                }
                Ok(Self::Picture(w, h, body))
            }
            2 if body.len().is_multiple_of(8) => Ok(Self::Sound(u32::from_le_bytes(n), body)),
            3 => String::from_utf8(body)
                .map(Self::Event)
                .map_err(|_| invalid("event text")),
            _ => Err(invalid("kind")),
        }
    }
}

fn header(out: &mut impl Write, kind: u8, len: usize) -> io::Result<()> {
    let len = u32::try_from(len).map_err(|_| invalid("length"))?;
    out.write_all(&[kind])?;
    out.write_all(&len.to_le_bytes())
}

fn invalid(what: &str) -> io::Error {
    io::Error::new(
        io::ErrorKind::InvalidData,
        format!("cinema browser: invalid {what}"),
    )
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn commands_survive_the_line_format() {
        let id = VideoId::parse("aqz-KE-bpKQ").unwrap();
        for c in [
            Command::Load(id, 12.5),
            Command::Play,
            Command::Pause,
            Command::Seek(3.25),
            Command::Rate(1.05),
            Command::Quit,
        ] {
            assert_eq!(Command::parse(&c.to_line()), Some(c));
        }
    }

    #[test]
    fn bad_commands_are_refused() {
        for bad in [
            "",
            "open file:///etc/hosts",
            "load aqz-KE-bpKQ",
            "load x 1",
            "seek -1",
            "seek NaN",
            "rate 9",
            "play now",
        ] {
            assert_eq!(Command::parse(bad), None, "{bad}");
        }
    }

    #[test]
    fn messages_survive_the_pipe() {
        let all = [
            Message::Picture(2, 1, vec![1; 8]),
            Message::Sound(48000, vec![0; 16]),
            Message::Event("{}".into()),
        ];
        let mut pipe = Vec::new();
        all.iter().for_each(|m| m.write(&mut pipe).unwrap());
        let mut input = pipe.as_slice();
        all.iter()
            .for_each(|m| assert_eq!(&Message::read(&mut input).unwrap(), m));
        assert!(Message::read(&mut input).is_err());
    }

    #[test]
    fn broken_messages_are_errors() {
        assert!(Message::read(&mut [1u8, 255, 255, 255, 255].as_slice()).is_err());
        assert!(Message::read(&mut [1u8, 8, 0, 0, 0, 9, 0, 9, 0, 1, 1, 1, 1].as_slice()).is_err());
        assert!(Message::read(&mut [2u8, 1, 0, 0, 0, 0].as_slice()).is_err());
    }
}
