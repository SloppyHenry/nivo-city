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

    pub fn as_str(&self) -> &str {
        std::str::from_utf8(&self.0).unwrap_or_default()
    }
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
}
