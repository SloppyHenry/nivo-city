//! Godot side of the house placement rules ([`rules`]), called by `BuildingSnap`
//! (`src/world/city/building_snap.gd`).

pub mod rules;
#[cfg(test)]
mod tests;

use crate::plan_geo::P;
use godot::prelude::*;
use rules::{Band, Place};

/// Static interface for GDScript. `bands`: five floats per street section (a.x, a.z, b.x,
/// b.z, half width with sidewalk). `rect`: footprint in local xz.
#[derive(GodotClass)]
#[class(no_init, base = RefCounted)]
pub struct HouseSnapNative;

fn p(v: Vector2) -> P {
    [v.x, v.y]
}

fn r(v: Rect2) -> [f32; 4] {
    [v.position.x, v.position.y, v.size.x, v.size.y]
}

fn poly(v: &PackedVector2Array) -> Vec<P> {
    v.as_slice().iter().map(|q| p(*q)).collect()
}

fn list(bands: &PackedFloat32Array) -> Vec<Band> {
    let (rows, _) = bands.as_slice().as_chunks::<5>();
    rows.iter()
        .map(|b| Band {
            a: [b[0], b[1]],
            b: [b[2], b[3]],
            half: b[4],
        })
        .collect()
}

fn dict(s: &Place) -> VarDictionary {
    let mut d = VarDictionary::new();
    d.set("pos", Vector2::new(s.pos[0], s.pos[1]));
    d.set("rot", s.rot);
    d.set("snapped", s.snapped);
    if s.corner {
        d.set("corner", true);
    }
    d
}

#[godot_api]
impl HouseSnapNative {
    /// Nearest section: [index, foot x, foot z, distance]; empty without sections.
    #[func]
    fn nearest(at: Vector2, bands: PackedFloat32Array) -> PackedFloat32Array {
        match rules::nearest(p(at), &list(&bands)) {
            Some((i, f, d)) => PackedFloat32Array::from([i as f32, f[0], f[1], d].as_slice()),
            None => PackedFloat32Array::new(),
        }
    }

    /// Placement {"pos", "rot", "snapped"} for the pointer at `at`.
    #[func]
    fn snap(at: Vector2, rect: Rect2, bands: PackedFloat32Array) -> VarDictionary {
        dict(&rules::snap(p(at), r(rect), &list(&bands)))
    }

    /// Placement at distance `t` along the section a-b, on the side of `side`.
    #[func]
    fn front_at(
        a: Vector2,
        b: Vector2,
        half: f32,
        t: f32,
        side: Vector2,
        rect: Rect2,
    ) -> VarDictionary {
        let band = Band {
            a: p(a),
            b: p(b),
            half,
        };
        dict(&rules::front_at(&band, t, p(side), r(rect)))
    }

    /// Like `snap`, but looks for a free spot; adds "free" and "corner" (if it is one).
    #[func]
    fn snap_free(
        at: Vector2,
        rect: Rect2,
        bands: PackedFloat32Array,
        taken: Array<PackedVector2Array>,
        turn: f32,
    ) -> VarDictionary {
        let t: Vec<Vec<P>> = taken.iter_shared().map(|q| poly(&q)).collect();
        let s = rules::snap_free(p(at), r(rect), &list(&bands), &t, turn);
        let mut d = dict(&s);
        d.set("free", s.free);
        d
    }

    /// `at` or the nearest place within `reach` m where `rect` turned by `rot` degrees stands
    /// clear of streets and of `taken`; empty if there is none.
    #[func]
    fn free_spot(
        at: Vector2,
        rot: f32,
        rect: Rect2,
        bands: PackedFloat32Array,
        taken: Array<PackedVector2Array>,
        reach: f32,
    ) -> PackedVector2Array {
        let t: Vec<Vec<P>> = taken.iter_shared().map(|q| poly(&q)).collect();
        rules::free_spot(p(at), rot, r(rect), &list(&bands), &t, reach)
            .map(|s| Vector2::new(s[0], s[1]))
            .into_iter()
            .collect()
    }

    /// true if the polygon reaches into a street band.
    #[func]
    fn collides(foot: PackedVector2Array, bands: PackedFloat32Array) -> bool {
        rules::collides(&poly(&foot), &list(&bands))
    }
}
