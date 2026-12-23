//! Ground between the streets for GDScript (`CityGround`, `GrassField`): what every block is
//! paved with ([`plan`]) and where grass grows ([`tufts`]).

pub mod plan;
pub mod press;
#[cfg(test)]
mod tests;
pub mod tufts;

use crate::plan_geo::P;
use godot::prelude::*;
use plan::Ring;
use press::{Body, Press};
use tufts::Field;

/// Floats per tuft in a `MultiMesh` buffer (3 × 4 transform).
const ROW: usize = 12;
/// Tufts sit this deep in the ground (m).
const SINK: f32 = 0.02;

fn poly(v: &PackedVector2Array) -> Vec<P> {
    v.as_slice().iter().map(|q| [q.x, q.y]).collect()
}

fn pt(v: Vector2) -> P {
    [v.x, v.y]
}

/// Grass of one map; the static part plans the ground of the blocks.
#[derive(GodotClass)]
#[class(init, base = RefCounted)]
pub struct CityGroundNative {
    field: Field,
    press: Press,
}

#[godot_api]
impl CityGroundNative {
    /// Ground of the blocks: {"base", "around": bytes, "reach": floats, "home": block per
    /// house, −1 = open country}.
    #[func]
    fn plan(
        blocks: Array<PackedVector2Array>,
        districts: PackedStringArray,
        houses: Array<PackedVector2Array>,
    ) -> VarDictionary {
        let rings: Vec<Ring> = blocks.iter_shared().map(|b| Ring::new(poly(&b))).collect();
        let names: Vec<String> = districts.as_slice().iter().map(|s| s.to_string()).collect();
        let feet: Vec<Vec<P>> = houses.iter_shared().map(|h| poly(&h)).collect();
        let (grounds, homes) = plan::plan(&rings, &names, &feet);
        let mut d = VarDictionary::new();
        let base: Vec<u8> = grounds.iter().map(|g| g.base).collect();
        let around: Vec<u8> = grounds.iter().map(|g| g.around).collect();
        let reach: Vec<f32> = grounds.iter().map(|g| g.reach).collect();
        let home: Vec<i32> = homes.iter().map(|h| h.map_or(-1, |i| i as i32)).collect();
        d.set("base", &PackedByteArray::from(base));
        d.set("around", &PackedByteArray::from(around));
        d.set("reach", &PackedFloat32Array::from(reach));
        d.set("home", &PackedInt32Array::from(home));
        d
    }

    /// Triangles (three points each) cut along a grid of `step` m.
    #[func]
    fn split(tris: PackedVector2Array, step: f32) -> PackedVector2Array {
        let parts = plan::split(&poly(&tris), step);
        parts.iter().map(|p| Vector2::new(p[0], p[1])).collect()
    }

    /// Block with its ground (see `plan.rs`).
    #[func]
    fn add_block(&mut self, ring: PackedVector2Array, ground: u8) {
        self.field.add_block(poly(&ring), ground);
    }

    /// Outline of a whole street network.
    #[func]
    fn add_city(&mut self, ring: PackedVector2Array) {
        self.field.add_city(poly(&ring));
    }

    /// Area drawn in the map: green or bare.
    #[func]
    fn add_drawn(&mut self, area: PackedVector2Array, green: bool) {
        self.field.add_drawn(poly(&area), green);
    }

    /// Streets and paths: five floats each (a.x, a.z, b.x, b.z, half width).
    #[func]
    fn add_lines(&mut self, bands: PackedFloat32Array) {
        for b in bands.as_slice().as_chunks::<5>().0 {
            self.field.add_line([b[0], b[1]], [b[2], b[3]], b[4]);
        }
    }

    /// Houses and paving.
    #[func]
    fn add_polys(&mut self, list: Array<PackedVector2Array>) {
        for p in list.iter_shared() {
            self.field.add_poly(poly(&p));
        }
    }

    /// Green strip in a street, `lift` m above the ground.
    #[func]
    fn add_strip(&mut self, a: Vector2, b: Vector2, half: f32, lift: f32) {
        self.field.add_strip(pt(a), pt(b), half, lift);
    }

    /// 0 = no grass, 1 = lawn, 2 = meadow.
    #[func]
    fn grass_at(&self, at: Vector2) -> i32 {
        match self.field.grass_at(pt(at)) {
            None => 0,
            Some((tufts::Grass::Lawn, _)) => 1,
            Some((tufts::Grass::Meadow, _)) => 2,
        }
    }

    /// Edge of the map of [`Self::pressed`] in cells and in metres.
    #[func]
    fn press_size() -> Vector2 {
        Vector2::new(press::N as f32, press::N as f32 * press::CELL)
    }

    /// `bodies` (x, z, forwards x and z, half width, half length) press the grass for `dt` s.
    /// The map as RGBA8, see [`Press::picture`]; empty = as before.
    #[func]
    fn pressed(&mut self, dt: f32, center: Vector2, bodies: PackedFloat32Array) -> PackedByteArray {
        let (rows, _) = bodies.as_slice().as_chunks::<6>();
        let list: Vec<Body> = rows
            .iter()
            .map(|b| Body {
                at: [b[0], b[1]],
                ahead: [b[2], b[3]],
                half: [b[4], b[5]],
            })
            .collect();
        if self.press.step(dt, pt(center), &list) {
            PackedByteArray::from(self.press.picture())
        } else {
            PackedByteArray::new()
        }
    }

    /// The `MultiMesh` rows of [`Self::tufts`] within `inner` m of `center`, or all others.
    #[func]
    fn part(
        rows: PackedFloat32Array,
        center: Vector2,
        inner: f32,
        near: bool,
    ) -> PackedFloat32Array {
        let (rows, _) = rows.as_slice().as_chunks::<ROW>();
        let mut out = Vec::with_capacity(rows.len() * ROW);
        for r in rows {
            if ((r[3] - center.x).hypot(r[11] - center.y) <= inner) == near {
                out.extend(r);
            }
        }
        PackedFloat32Array::from(out)
    }

    /// Tufts within `radius` as `MultiMesh` rows (12 floats, heights above the ground).
    #[func]
    fn tufts(&self, center: Vector2, radius: f32, max: i32) -> PackedFloat32Array {
        let list = self.field.tufts(pt(center), radius, max.max(0) as usize);
        let mut out = Vec::with_capacity(list.len() * ROW);
        for t in &list {
            let (s, c) = t.yaw.sin_cos();
            let y = t.lift - SINK;
            out.extend([c * t.wide, 0.0, s * t.wide, t.at[0]]);
            out.extend([0.0, t.tall, 0.0, y]);
            out.extend([-s * t.wide, 0.0, c * t.wide, t.at[1]]);
        }
        PackedFloat32Array::from(out)
    }
}
