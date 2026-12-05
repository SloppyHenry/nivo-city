//! Godot-Anbindung der Simulation: `LaneSimNative` hält Spurnetz und Router in Rust.
//! GDScript übergibt das fertig gebaute `LaneNet` einmal ([`LaneSimNative::load_net`]).

use std::sync::Arc;

use godot::prelude::*;

use super::gate::Gate;
use super::lanes::{Kind, LaneNet, Piece};
use super::lights::Timing;
use super::rng::GodotRng;
use super::road::RoadGrid;
use super::router::LaneRouter;
use super::traffic::TrafficSim;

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
        self.net = Arc::new(net_from(points, kinds, speeds, next, attrs));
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

/// Spurnetz aus den Arrays von `LaneSim.create` / `TrafficSim.create`.
fn net_from(
    points: Array<PackedVector3Array>,
    kinds: PackedInt32Array,
    speeds: PackedFloat64Array,
    next: Array<PackedInt32Array>,
    attrs: PackedInt32Array,
) -> LaneNet {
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
    LaneNet { pieces }
}

/// Alle KI-Autos in Rust (`VehicleTraffic` mit [code]TrafficSim[/code]).
#[derive(GodotClass)]
#[class(init, base = RefCounted)]
pub struct TrafficSimNative {
    sim: Option<TrafficSim>,
}

/// Werte je Auto in [`TrafficSimNative::state`].
const STRIDE: usize = 13;

#[godot_api]
impl TrafficSimNative {
    #[constant]
    const STRIDE: i32 = STRIDE as i32;

    /// Netz (wie `LaneSimNative.load_net`), Router-Ziele und Zustand des gemeinsamen Zufalls.
    #[func]
    #[allow(clippy::too_many_arguments)]
    fn setup(
        &mut self,
        points: Array<PackedVector3Array>,
        kinds: PackedInt32Array,
        speeds: PackedFloat64Array,
        next: Array<PackedInt32Array>,
        attrs: PackedInt32Array,
        goals: PackedInt32Array,
        rng_state: i64,
    ) {
        let net = Arc::new(net_from(points, kinds, speeds, next, attrs));
        let router = LaneRouter::with_goals(net.clone(), goals.to_vec());
        self.sim = Some(TrafficSim::new(
            net,
            router,
            GodotRng::with_state(rng_state as u64),
        ));
    }

    /// Ampeln: je Fahrzeugampel Kreuzung und Achse, dazu die Zeiten.
    #[func]
    fn set_lights(
        &mut self,
        inter: PackedInt32Array,
        axes: PackedInt32Array,
        timing: PackedFloat64Array,
    ) {
        let sim = self.sim.as_mut().unwrap();
        sim.lights.approach_intersection = inter.to_vec();
        sim.lights.approach_axis = axes.to_vec();
        let t = timing.as_slice();
        sim.lights.timing = Timing {
            green: t[0],
            yellow: t[1],
            all_red: t[2],
        };
    }

    /// Konflikte der Knoten ohne Ampel (`JunctionGate.conflicts`).
    #[func]
    fn set_gate(&mut self, links: PackedInt32Array, hits: Array<PackedInt32Array>) {
        let sim = self.sim.as_mut().unwrap();
        sim.gate = Gate::default();
        for (k, h) in hits.iter_shared().enumerate() {
            sim.gate.conflicts.insert(links[k], h.to_vec());
        }
    }

    /// Bis zu `count` Autos; Rückgabe: Farbindex je neuem Auto.
    #[func]
    fn spawn(&mut self, count: i64, colors: i32) -> PackedInt32Array {
        PackedInt32Array::from(
            self.sim
                .as_mut()
                .unwrap()
                .spawn(count.max(0) as usize, colors),
        )
    }

    #[func]
    fn remove(&mut self, i: i64) {
        self.sim.as_mut().unwrap().remove(i as usize);
    }

