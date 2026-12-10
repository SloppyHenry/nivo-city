//! Godot binding of the app store (`laden.rs`) and the messages (`post.rs`).

use godot::prelude::*;
use serde_json::{Value, json};

use super::lesen::lesen;
use super::{handy, jobs, laden, post};

fn value(raw: &GString) -> Value {
    serde_json::from_str(&raw.to_string()).unwrap_or(Value::Null)
}

fn encode(value: &Value) -> GString {
    GString::from(&value.to_string())
}

#[derive(GodotClass)]
#[class(no_init, base = RefCounted)]
pub struct PhoneAppsNative;

#[godot_api]
impl PhoneAppsNative {
    /// The apps of the store.
    #[func]
    fn catalog() -> GString {
        encode(&json!(*laden::APPS))
    }

    /// The jobs a shift can be started for.
    #[func]
    fn jobs() -> GString {
        encode(&json!(*jobs::JOBS))
    }

    /// `{"leben", "handy", "preis", "fehler"}`; book `preis` before keeping the sections.
    #[func]
    fn change_app(
        life: GString,
        phone: GString,
        app: GString,
        install: bool,
        money: i64,
        now: i64,
    ) -> GString {
        let mut leben = lesen(&value(&life), now);
        let mut geraet = handy::lesen(&value(&phone));
        let id = app.to_string();
        let result = if install {
            laden::installieren(&mut leben, &mut geraet, &id, money)
        } else {
            laden::entfernen(&mut geraet, &id).map(|()| 0)
        };
        let (price, error) = match result {
            Ok(price) => (price, ""),
            Err(error) => (0, error),
        };
        encode(&json!({"leben": leben, "handy": geraet, "preis": price, "fehler": error}))
    }

    /// The validated section `post`.
    #[func]
    fn sanitize_mail(raw: GString) -> GString {
        encode(&json!(post::lesen(&value(&raw))))
    }

    /// Puts a message into both boxes: `{"von", "an", "nachricht_von", "nachricht_an",
    /// "fehler"}`.
    #[func]
    fn send_mail(
        from_box: GString,
        to_box: GString,
        from: GString,
        to: GString,
        text: GString,
        now: i64,
    ) -> GString {
        let mut mine = post::lesen(&value(&from_box));
        let mut theirs = post::lesen(&value(&to_box));
        let (from, to) = (from.to_string(), to.to_string());
        let Some(text) = post::sauber(&text.to_string()) else {
            return encode(&json!({"fehler": "Die Nachricht ist leer oder zu lang"}));
        };
        if post::zu_schnell(&mine, &from, now) {
            return encode(&json!({"fehler": "Nicht so schnell"}));
        }
        let sent = post::ablegen(&mut mine, &to, &from, &text, now);
        let got = post::ablegen(&mut theirs, &from, &from, &text, now);
        encode(&json!({"von": mine, "an": theirs, "nachricht_von": sent,
            "nachricht_an": got, "fehler": ""}))
    }

    /// A message from an NPC or the system: `{"post", "nachricht"}`.
    #[func]
    fn system_mail(raw: GString, from: GString, text: GString, now: i64) -> GString {
        let mut mine = post::lesen(&value(&raw));
        let from = from.to_string();
        let got = post::ablegen(&mut mine, &from, &from, &text.to_string(), now);
        encode(&json!({"post": mine, "nachricht": got}))
    }

    #[func]
    fn mark_read(raw: GString, with: GString) -> GString {
        let mut mine = post::lesen(&value(&raw));
        post::gelesen(&mut mine, &with.to_string());
        encode(&json!(mine))
    }
}
