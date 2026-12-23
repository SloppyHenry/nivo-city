//! Godot side of the desks: rules for the server, and what lamps and loudspeakers follow.

use godot::prelude::*;
use serde_json::{Value, json};

use super::console::{Console, Moment, reach};

#[derive(GodotClass)]
#[class(no_init, base = Object)]
pub struct ConsoleNative {}

fn read(raw: &GString) -> Console {
    let mut c: Console = serde_json::from_str(&raw.to_string()).unwrap_or_default();
    c.licht = c.licht.limited();
    c.ton = c.ton.limited();
    c
}

#[godot_api]
impl ConsoleNative {
    /// 1 = light, 2 = sound, 3 = both, 0 = no desk.
    #[func]
    fn reach(art: GString) -> i64 {
        let r = reach(&art.to_string());
        i64::from(r.light) + 2 * i64::from(r.sound)
    }

    /// `{pult, fehler}`: `wish` applied to the desk `raw` at a place of kind `art`, at server
    /// time `now_ms` while `title` is at `pos_ms`.
    #[func]
    fn change(
        raw: GString,
        wish: GString,
        art: GString,
        now_ms: i64,
        title: GString,
        pos_ms: i64,
    ) -> GString {
        let mut c = read(&raw);
        let wish: Value = serde_json::from_str(&wish.to_string()).unwrap_or_default();
        let titel = title.to_string();
        let moment = Moment {
            now_ms,
            titel: &titel,
            pos_ms,
        };
        let why = c.change(&wish, reach(&art.to_string()), &moment);
        let out = json!({"pult": c, "fehler": why.err().unwrap_or("")});
        GString::from(&out.to_string())
    }

    /// The light part of the desk `raw` at `now_ms`, for `LightShowNative.set_desk`.
    #[func]
    fn light(raw: GString, now_ms: i64) -> GString {
        let desk = read(&raw).light_at(now_ms);
        GString::from(&serde_json::to_string(&desk).unwrap_or_default())
    }
}
