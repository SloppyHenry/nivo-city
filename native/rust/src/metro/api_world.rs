//! The subway as something to stand in: places of stations and stairs, bent tunnels and the
//! place of a passenger.

use super::aboard::{Pose, aboard, calls};
use super::api_map::MetroMapNative;
use super::line::Line;
use super::mesh;
use super::route::Route;
use super::shafts::{dead_ends, shafts};
use super::to_mesh;
use super::tube::{Path, Piece, change, open_spots, tube};
use crate::mesh_cut;
use godot::prelude::*;

/// Distance between the samples of a tunnel in m.
const STEP: f64 = 2.0;

fn v3(p: Vector3) -> [f64; 3] {
    [p.x, p.y, p.z].map(f64::from)
}

fn floats(v: &[f64]) -> PackedFloat64Array {
    PackedFloat64Array::from(v)
}

impl MetroMapNative {
    fn path(&self, id: u32) -> Option<Path> {
        let t = self.doc.stretches.iter().find(|t| t.track.id == id)?;
        let line = Line::stored(&self.doc.net(), &t.track, &t.profile);
        (!line.pieces.is_empty()).then(|| Path::new(&line, STEP))
    }
}

#[godot_api(secondary)]
impl MetroMapNative {
    /// All stations: id, x, rail top, z, `rotation.y` of the forward end, length each.
    #[func]
    fn halls(&self) -> PackedFloat64Array {
        let all = self.doc.halls.iter().flat_map(|h| {
            let s = &h.station;
            let turn = -s.h - std::f64::consts::FRAC_PI_2;
            [f64::from(s.id), s.x, s.y, s.z, turn, s.len]
        });
        all.collect()
    }

    /// All shafts: station id, place (0..3), x, street level, z, `rotation.y` of the stairs
    /// (one walks in from their -z side), 1 if there are stairs each.
    #[func]
    fn shafts(&self) -> PackedFloat64Array {
        let all = self.doc.halls.iter().flat_map(shafts).flat_map(|s| {
            let used = f64::from(u8::from(s.used));
            let (id, place) = (f64::from(s.station), s.place as f64);
            [id, place, s.x, s.y, s.z, s.turn, used]
        });
        all.collect()
    }

    /// Ids of all lines with stops.
    #[func]
    fn lines(&self) -> PackedInt32Array {
        self.doc.services.iter().map(|s| s.id as i32).collect()
    }

    /// Where trains of line `id` leave: station, platform side (1 = +x of the station, -1) and
    /// last station they go to, each.
    #[func]
    fn calls(&self, id: u32) -> PackedFloat64Array {
        let line = self.doc.services.iter().find(|s| s.id == id);
        let all = line.map_or_else(Vec::new, |s| calls(&self.doc, s));
        all.iter()
            .flat_map(|c| [f64::from(c.station), c.side, f64::from(c.to)])
            .collect()
    }

    /// All tracks: id and length each.
    #[func]
    fn tracks(&self) -> PackedFloat64Array {
        let own = |id: u32| Some([f64::from(id), self.path(id)?.length()]);
        let ids = self.doc.stretches.iter().map(|t| t.track.id);
        ids.filter_map(own).flatten().collect()
    }

    /// Where rails end, at a station or in the open: x, rail top, z and `rotation.y` each.
    #[func]
    fn track_ends(&self) -> PackedFloat64Array {
        let mut all = dead_ends(&self.doc);
        for t in self.doc.stretches.iter().map(|t| &t.track) {
            let Some(path) = self.path(t.id) else {
                continue;
            };
            let free = [(t.a, 0.0), (t.b, path.length())];
            for (_, s) in free.iter().filter(|(side, _)| side.is_none()) {
                let q = path.at(*s);
                all.push([q.x, q.y, q.z, q.h]);
            }
        }
        all.iter()
            .flat_map(|e| [e[0], e[1], e[2], -e[3] - std::f64::consts::FRAC_PI_2])
            .collect()
    }

    /// Point (xz) and rail top of track `id` at the share `t` of its length.
    #[func]
    fn track_point(&self, id: u32, t: f64) -> Vector3 {
        self.path(id).map_or(Vector3::ZERO, |p| {
            let q = p.at(p.length() * t);
            Vector3::new(q.x as f32, q.y as f32, q.z as f32)
        })
    }

    /// Kit piece `arrays` (from `start` on its z axis, `len` m towards -z) bent along track
    /// `id`: pieces `from` up to `to` of the `count` that fill the track. No pillars where a
    /// line changes its lane.
    #[func]
    #[allow(clippy::too_many_arguments)]
    fn tunnel(
        &self,
        id: u32,
        arrays: VarArray,
        start: f32,
        len: f32,
        from: i64,
        to: i64,
        count: i64,
    ) -> VarArray {
        let Some(path) = self.path(id) else {
            return VarArray::new();
        };
        let routes = self
            .doc
            .services
            .iter()
            .filter_map(|s| Route::new(&self.doc, s).ok());
        let open: Vec<[f64; 2]> = routes.flat_map(|r| open_spots(&r)).collect();
        let soup = mesh_cut::read(&arrays);
        let piece = Piece { soup, start, len };
        let range = from.max(0) as usize..to.max(0) as usize;
        let out = tube(&path, &piece, range, count.max(1) as usize, &open);
        mesh_cut::write(&out, &arrays)
    }

    /// Rails of lane change `which` (0 at the end, 1 at the start) of the started line:
    /// [points, normals, colors, indices]; `colors` like for `MetroNative.tunnel`.
    #[func]
    fn lane_change(&self, which: i64, colors: PackedColorArray) -> VarArray {
        let Some(t) = &self.times else {
            return VarArray::new();
        };
        let at = change(&t.route, usize::from(which > 0));
        to_mesh(&mesh::track(&at), &colors)
    }

    /// Car of train `i` around world point `p` at second `time`: number of the car and the
    /// place inside (x right, y up, -z towards the end of the route); empty if outside.
    #[func]
    fn aboard(&self, i: i64, time: f64, p: Vector3) -> PackedFloat64Array {
        let found = self.times.as_ref().and_then(|t| {
            let q = t.train(i.max(0) as usize, time);
            aboard(t, &q, v3(p))
        });
        found.map_or_else(PackedFloat64Array::new, |(n, l)| {
            floats(&[f64::from(n), l[0], l[1], l[2]])
        })
    }

    /// World place of `local` in car `car` of train `i`: x, y, z and `rotation.y` of the car.
    #[func]
    fn carried(&self, i: i64, car: i64, time: f64, local: Vector3) -> PackedFloat64Array {
        let Some(t) = &self.times else {
            return PackedFloat64Array::new();
        };
        let q = t.train(i.max(0) as usize, time);
        let n = car.clamp(0, i64::from(t.cars()) - 1) as u32;
        let pose = Pose::new(t.car(&q, n));
        let [x, y, z] = pose.world(v3(local));
        floats(&[x, y, z, pose.angles()[0]])
    }

    /// World point `p` seen from car `car` of train `i`.
    #[func]
    fn seen_from(&self, i: i64, car: i64, time: f64, p: Vector3) -> Vector3 {
        self.times.as_ref().map_or(p, |t| {
            let q = t.train(i.max(0) as usize, time);
            let n = car.clamp(0, i64::from(t.cars()) - 1) as u32;
            let l = Pose::new(t.car(&q, n)).local(v3(p));
            Vector3::new(l[0] as f32, l[1] as f32, l[2] as f32)
        })
    }
}
