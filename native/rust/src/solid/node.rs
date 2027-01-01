//! `SolidGridNative` ([`Solids`] for GDScript) and `SolidShapeNative` ([`slice`]).

use godot::prelude::*;

use super::grid::{Bump, CAR_HALF, Figure, Solid, Solids, V2};
use super::ground_plan::ground_plan;
use super::shapes::{Piece, slice};

fn v2(v: Vector2) -> V2 {
    [v.x, v.y]
}

fn cars(poses: &PackedVector3Array) -> Vec<Solid> {
    poses
        .as_slice()
        .iter()
        .map(|p| Solid::car([p.x, p.y], p.z))
        .collect()
}

#[derive(GodotClass)]
#[class(init, base = RefCounted)]
pub struct SolidGridNative {
    solids: Solids,
    /// From this thing on come walls of car parks: no points for the people of the city.
    decks_from: Option<usize>,
    /// Lowered booms: only cars run into them.
    booms: Solids,
}

impl SolidGridNative {
    pub(crate) fn solids(&self) -> &Solids {
        &self.solids
    }

    fn figure(radii: Vector2) -> Figure {
        Figure {
            wall: radii.x,
            thing: radii.y,
        }
    }
}

#[godot_api]
impl SolidGridNative {
    /// Adds a model outline (`pieces`: x, z, half x, half z each, a circle has half z 0) once
    /// per transform; `top` = height of the model.
    #[func]
    fn add_models(&mut self, pieces: PackedFloat32Array, top: f32, at: Array<Transform3D>) {
        let pieces: Vec<Piece> = pieces
            .as_slice()
            .as_chunks::<4>()
            .0
            .iter()
            .map(|p| Piece {
                at: [p[0], p[1]],
                half: [p[2], p[3]],
            })
            .collect();
        for t in at.iter_shared() {
            let (x, y, z) = (t.basis.col_a(), t.basis.col_b(), t.basis.col_c());
            let long = z.x.hypot(z.z).max(1e-4);
            let yaw = z.x.atan2(z.z);
            let wide = x.x * yaw.cos() - x.z * yaw.sin();
            let o = t.origin;
            let scale = [wide, long];
            self.solids
                .add_model(&pieces, [o.x, o.z], o.y, yaw, scale, top * y.length());
        }
    }

    /// Adds a wall or railing along `points`, `half` thick to each side and `top` high.
    #[func]
    fn add_line(&mut self, points: PackedVector3Array, half: f32, top: f32) {
        let pts: Vec<[f32; 3]> = points.as_slice().iter().map(|p| [p.x, p.y, p.z]).collect();
        self.solids.add_line(&pts, half, top);
    }

    /// Adds the walls of the car parks last: two ends each in `ends`, the height above them in
    /// `tops`.
    #[func]
    fn add_walls(&mut self, ends: PackedVector3Array, tops: PackedFloat32Array, half: f32) {
        self.decks_from.get_or_insert(self.solids.things.len());
        let ends = ends.as_slice().as_chunks::<2>().0;
        for (e, top) in ends.iter().zip(tops.as_slice()) {
            self.solids
                .add_line(&e.map(|p| [p.x, p.y, p.z]), half, *top);
        }
    }

    /// The booms that are down right now, two ends each; `top` high.
    #[func]
    fn set_booms(&mut self, ends: PackedVector3Array, half: f32, top: f32) {
        self.booms = Solids::default();
        for e in ends.as_slice().as_chunks::<2>().0 {
            self.booms.add_line(&e.map(|p| [p.x, p.y, p.z]), half, top);
        }
    }

    /// Adds a building footprint (xz ring).
    #[func]
    fn add_building(&mut self, poly: PackedVector2Array) {
        let pts: Vec<V2> = poly.as_slice().iter().map(|p| v2(*p)).collect();
        self.solids.walls.add(&pts);
    }

    /// Number of things without buildings (pieces, not models).
    #[func]
    fn count(&self) -> i64 {
        self.solids.things.len() as i64
    }

    /// A figure walks from `from` to `to` (xz) with its feet at `y`; `radii`: against
    /// buildings and against things; `boxes`: cars near by as Vector3(x, z, yaw).
    #[func]
    fn walk(
        &self,
        from: Vector2,
        to: Vector2,
        y: f32,
        radii: Vector2,
        boxes: PackedVector3Array,
    ) -> Vector2 {
        let f = Self::figure(radii);
        let q = self.solids.walk(v2(from), v2(to), y, f, &cars(&boxes));
        Vector2::new(q[0], q[1])
    }

