//! Godot binding of `eigenes_auto.rs` (`OwnCarNative`): life JSON in, the usual change answer
//! `{leben, fehler, kosten, …}` out (see `node.rs`).

use godot::prelude::*;

use super::eigenes_auto::{self, Ort};
use super::lesen::lesen;
use super::node::change_with;

#[derive(GodotClass)]
#[class(no_init, base = RefCounted)]
pub struct OwnCarNative;

#[godot_api]
impl OwnCarNative {
    /// The owner standing at (x, z) gets into the parked car.
    #[func]
    fn board(raw: GString, x: f64, z: f64, now: i64) -> GString {
        change_with(&raw, now, |leben, _| {
            eigenes_auto::einsteigen(leben, (x, z)).map(|()| None)
        })
    }

    /// The owner left the car at (x, z) facing `yaw`; (last_x, last_z) is the last accepted
    /// position.
    #[func]
    fn park_at(
        raw: GString,
        x: f64,
        z: f64,
        yaw: f64,
        last_x: f64,
        last_z: f64,
        now: i64,
    ) -> GString {
        change_with(&raw, now, |leben, _| {
            let ort = Ort { x, z, yaw };
            eigenes_auto::abstellen(leben, ort, (last_x, last_z)).map(|()| None)
        })
    }

    /// Makes sure the car stands somewhere; a car that never stood gets (x, z, yaw).
    #[func]
    fn settle_parked(raw: GString, x: f64, z: f64, yaw: f64, now: i64) -> GString {
        change_with(&raw, now, |leben, _| {
            eigenes_auto::sichern(leben, Ort { x, z, yaw });
            Ok(None)
        })
    }

    /// Puts the parked car, which stands in a house, at (x, z, yaw), free of charge.
    #[func]
    fn resettle(raw: GString, x: f64, z: f64, yaw: f64, now: i64) -> GString {
        change_with(&raw, now, |leben, _| {
            eigenes_auto::umsetzen(leben, Ort { x, z, yaw }).map(|()| None)
        })
    }

    /// Tows the car to (x, z, yaw); `cash` may be paid, `kosten` is the price to book.
    #[func]
    fn tow(raw: GString, x: f64, z: f64, yaw: f64, cash: i64, now: i64) -> GString {
        change_with(&raw, now, |leben, extra| {
            extra.kosten = eigenes_auto::abschleppen(leben, Ort { x, z, yaw }, cash)?;
            Ok(None)
        })
    }

    /// Where the tow service looks for a free spot: `[x, z]` of home, else of the player.
    #[func]
    fn tow_reference(raw: GString, x: f64, z: f64, now: i64) -> PackedFloat64Array {
        let v = serde_json::from_str(&raw.to_string()).unwrap_or(serde_json::Value::Null);
        let p = eigenes_auto::ziel_bei(&lesen(&v, now), (x, z));
        PackedFloat64Array::from(&[p.0, p.1][..])
    }

    /// Price of the tow service in CR.
    #[func]
    fn tow_price() -> i64 {
        eigenes_auto::ABSCHLEPP_PREIS
    }
}
