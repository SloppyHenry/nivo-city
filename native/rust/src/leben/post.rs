//! Messages between players and from NPCs, stored per player (section `post`). Each side keeps
//! its own copy; the oldest messages fall out.

use std::collections::BTreeMap;

use serde::{Deserialize, Serialize};
use serde_json::Value;

/// Small enough that a whole box fits into one frame to the app (256 KiB).
pub const MAX_NACHRICHTEN: usize = 100;
pub const MAX_TEXT: usize = 300;
/// A player writes at most this many messages per [`FENSTER`] seconds.
pub const JE_FENSTER: usize = 10;
pub const FENSTER: i64 = 60;

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct Nachricht {
    /// Rising per player.
    pub id: f64,
    /// The other side of the conversation.
    pub mit: String,
    /// Who wrote it: the owner of the box or `mit`.
    pub von: String,
    pub text: String,
    /// Unix seconds.
    pub zeit: f64,
}

#[derive(Clone, Debug, Default, PartialEq, Serialize)]
pub struct Post {
    pub nachrichten: Vec<Nachricht>,
    /// Conversation → highest id read.
    pub gelesen: BTreeMap<String, f64>,
}

/// The text without control characters; `None` if nothing is left or it is too long.
pub fn sauber(text: &str) -> Option<String> {
    let t: String = text
        .chars()
        .filter(|c| !c.is_control() || *c == '\n')
        .collect();
    let t = t.trim();
    (!t.is_empty() && t.chars().count() <= MAX_TEXT).then(|| t.to_string())
}

/// A stored section; broken entries are dropped.
pub fn lesen(v: &Value) -> Post {
    let mut out = Post::default();
    for item in v["nachrichten"].as_array().into_iter().flatten() {
        if let Ok(mut n) = serde_json::from_value::<Nachricht>(item.clone())
            && let Some(text) = sauber(&n.text)
        {
            n.text = text;
            out.nachrichten.push(n);
        }
    }
    let zuviel = out.nachrichten.len().saturating_sub(MAX_NACHRICHTEN);
    out.nachrichten.drain(..zuviel);
    for (mit, id) in v["gelesen"].as_object().into_iter().flatten() {
        if let Some(id) = id.as_f64() {
            out.gelesen.insert(mit.clone(), id);
        }
    }
    out
}

/// true if `ich` has written too much lately.
pub fn zu_schnell(post: &Post, ich: &str, jetzt: i64) -> bool {
    let juengst = post
        .nachrichten
        .iter()
        .filter(|n| n.von == ich && jetzt - (n.zeit as i64) < FENSTER);
    juengst.count() >= JE_FENSTER
}

/// Stores a message of the conversation with `mit`.
pub fn ablegen(post: &mut Post, mit: &str, von: &str, text: &str, jetzt: i64) -> Nachricht {
    let id = post.nachrichten.last().map_or(0.0, |n| n.id) + 1.0;
    let n = Nachricht {
        id,
        mit: mit.into(),
        von: von.into(),
        text: text.into(),
        zeit: jetzt as f64,
    };
    // Own messages are read.
    if von != mit {
        post.gelesen.insert(mit.into(), id);
    }
    post.nachrichten.push(n.clone());
    if post.nachrichten.len() > MAX_NACHRICHTEN {
        post.nachrichten.remove(0);
    }
    n
}

/// Marks the conversation with `mit` as read.
pub fn gelesen(post: &mut Post, mit: &str) {
    if let Some(n) = post.nachrichten.iter().rev().find(|n| n.mit == mit) {
        post.gelesen.insert(mit.into(), n.id);
    }
    let da: Vec<&str> = post.nachrichten.iter().map(|n| n.mit.as_str()).collect();
    post.gelesen.retain(|m, _| da.contains(&m.as_str()));
}

#[cfg(test)]
mod tests {
    use serde_json::json;

    use super::*;

    #[test]
    fn text_is_cleaned_and_limited() {
        assert_eq!(sauber("  hi\u{7}\t "), Some("hi".into()));
        assert_eq!(sauber("   "), None);
        assert_eq!(sauber(&"x".repeat(MAX_TEXT + 1)), None);
    }

    #[test]
    fn own_messages_are_read_and_the_box_is_capped() {
        let mut p = Post::default();
        ablegen(&mut p, "ben", "ben", "hallo", 1);
        assert!(!p.gelesen.contains_key("ben"));
        gelesen(&mut p, "ben");
        assert_eq!(p.gelesen["ben"], 1.0);
        for i in 0..MAX_NACHRICHTEN + 5 {
            ablegen(&mut p, "cem", "anna", "x", i as i64 * 100);
        }
        assert_eq!(p.nachrichten.len(), MAX_NACHRICHTEN);
        assert_eq!(
            p.nachrichten.last().unwrap().id,
            (MAX_NACHRICHTEN + 6) as f64
        );
        assert_eq!(lesen(&serde_json::to_value(&p).unwrap()), p);
        assert!(
            lesen(&json!({"nachrichten": [1, {"id": 1}]}))
                .nachrichten
                .is_empty()
        );
    }

    #[test]
    fn writing_is_rate_limited() {
        let mut p = Post::default();
        for _ in 0..JE_FENSTER {
            assert!(!zu_schnell(&p, "anna", 10));
            ablegen(&mut p, "ben", "anna", "x", 10);
        }
        assert!(zu_schnell(&p, "anna", 10));
        assert!(!zu_schnell(&p, "anna", 10 + FENSTER));
    }
}
