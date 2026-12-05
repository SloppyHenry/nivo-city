//! Abstand jedes KI-Autos zum nächsten Fahrzeug vor ihm (Gegenstück zu
//! `CarGaps.all` in `src/world/vehicles/car_gaps.gd`, Regel aus
//! `VehicleDriver.gap_to`). Der Server rechnet das für alle Autos je Frame.

use godot::prelude::*;

/// Statische Schnittstelle für GDScript (`ClassDB.class_call_static`).
#[derive(GodotClass)]
#[class(no_init, base = RefCounted)]
pub struct CarGapsNative;

#[godot_api]
impl CarGapsNative {
    /// Je Auto `i` (Lage `pos[i]`, Blick `head[i]`) die freie Lücke zum nächsten
    /// anderen Auto oder Hindernis aus `extra` vor ihm; INF ohne.
    #[func]
    fn gaps(
        pos: PackedVector2Array,
        head: PackedVector2Array,
        extra: PackedVector2Array,
        range: f32,
        width: f32,
        length: f32,
    ) -> PackedFloat32Array {
        let (pos, head, extra) = (pos.as_slice(), head.as_slice(), extra.as_slice());
        let mut out = PackedFloat32Array::new();
        for i in 0..pos.len().min(head.len()) {
            let others = pos
                .iter()
                .enumerate()
                .filter(|(j, _)| *j != i)
                .map(|(_, p)| p);
            let best = others
                .chain(extra.iter())
                .map(|o| gap(pos[i], head[i], *o, range, width, length))
                .fold(f32::INFINITY, f32::min);
            out.push(best);
        }
        out
    }
}

pub(crate) fn gap(
    me: Vector2,
    h: Vector2,
    other: Vector2,
    range: f32,
    width: f32,
    length: f32,
) -> f32 {
    let rel = other - me;
    let ahead = rel.x * h.x + rel.y * h.y;
    let side = (rel.x * -h.y + rel.y * h.x).abs();
    if ahead <= 0.0 || ahead > range || side > width {
        return f32::INFINITY;
    }
    ahead - length
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn gap_follows_driver_rule() {
        let h = Vector2::new(0.0, 1.0);
        let me = Vector2::ZERO;
        assert_eq!(gap(me, h, Vector2::new(0.0, 10.0), 30.0, 2.0, 4.5), 5.5);
        assert!(gap(me, h, Vector2::new(0.0, -3.0), 30.0, 2.0, 4.5).is_infinite());
        assert!(gap(me, h, Vector2::new(3.0, 5.0), 30.0, 2.0, 4.5).is_infinite());
        assert!(gap(me, h, Vector2::new(0.0, 40.0), 30.0, 2.0, 4.5).is_infinite());
    }
}