    /// `at` or the nearest place where a figure fits and can walk away.
    #[func]
    fn free_spot(&self, at: Vector2, y: f32, radii: Vector2, boxes: PackedVector3Array) -> Vector2 {
        let f = Self::figure(radii);
        let q = self.solids.free_spot(v2(at), y, f, &cars(&boxes));
        Vector2::new(q[0], q[1])
    }

    /// Whether a figure fits at `at` and can walk away from there.
    #[func]
    fn is_open(&self, at: Vector2, y: f32, radii: Vector2, boxes: PackedVector3Array) -> bool {
        let (f, c) = (Self::figure(radii), cars(&boxes));
        self.solids.free(v2(at), y, f, &c) && self.solids.open(v2(at), y, f, &c)
    }

    /// Where to stand after getting out of the car at `car` (x, z, yaw) with half size `half`,
    /// usually `side` m beside its middle. `boxes` without this car.
    #[func]
    fn exit_spot(
        &self,
        car: Vector3,
        half: Vector2,
        side: f32,
        y: f32,
        radii: Vector2,
        boxes: PackedVector3Array,
    ) -> Vector2 {
        let half = if half == Vector2::ZERO {
            CAR_HALF
        } else {
            v2(half)
        };
        let (f, c) = (Self::figure(radii), cars(&boxes));
        let q = self
            .solids
            .exit([car.x, car.y], car.z, half, side, y, f, &c);
        Vector2::new(q[0], q[1])
    }

    /// A car (x, z, yaw, half size) at height `y` against things: way out, direction out of
    /// the thing and touching point (x, z each); empty if nothing is in the way.
    #[func]
    fn bump(&self, car: Vector3, half: Vector2, y: f32) -> PackedFloat32Array {
        let (at, half) = ([car.x, car.y], v2(half));
        let hit = self.solids.bump(at, car.z, half, y);
        match hit.or_else(|| self.booms.bump(at, car.z, half, y)) {
            Some(Bump { out, n, at }) => {
                PackedFloat32Array::from([out[0], out[1], n[0], n[1], at[0], at[1]])
            }
            None => PackedFloat32Array::new(),
        }
    }

    /// Points (x, z, radius) along all things for people and sliding wrecks. Long lines
    /// (railings, fences, tunnel walls: over 6 m) are left out, no sidewalk crosses them.
    #[func]
    fn points(&self) -> PackedVector3Array {
        let mut out = PackedVector3Array::new();
        let open = self.decks_from.unwrap_or(self.solids.things.len());
        let things = &self.solids.things[..open];
        for s in things.iter().filter(|s| s.half[1] <= 3.0) {
            for [x, z, r] in s.points() {
                out.push(Vector3::new(x, z, r));
            }
        }
        out
    }
}

#[derive(GodotClass)]
#[class(no_init, base = RefCounted)]
pub struct SolidShapeNative;

#[godot_api]
impl SolidShapeNative {
    /// Outline of the triangles `faces` between `lo` and `hi`: the height, then x, z, half x,
    /// half z per piece; empty if there is nothing in the band.
    #[func]
    fn outline(faces: PackedVector3Array, lo: f32, hi: f32) -> PackedFloat32Array {
        let pts: Vec<[f32; 3]> = faces.as_slice().iter().map(|p| [p.x, p.y, p.z]).collect();
        let (pieces, top) = slice(&pts, lo, hi);
        if pieces.is_empty() {
            return PackedFloat32Array::new();
        }
        let mut out = vec![top];
        for p in pieces {
            out.extend([p.at[0], p.at[1], p.half[0], p.half[1]]);
        }
        PackedFloat32Array::from(out)
    }

    /// Ground plan of the triangles `faces` between `lo` and `hi`: simple polygons (x, z).
    #[func]
    fn ground_plan(faces: PackedVector3Array, lo: f32, hi: f32) -> Array<PackedVector2Array> {
        let pts: Vec<[f32; 3]> = faces.as_slice().iter().map(|p| [p.x, p.y, p.z]).collect();
        ground_plan(&pts, lo, hi)
            .iter()
            .map(|part| part.iter().map(|p| Vector2::new(p[0], p[1])).collect())
            .collect()
    }
}
