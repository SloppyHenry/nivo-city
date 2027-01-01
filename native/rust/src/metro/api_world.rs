//! The subway as something to stand in: places of stations and stairs, bent tunnels and the
//! place of a passenger.

use super::aboard::{Pose, aboard, calls};
use super::api_map::MetroMapNative;
use super::bed;
use super::line::Line;
use super::quads::Skin;
use super::route::Route;
use super::shafts::{dead_ends, shafts};
use super::skin;
use super::tube::{Path, change, open_spots};
use godot::classes::mesh::ArrayType;
use godot::obj::EngineEnum;
use godot::prelude::*;

/// Distance between the samples of a tunnel in m.
const STEP: f64 = 2.0;

fn v3(p: Vector3) -> [f64; 3] {
    [p.x, p.y, p.z].map(f64::from)
}

fn floats(v: &[f64]) -> PackedFloat64Array {
    PackedFloat64Array::from(v)
}

/// Triangles to stand on, then number of the tile and mesh arrays for each tile in use. The
/// four numbers for the light (across, height, way, heading) are in the first custom slot.
fn write(skin: &Skin) -> VarArray {
    let v3 = |a: &[f32; 3]| Vector3::new(a[0], a[1], a[2]);
    let solid: PackedVector3Array = skin.solid().iter().map(v3).collect();
    let mut out = varray![&solid];
    for (tile, quads) in skin.quads.iter().enumerate().filter(|q| !q.1.is_empty()) {
        let all = || quads.iter().flatten();
        let mut arrays = VarArray::new();
        arrays.resize(ArrayType::MAX.ord() as usize, &Variant::nil());
        let mut set = |t: ArrayType, v: Variant| arrays.set(t.ord() as usize, &v);
        let points: PackedVector3Array = all().map(|v| v3(&v.p)).collect();
        let normals: PackedVector3Array = all().map(|v| v3(&v.n)).collect();
        let tangents: PackedFloat32Array = all().flat_map(|v| v.t).collect();
        let uvs: PackedVector2Array = all().map(|v| Vector2::new(v.uv[0], v.uv[1])).collect();
        let light: PackedFloat32Array = all().flat_map(|v| v.at).collect();
        let first = (0..quads.len() as i32).map(|q| q * 4);
        let index: PackedInt32Array = first
            .flat_map(|q| [q, q + 1, q + 2, q, q + 2, q + 3])
            .collect();
        set(ArrayType::VERTEX, points.to_variant());
        set(ArrayType::NORMAL, normals.to_variant());
        set(ArrayType::TANGENT, tangents.to_variant());
        set(ArrayType::TEX_UV, uvs.to_variant());
        set(ArrayType::CUSTOM0, light.to_variant());
        set(ArrayType::INDEX, index.to_variant());
        out.push(&(tile as i64).to_variant());
        out.push(&arrays.to_variant());
    }
    out
}

impl MetroMapNative {
    fn ways(&self) -> &[(u32, Path)] {
        self.ways.get_or_init(|| {
            let net = self.doc.net();
            let line = |t: &super::doc::Stretch| Line::stored(&net, &t.track, &t.profile);
            let all = self.doc.stretches.iter().map(|t| (t.track.id, line(t)));
            all.filter(|q| !q.1.pieces.is_empty())
                .map(|(id, line)| (id, Path::new(&line, STEP)))
                .collect()
        })
    }

    fn path(&self, id: u32) -> Option<&Path> {
        self.ways().iter().find(|q| q.0 == id).map(|q| &q.1)
    }

