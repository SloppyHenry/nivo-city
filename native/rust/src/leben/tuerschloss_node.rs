//! Godot binding of the door locks (`tuerschloss.rs`): JSON text in, JSON text out.

use godot::prelude::*;
use serde::Serialize;
use serde::de::DeserializeOwned;
use serde_json::json;

use super::tuerschloss::{self as t, Tueren};
use crate::interior::wohnung;

fn tueren(raw: &GString) -> Tueren {
    t::lesen(&lesen(raw))
}

fn lesen<T: DeserializeOwned + Default>(raw: &GString) -> T {
    serde_json::from_str(&raw.to_string()).unwrap_or_default()
}

fn encode(v: &impl Serialize) -> GString {
    GString::from(&json!(v).to_string())
}

#[derive(GodotClass)]
#[class(no_init, base = RefCounted)]
pub struct DoorLockNative;

#[godot_api]
impl DoorLockNative {
    /// The stored doors without what has shut again by `now`.
    #[func]
    fn sanitize(doors: GString, now: i64) -> GString {
        let mut tueren = tueren(&doors);
        t::aufraeumen(&mut tueren, now);
        encode(&tueren)
    }

    /// Whether door `address` is open for the player of `question` (`Frage`):
    /// `{offen, grund, bis}`; `{}` if there is no such door.
    #[func]
    fn verdict(doors: GString, address: GString, question: GString) -> GString {
        match wohnung::adresse(&address.to_string()) {
            Some(a) => encode(&t::urteil(&tueren(&doors), &a, &lesen(&question))),
            None => GString::from("{}"),
        }
    }

    /// The locked doors of the house of `question`: `{zu: [address], bis}`.
    #[func]
    fn locked(doors: GString, question: GString) -> GString {
        encode(&t::verschlossen(&tueren(&doors), &lesen(&question)))
    }

    /// Whether the ids `a` and `b` name one house, by its middle or by its origin.
    #[func]
    fn same_house(a: GString, b: GString) -> bool {
        super::umzug::gleiches_haus(&a.to_string(), &b.to_string())
    }

    /// The doors after `address` was opened until `until`, for `player` or ("") for everybody
    /// with a broken lock; "" if that is not possible.
    #[func]
    fn open(doors: GString, address: GString, player: GString, now: i64, until: i64) -> GString {
        let mut tueren = tueren(&doors);
        let (adresse, spieler) = (address.to_string(), player.to_string());
        if t::oeffnen(&mut tueren, &adresse, &spieler, now, until) {
            encode(&tueren)
        } else {
            GString::new()
        }
    }
}
