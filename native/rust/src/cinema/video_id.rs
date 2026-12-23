//! The only thing the game ever passes on about a video: a checked YouTube id, never an address.

use std::fmt;

/// Eleven characters of the URL-safe Base64 alphabet, as YouTube uses them.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
pub struct VideoId([u8; 11]);

impl VideoId {
    pub fn parse(text: &str) -> Option<Self> {
        let bytes: [u8; 11] = text.as_bytes().try_into().ok()?;
        let valid = |b: &u8| b.is_ascii_alphanumeric() || matches!(b, b'-' | b'_');
        bytes.iter().all(valid).then_some(Self(bytes))
    }

    /// Id and start time (seconds) of a link as YouTube shares it, or of a bare id.
    pub fn from_link(text: &str) -> Option<(Self, u32)> {
        let text = text.trim();
        if let Some(id) = Self::parse(text) {
            return Some((id, 0));
        }
        let rest = text
            .strip_prefix("https://")
            .or_else(|| text.strip_prefix("http://"))
            .unwrap_or(text);
        let (address, query) = rest.split_once('?').unwrap_or((rest, ""));
        let query = query.split('#').next().unwrap_or_default();
        let (host, path) = address.split_once('/')?;
        let mut parts = path.split(['/', '#']);
        let id = match host.to_ascii_lowercase().as_str() {
            "youtu.be" => parts.next()?,
            "youtube.com" | "www.youtube.com" | "m.youtube.com" | "music.youtube.com" => {
                match parts.next()? {
                    "watch" => value(query, "v")?,
                    "shorts" | "live" | "embed" => parts.next()?,
                    _ => return None,
                }
            }
            _ => return None,
        };
        let start = value(query, "t").or_else(|| value(query, "start"));
        Some((Self::parse(id)?, start.and_then(start_time).unwrap_or(0)))
    }

    pub fn as_str(&self) -> &str {
        std::str::from_utf8(&self.0).unwrap_or_default()
    }
}

fn value<'a>(query: &'a str, key: &str) -> Option<&'a str> {
    let mut pairs = query.split('&').filter_map(|pair| pair.split_once('='));
    pairs.find(|(k, _)| *k == key).map(|(_, v)| v)
}

/// `90`, `90s` or `1h2m3s`.
fn start_time(text: &str) -> Option<u32> {
    let (mut total, mut number) = (0u32, 0u32);
    for c in text.chars() {
        let unit = match c {
            '0'..='9' => {
                number = number.checked_mul(10)?.checked_add(c.to_digit(10)?)?;
                continue;
            }
            'h' => 3600,
            'm' => 60,
            's' => 1,
            _ => return None,
        };
        total = total.checked_add(number.checked_mul(unit)?)?;
        number = 0;
    }
    total.checked_add(number)
}

impl fmt::Display for VideoId {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.write_str(self.as_str())
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn accepts_only_plain_ids() {
        assert_eq!(
            VideoId::parse("aqz-KE-bpKQ").unwrap().to_string(),
            "aqz-KE-bpKQ"
        );
        for bad in [
            "",
            "aqz-KE-bpK",
            "aqz-KE-bpKQQ",
            "aqz-KE-bp\"Q",
            "aqz KE-bpKQ",
            "https://a.b",
            "äqz-KE-bpK",
        ] {
            assert_eq!(VideoId::parse(bad), None, "{bad}");
        }
    }

    #[test]
    fn shared_links_give_id_and_start() {
        for (link, start) in [
            ("https://youtu.be/aqz-KE-bpKQ?si=abc&t=90", 90),
            (
                "https://www.youtube.com/watch?app=desktop&v=aqz-KE-bpKQ&t=1h2m3s",
                3723,
            ),
            ("http://m.youtube.com/watch?v=aqz-KE-bpKQ#x", 0),
            ("https://youtube.com/shorts/aqz-KE-bpKQ?feature=share", 0),
            ("https://www.youtube.com/live/aqz-KE-bpKQ?t=x", 0),
            (" aqz-KE-bpKQ ", 0),
        ] {
            let id = VideoId::parse("aqz-KE-bpKQ").unwrap();
            assert_eq!(VideoId::from_link(link), Some((id, start)), "{link}");
        }
    }

    #[test]
    fn other_links_are_refused() {
        for link in [
            "https://example.com/watch?v=aqz-KE-bpKQ",
            "https://youtube.com.example.com/watch?v=aqz-KE-bpKQ",
            "https://youtube.com@example.com/watch?v=aqz-KE-bpKQ",
            "file:///watch?v=aqz-KE-bpKQ",
            "https://www.youtube.com/playlist?list=PL1",
            "https://youtu.be/",
            "",
        ] {
            assert_eq!(VideoId::from_link(link), None, "{link}");
        }
    }
}
