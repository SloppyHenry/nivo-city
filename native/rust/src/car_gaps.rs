//! Distance from each AI car to the next vehicle ahead of it (counterpart of
//! `CarGaps.all` in `src/world/vehicles/car_gaps.gd`, rule from
//! `VehicleDriver.gap_to`). The server computes this for all cars every frame.

use godot::prelude::*;

/// Static interface for GDScript (`ClassDB.class_call_static`).
#[derive(GodotClass)]
#[class(no_init, base = RefCounted)]
pub struct CarGapsNative;

#[godot_api]
impl CarGapsNative {
    /// For each car `i` (position `pos[i]`, heading `head[i]`) the free gap to the next
    /// other car or obstacle from `extra` ahead of it; INF if none.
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
