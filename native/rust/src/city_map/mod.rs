//! Drawing data of the city map (big map, minimap, taxi map): streets, tracks, houses and green
//! as one triangle mesh ([`strokes`], [`fill`]), the water as distance to the shore ([`shore`])
//! and the straight stretches that carry street names ([`names`]). GDScript only draws it.

pub mod fill;
pub mod houses;
pub mod names;
pub mod shore;
pub mod signs;
pub mod strokes;
#[cfg(test)]
mod tests;

use crate::plan_geo::P;
use godot::prelude::*;
use strokes::{Mesh, Pen};

fn poly(v: &PackedVector2Array) -> Vec<P> {
    v.as_slice().iter().map(|q| [q.x, q.y]).collect()
}

/// Collects shapes in drawing order; the last lies on top.
#[derive(GodotClass)]
#[class(init, base = RefCounted)]
pub struct CityMapNative {
    mesh: Mesh,
}

#[godot_api]
impl CityMapNative {
    /// Lines `half` m to each side, at least `min_px` pixels; shown from `from_ppm` pixels per
    /// metre on. `dash` > 0: pieces of that length (m) with gaps as long.
    /// `round` closes the ends of whole lines with half circles.
    #[func]
    #[allow(clippy::too_many_arguments)]
    fn lines(
        &mut self,
        lines: Array<PackedVector2Array>,
        half: f32,
        min_px: f32,
        from_ppm: f32,
        dash: f32,
        round: bool,
        color: Color,
    ) {
        let pen = Pen {
            half,
            min_px,
            from_ppm,
            color: [color.r, color.g, color.b, color.a],
        };
        for l in lines.iter_shared() {
            for part in strokes::dashes(&poly(&l), dash) {
                self.mesh.line(&part, &pen, round && dash <= 0.0);
            }
        }
    }

    /// Houses from north to south with their heights (m) and colours; `rim` around the roofs.
    /// `relief`: with fronts and lit windows that never cover `streets` (`halves` m wide each side).
    #[func]
    #[allow(clippy::too_many_arguments)]
    fn houses(
        &mut self,
        feet: Array<PackedVector2Array>,
        heights: PackedFloat32Array,
        colors: PackedColorArray,
        rim: Color,
        rim_from: f32,
        streets: Array<PackedVector2Array>,
        halves: PackedFloat32Array,
        relief: bool,
    ) {
        let mut grid = houses::Streets::default();
        for (l, half) in streets.iter_shared().zip(halves.as_slice()) {
            grid.add(&poly(&l), *half);
        }
        let list = feet
            .iter_shared()
            .zip(heights.as_slice())
            .zip(colors.as_slice())
            .map(|((p, high), c)| houses::House {
                ring: poly(&p),
                high: *high,
                color: [c.r, c.g, c.b, c.a],
            })
            .collect();
        let look = houses::Look {
            rim: [rim.r, rim.g, rim.b, rim.a],
            rim_from,
            relief,
        };
        houses::all(&mut self.mesh, list, &grid, &look);
    }

    /// Filled polygons, one colour each (a single colour counts for all).
    #[func]
    fn areas(&mut self, polys: Array<PackedVector2Array>, colors: PackedColorArray, from_ppm: f32) {
        for (i, p) in polys.iter_shared().enumerate() {
            let Some(c) = colors.get(i.min(colors.len().saturating_sub(1))) else {
                return;
            };
            self.mesh.area(&poly(&p), [c.r, c.g, c.b, c.a], from_ppm);
        }
    }

    /// Round dots (trees): `radii` in m.
    #[func]
    fn dots(&mut self, at: PackedVector2Array, radii: PackedFloat32Array, from: f32, c: Color) {
        for (p, r) in at.as_slice().iter().zip(radii.as_slice()) {
            self.mesh.dot([p.x, p.y], *r, from, [c.r, c.g, c.b, c.a]);
        }
    }

    /// The mesh so far, and starts a new one: {"punkte", "rand" (offset in m at full width),
    /// "farben", "mass" (4 floats: least width as a factor · pixels, first scale, shift of
    /// grown houses in m, 1 = only on grown houses), "index"}.
    #[func]
    fn take(&mut self) -> VarDictionary {
        let m = std::mem::take(&mut self.mesh);
        let v2 = |v: &[P]| -> PackedVector2Array {
            v.iter().map(|p| Vector2::new(p[0], p[1])).collect()
        };
        let mut d = VarDictionary::new();
        d.set("punkte", &v2(&m.points));
        d.set("rand", &v2(&m.edge));
        let colors: PackedColorArray = m
            .colors
            .iter()
            .map(|c| Color::from_rgba(c[0], c[1], c[2], c[3]))
            .collect();
        d.set("farben", &colors);
        d.set("mass", &PackedFloat32Array::from(m.scale));
        d.set("index", &PackedInt32Array::from(m.index));
        d
    }

    /// Distance to the shore for a water mask (1 = water), one byte per cell: 128 = shore,
    /// above = water, below = land, `reach` m either way fill the range.
    #[func]
    fn shore(
        mask: PackedByteArray,
        cols: i32,
        rows: i32,
        cell: f32,
        reach: f32,
    ) -> PackedByteArray {
        let (c, r) = (cols.max(0) as usize, rows.max(0) as usize);
        PackedByteArray::from(shore::distance(mask.as_slice(), c, r, cell, reach))
    }

    /// Straight stretches of lines for names along them: 5 floats each (line, x0, z0, x1, z1).
    #[func]
    fn straights(lines: Array<PackedVector2Array>, least: f32) -> PackedFloat32Array {
        let all: Vec<Vec<P>> = lines.iter_shared().map(|l| poly(&l)).collect();
        PackedFloat32Array::from(names::straights(&all, least))
    }

    /// Line each sign belongs to, see [`signs::beside`]; four floats per sign: x, z and the
    /// direction of its plate.
    #[func]
    fn beside(lines: Array<PackedVector2Array>, signs: PackedFloat32Array) -> PackedInt32Array {
        let lines: Vec<Vec<P>> = lines.iter_shared().map(|l| poly(&l)).collect();
        PackedInt32Array::from(signs::beside(&lines, signs.as_slice().as_chunks::<4>().0))
    }
}