    #[func]
    fn count(&self) -> i64 {
        self.sim.as_ref().map_or(0, |s| s.drivers.len() as i64)
    }

    /// Autos im Kamerabild springen nicht (`LaneDriver.watched`).
    #[func]
    fn set_watched(&mut self, watched: PackedByteArray) {
        let sim = self.sim.as_mut().unwrap();
        for (d, &w) in sim.drivers.iter_mut().zip(watched.as_slice()) {
            d.watched = w != 0;
        }
    }

    /// Ein Schritt: Zykluszeit je Kreuzung, belegte Überwege, Stufe je Auto, Hindernisse.
    #[func]
    fn step(
        &mut self,
        delta: f64,
        light_times: PackedFloat64Array,
        crosswalks: PackedByteArray,
        levels: PackedByteArray,
        extra: PackedVector2Array,
        now_ms: i64,
    ) {
        let sim = self.sim.as_mut().unwrap();
        sim.lights.times = light_times.to_vec();
        sim.crosswalks = crosswalks.as_slice().iter().map(|&b| b != 0).collect();
        let extra: Vec<[f32; 2]> = extra.as_slice().iter().map(|v| [v.x, v.y]).collect();
        sim.step(delta, levels.as_slice(), &extra, now_ms);
    }

    /// Fahrbahn aus allen befahrbaren Flächen (Ecken, Indizes); `offset` = `StreetMesher.Y_OFFSET`.
    #[func]
    fn set_road(&mut self, verts: PackedVector3Array, indices: PackedInt32Array, offset: f64) {
        let sim = self.sim.as_mut().unwrap();
        let v: Vec<[f32; 3]> = verts.as_slice().iter().map(|p| [p.x, p.y, p.z]).collect();
        sim.road = RoadGrid::new(&v, indices.as_slice());
        sim.road_offset = offset;
    }

    /// Je Auto [`STRIDE`] Werte: x, Spurhöhe, z, Blick x, Blick z, Tempo, Bremse, gerechnet,
    /// Geist, Blickwinkel, dann mit Fahrbahn Höhe, rotation.x, rotation.z (sonst NAN).
    #[func]
    fn state(&self) -> PackedFloat32Array {
        let Some(sim) = &self.sim else {
            return PackedFloat32Array::new();
        };
        let net = &sim.net;
        let mut out = Vec::with_capacity(sim.drivers.len() * STRIDE);
        for (d, &moved) in sim.drivers.iter().zip(&sim.moved) {
            let p = d.position(net);
            let h = d.heading(net);
            let yaw = (h[0] as f64).atan2(h[1] as f64);
            let lane = d.height(net) as f64;
            let pose = if sim.road.is_empty() {
                [f64::NAN; 3]
            } else {
                sim.road.pose(p, yaw, lane, lane + sim.road_offset)
            };
            out.extend_from_slice(&[
                p[0],
                d.height(net),
                p[1],
                h[0],
                h[1],
                d.speed as f32,
                d.braking as u8 as f32,
                moved as u8 as f32,
                d.ghost as u8 as f32,
                yaw as f32,
                pose[0] as f32,
                pose[1] as f32,
                pose[2] as f32,
            ]);
        }
        PackedFloat32Array::from(out)
    }

    /// Prüfhilfe: je Auto Stück, Weg und Tempo (f64).
    #[func]
    fn lane_state(&self) -> PackedFloat64Array {
        let Some(sim) = &self.sim else {
            return PackedFloat64Array::new();
        };
        let v: Vec<f64> = sim
            .drivers
            .iter()
            .flat_map(|d| [d.piece as f64, d.s, d.speed])
            .collect();
        PackedFloat64Array::from(v)
    }

    /// Begonnene Spurwechsel seit dem Start (`LaneShift.total`).
    #[func]
    fn shifts(&self) -> i64 {
        self.sim.as_ref().map_or(0, |s| s.shifts)
    }
}
