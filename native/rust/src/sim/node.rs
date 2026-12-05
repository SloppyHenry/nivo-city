//! Godot-Anbindung der Simulation: `LaneSimNative` hält Spurnetz und Router in Rust.
//! GDScript übergibt das fertig gebaute `LaneNet` einmal ([`LaneSimNative::load_net`]).

use std::sync::Arc;

use godot::prelude::*;

use super::lanes::{Kind, LaneNet, Piece};
use super::rng::GodotRng;
use super::router::LaneRouter;

#[derive(GodotClass)]
#[class(init, base = RefCounted)]
pub struct LaneSimNative {
    net: Arc<LaneNet>,
    router: Option<LaneRouter>,
}

#[godot_api]
impl LaneSimNative {
    /// Übernimmt die Stücke: je Stück Punkte, Art (0 Spur, 1 Abbiegeweg), Tempo, Nachfolger
    /// und `[light, cw_in, cw_out, side, src]`.
    #[func]
    fn load_net(
        &mut self,
        points: Array<PackedVector3Array>,
        kinds: PackedInt32Array,
        speeds: PackedFloat64Array,
        next: Array<PackedInt32Array>,
        attrs: PackedInt32Array,
    ) {
        let mut pieces = Vec::with_capacity(kinds.len());
        for (i, pts) in points.iter_shared().enumerate() {
            let kind = if kinds[i] == 0 {
                Kind::Lane
            } else {
                Kind::Link
            };
            let pts: Vec<[f32; 3]> = pts.as_slice().iter().map(|v| [v.x, v.y, v.z]).collect();
            let mut p = Piece::new(kind, pts, speeds[i]);
            p.next = next.at(i).as_slice().to_vec();
            let a = &attrs.as_slice()[i * 5..i * 5 + 5];
            (p.light, p.cw_in, p.cw_out, p.side, p.src) = (a[0], a[1], a[2], a[3], a[4]);
            pieces.push(p);
        }
        self.net = Arc::new(LaneNet { pieces });
        self.router = None;
    }

    /// Router mit den Zielen aus GDScript (`LaneRouter.goals`).
    #[func]
    fn set_goals(&mut self, goals: PackedInt32Array) {
        self.router = Some(LaneRouter::with_goals(self.net.clone(), goals.to_vec()));
    }

    #[func]
    fn piece_count(&self) -> i64 {
        self.net.pieces.len() as i64
    }

    #[func]
    fn piece_length(&self, i: i64) -> f32 {
        self.net.pieces[i as usize].length
    }

    #[func]
    fn point_at(&self, i: i64, s: f64) -> Vector3 {
        let p = self.net.point_at(i as usize, s);
        Vector3::new(p[0], p[1], p[2])
    }

    #[func]
    fn heading_at(&self, i: i64, s: f64) -> Vector2 {
        let h = self.net.heading_at(i as usize, s);
        Vector2::new(h[0], h[1])
    }

    /// Restwege zum Ziel `goal` (erst nach [`Self::set_goals`]).
    #[func]
    fn distances(&self, goal: i32) -> PackedFloat32Array {
        match &self.router {
            Some(r) => PackedFloat32Array::from(r.distances(goal).as_slice()),
            None => PackedFloat32Array::new(),
        }
    }

    /// Prüfhilfe: `n` Dreiergruppen (randf, randi_range(0, 9), randf_range(0.85, 1.0)) ab `seed`.
    #[func]
    fn rng_probe(seed: i64, n: i64) -> PackedFloat64Array {
        let mut rng = GodotRng::new(seed as u64);
        let mut out = PackedFloat64Array::new();
        for _ in 0..n {
            out.push(rng.randf());
            out.push(rng.randi_range(0, 9) as f64);
            out.push(rng.randf_range(0.85, 1.0));
        }
        out
    }
}