    /// Track beside `p` (xz), and what the light needs there: across, rail top, way along the
    /// tunnel and heading.
    fn beside(&self, p: [f64; 2]) -> Option<(u32, [f64; 4])> {
        let all = self.ways().iter().filter_map(|(id, path)| {
            let (q, across) = path.nearest(p)?;
            let long = skin::pieces(path.length()) as f64 * skin::PIECE;
            let way = q.s / path.length() * long;
            Some((*id, [across, q.y, way, q.h]))
        });
        all.min_by(|a, b| a.1[0].abs().total_cmp(&b.1[0].abs()))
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

    /// Seconds until the next train at every place of [`Self::calls`], at clock second `now`.
    #[func]
    fn waits(&self, id: u32, now: f64) -> PackedFloat64Array {
        let line = self.doc.services.iter().find(|s| s.id == id);
        let (Some(line), Some(times)) = (line, self.times.as_ref()) else {
            return PackedFloat64Array::new();
        };
        let all = calls(&self.doc, line);
        all.iter()
            .map(|c| times.wait(c.stop, c.forward, now))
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

    /// Number of the pieces that fill the tunnel of track `id`; each one is 8 m long, stretched
    /// a little to fit.
    #[func]
    fn pieces(&self, id: u32) -> i64 {
        self.path(id).map_or(0, |p| skin::pieces(p.length()) as i64)
    }

    /// Tunnel of track `id`: pieces `from` up to `to`, see [`write`]. No pillars where a line
    /// changes its lane.
    #[func]
    fn tunnel(&self, id: u32, from: i64, to: i64) -> VarArray {
        let Some(path) = self.path(id) else {
            return VarArray::new();
        };
        let services = self.doc.services.iter();
        let routes = services.filter_map(|s| Route::new(&self.doc, s).ok());
        let open: Vec<[f64; 2]> = routes.flat_map(|r| open_spots(&r)).collect();
        let range = from.max(0) as usize..to.max(0) as usize;
        write(&skin::tunnel(path, id, range, &open))
    }

    /// Track bed of station `id`, see [`write`].
    #[func]
    fn bed(&self, id: u32) -> VarArray {
        let hall = self.doc.halls.iter().find(|h| h.station.id == id);
        hall.map_or_else(VarArray::new, |h| write(&bed::bed(&h.station)))
    }

    /// 1 where the tunnel of track `id` opens into a station, at its begin (x) and end (y).
    #[func]
    fn mouths(&self, id: u32) -> Vector2 {
        let track = self.doc.stretches.iter().find(|t| t.track.id == id);
        let open = |side: bool| if side { 1.0 } else { 0.0 };
        track.map_or(Vector2::ZERO, |t| {
            Vector2::new(open(t.track.a.is_some()), open(t.track.b.is_some()))
        })
    }

    /// Track in whose tunnel lane change `which` of the started line lies; -1 without one.
    #[func]
    fn lane_change_track(&self, which: i64) -> i64 {
        let at = self
            .times
            .as_ref()
            .map(|t| change(&t.route, usize::from(which > 0)));
        let middle = at.and_then(|at| at.get(at.len() / 2).map(|q| [q.x, q.z]));
        let found = middle.and_then(|p| self.beside(p));
        found.map_or(-1, |q| i64::from(q.0))
    }

    /// Rails of lane change `which` (0 at the end, 1 at the start) of the started line, see
    /// [`write`].
    #[func]
    fn lane_change(&self, which: i64) -> VarArray {
        let Some(t) = &self.times else {
            return VarArray::new();
        };
        let at = change(&t.route, usize::from(which > 0));
        let light = |p: [f32; 3]| {
            let (_, [x, y, w, h]) = self.beside([p[0], p[2]].map(f64::from))?;
            Some([x, f64::from(p[1]) - y, w, h])
        };
        write(&skin::track(&at, light))
    }

    /// `p` kept on the walkway of the tunnel it is in, `room` m away from the edge; `p` itself
    /// outside of all tunnels.
    #[func]
    fn on_walkway(&self, p: Vector3, room: f64) -> Vector3 {
        let mut ways = self.ways().iter();
        let kept = ways.find_map(|q| skin::on_walkway(&q.1, v3(p), room));
        kept.map_or(p, |[x, z]| Vector3::new(x as f32, p.y, z as f32))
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
