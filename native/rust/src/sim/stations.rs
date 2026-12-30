//! Buildings with parking bays: which model has which bays (`station_bays.json`: place,
//! direction, vehicle and gate) and the way from every bay onto the street. Nothing refers
//! to a particular map: the caller hands over what stands where, so this works for every
//! city, own maps included. What the vehicles do is in [`super::station_runs`].

use std::collections::HashMap;
use std::sync::LazyLock;

use serde::Deserialize;

use super::lanes::{Kind, LaneNet};
use super::steer::WHEELBASE;
use super::walls::Walls;

/// Cars of the bays have numbers from here on (`TrafficCodec` sends 16 bits).
pub const FIRST_ID: i64 = 60000;
/// More bays than this in one city get no vehicle.
pub const MAX_BAYS: usize = 200;
/// The street has to be this near (m) in front of the gate.
const REACH: f32 = 45.0;
/// Turn onto the street: least and largest radius (m), and the stretch driven straight
/// along the lane until the rear follows (m).
const TURN: (f32, f32) = (5.0, 11.0);
const SETTLE: f32 = 5.0;
/// The nose is out of the gate by this much (m) before the car turns, if there is room.
const CLEAR_GATE: f32 = 2.5;
/// Distance (m) between two poses of a way.
pub const STEP: f32 = 0.25;
/// The way keeps this far (m) off foreign walls.
const WALL_ROOM: f32 = 1.3;
/// Gate opens for its own car this near (m), beyond this far off its bay (m).
const GATE_NEAR: f32 = 17.0;
const GATE_MOVED: f32 = 0.4;

/// One bay of a model, model frame in m (x right, z back).
#[derive(Clone, Debug, Deserialize)]
pub struct BayRule {
    /// Centre of the parked vehicle and the direction it leaves in.
    pub at: [f32; 2],
    pub out: [f32; 2],
    /// Height of the floor.
    pub floor: f32,
    /// Distance from the centre of the bay to the gate, without one to the front of the plot.
    pub door: f32,
    /// Name ending of the gate node and how far it goes up; without a gate empty.
    #[serde(default)]
    pub gate: String,
    #[serde(default)]
    pub lift: f32,
    /// Vehicle type, empty for a bay kept free.
    pub vehicle: String,
}

#[derive(Deserialize)]
struct File {
    models: HashMap<String, Vec<BayRule>>,
    vehicles: HashMap<String, Vehicle>,
}

#[derive(Deserialize)]
struct Vehicle {
    /// Calls it answers, empty for none.
    unit: String,
    /// Length of the body (m), also for a server without models.
    length: f64,
}

static RULES: LazyLock<File> = LazyLock::new(|| {
    serde_json::from_str(include_str!("station_bays.json")).expect("station_bays.json")
});

/// Bays of `model` ("group/model"), empty for most.
pub fn rules(model: &str) -> &'static [BayRule] {
    RULES.models.get(model).map_or(&[], Vec::as_slice)
}

/// Unit a vehicle type answers calls as (0 none).
pub fn unit_of_type(typ: &str) -> u8 {
    match RULES.vehicles.get(typ).map(|v| v.unit.as_str()) {
        Some("ambulance") => super::services::AMBULANCE,
        Some("police") => super::services::POLICE,
        Some("fire") => super::services::FIRE,
        _ => 0,
    }
}

/// Length (m) of a vehicle type of the bays.
pub fn length_of(typ: &str) -> f64 {
    RULES
        .vehicles
        .get(typ)
        .map_or(super::driver::CAR_LENGTH, |v| v.length)
}

/// Where a model stands: local (x, y, z) to world as rows of basis columns and origin.
#[derive(Clone, Copy, Debug)]
pub struct Place {
    pub x: [f32; 3],
    pub y: [f32; 3],
    pub z: [f32; 3],
    pub o: [f32; 3],
}

impl Place {
    pub fn point(&self, p: [f32; 3]) -> [f32; 3] {
        std::array::from_fn(|k| self.o[k] + self.x[k] * p[0] + self.y[k] * p[1] + self.z[k] * p[2])
    }

    fn dir(&self, d: [f32; 2]) -> [f32; 2] {
        unit([
            self.x[0] * d[0] + self.z[0] * d[1],
            self.x[2] * d[0] + self.z[2] * d[1],
        ])
    }
}

/// A bay in the city.
#[derive(Clone, Debug)]
pub struct Bay {
    /// Index of the building in the caller's list and of the bay in its model.
    pub building: usize,
    pub rule: BayRule,
    pub unit: u8,
    pub at: [f32; 2],
    pub floor: f32,
    pub out: [f32; 2],
    pub way: Option<Way>,
}

impl Bay {
    pub fn gate(&self) -> [f32; 2] {
        add(self.at, self.out, self.rule.door)
    }

    /// Whether the gate is open for its car standing at `at`, with or without blue light.
    /// Host and guests ask with what they see, so both show the same.
    pub fn open_for(&self, at: [f32; 2], siren: bool) -> bool {
        (siren || dist(at, self.at) > GATE_MOVED) && dist(at, self.gate()) < GATE_NEAR
    }
}

/// Pose on a way: front and rear axle like [`super::follow::Follow`].
#[derive(Clone, Copy, Debug)]
pub struct Step {
    pub front: [f32; 2],
    pub rear: [f32; 2],
}

/// From the bay onto the lane, driven forwards when leaving and backwards when parking.
#[derive(Clone, Debug)]
pub struct Way {
    pub steps: Vec<Step>,
    /// Lane it leads to, where on it the way ends and where the space it sweeps begins.
    pub lane: i32,
    pub join: f64,
    pub from: f64,
    /// Way (m) after which the car stands in the gate.
    pub gate: f32,
}

impl Way {
    pub fn length(&self) -> f32 {
        (self.steps.len() - 1) as f32 * STEP
    }

    pub fn at(&self, u: f32) -> Step {
        let k = (u / STEP).clamp(0.0, (self.steps.len() - 1) as f32);
        let (i, t) = (k.floor() as usize, k.fract());
        let (a, b) = (self.steps[i], self.steps[(i + 1).min(self.steps.len() - 1)]);
        Step {
            front: mix(a.front, b.front, t),
            rear: mix(a.rear, b.rear, t),
        }
    }
}

pub fn dist(a: [f32; 2], b: [f32; 2]) -> f32 {
    (a[0] - b[0]).hypot(a[1] - b[1])
}

fn add(p: [f32; 2], d: [f32; 2], k: f32) -> [f32; 2] {
    [p[0] + d[0] * k, p[1] + d[1] * k]
}

fn mix(a: [f32; 2], b: [f32; 2], t: f32) -> [f32; 2] {
    [a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t]
}

fn unit(v: [f32; 2]) -> [f32; 2] {
    let l = v[0].hypot(v[1]).max(1e-6);
    [v[0] / l, v[1] / l]
}

/// All bays of `places` (model, where it stands, footprint), in this order, with their ways.
/// The footprints are what a way must not cross, except the own building's.
pub fn bays(net: &LaneNet, places: &[(String, Place)], foots: &[Vec<[f32; 2]>]) -> Vec<Bay> {
    let mut out = Vec::new();
    for (k, (model, place)) in places.iter().enumerate() {
        if rules(model).is_empty() {
            continue;
        }
        let mut walls = Walls::default();
        let near = |f: &&Vec<[f32; 2]>| {
            f.iter()
                .any(|p| dist(*p, [place.o[0], place.o[2]]) < 2.0 * REACH)
        };
        let others = foots.iter().enumerate().filter(|(j, _)| *j != k);
        others
            .map(|(_, f)| f)
            .filter(near)
            .for_each(|f| walls.add(f));
        for rule in rules(model) {
            let p = place.point([rule.at[0], rule.floor, rule.at[1]]);
            let (at, dir) = ([p[0], p[2]], place.dir(rule.out));
            out.push(Bay {
                building: k,
                unit: unit_of_type(&rule.vehicle),
                at,
                floor: p[1],
                out: dir,
                way: way(net, at, dir, rule.door, &walls),
                rule: rule.clone(),
            });
        }
    }
    out
}

/// Where the ray from `p` along `d` crosses lanes: distance, piece, arc length.
fn crossings(net: &LaneNet, p: [f32; 2], d: [f32; 2]) -> Vec<(f32, usize, f64)> {
    let mut out = Vec::new();
    for (i, piece) in net.pieces.iter().enumerate() {
        if piece.kind != Kind::Lane {
            continue;
        }
        for (j, w) in piece.points.windows(2).enumerate() {
            let (a, b) = ([w[0][0], w[0][2]], [w[1][0], w[1][2]]);
            let e = [b[0] - a[0], b[1] - a[1]];
            let det = d[0] * e[1] - d[1] * e[0];
            if det.abs() < 1e-5 {
                continue;
            }
            let r = [a[0] - p[0], a[1] - p[1]];
            let far = (r[0] * e[1] - r[1] * e[0]) / det;
            let t = (r[0] * d[1] - r[1] * d[0]) / det;
            if (0.0..REACH).contains(&far) && (0.0..=1.0).contains(&t) {
                let s = piece.cum[j] + (piece.cum[j + 1] - piece.cum[j]) * t;
                out.push((far, i, s as f64));
            }
        }
    }
    out.sort_by(|a, b| a.0.total_cmp(&b.0));
    out
}

/// Way out of a bay at `at` through the gate `door` m ahead onto the first lane it fits on.
fn way(net: &LaneNet, at: [f32; 2], out: [f32; 2], door: f32, walls: &Walls) -> Option<Way> {
    let gate = add(at, out, door);
    crossings(net, gate, out)
        .into_iter()
        .filter_map(|(far, lane, s)| onto(net, at, out, door + far, lane, s))
        .find(|w| {
            let free = |c: &Step| walls.nearest(c.front, WALL_ROOM).is_none();
            walls.is_empty() || w.steps.iter().all(free)
        })
        .map(|w| Way { gate: door, ..w })
}

/// Straight for a while, a curve and a stretch along `lane`, which is `far` m ahead at `s`.
fn onto(net: &LaneNet, at: [f32; 2], out: [f32; 2], far: f32, lane: usize, s: f64) -> Option<Way> {
    let length = net.pieces[lane].length as f64;
    let turn = (far - CLEAR_GATE).clamp(TURN.0, TURN.1);
    let join = (s + (turn + SETTLE) as f64).min(length - 1.0);
    let bend = s + turn as f64;
    if bend > join || far < turn {
        return None;
    }
    let p = |s: f64| {
        let c = net.point_at(lane, s);
        [c[0], c[2]]
    };
    let (a, b) = (add(at, out, far - turn), p(bend));
    let k = turn * 0.55;
    let (c0, c1) = (add(a, out, k), add(b, net.heading_at(lane, bend), -k));
    // Points of the car's centre: straight, curve, lane.
    let mut line = vec![at];
    for i in 0..=24 {
        let t = i as f32 / 24.0;
        let (ab, bc, cd) = (mix(a, c0, t), mix(c0, c1, t), mix(c1, b, t));
        line.push(mix(mix(ab, bc, t), mix(bc, cd, t), t));
    }
    line.extend((1..=20).map(|i| p(bend + (join - bend) * i as f64 / 20.0)));
    Some(Way {
        steps: drag(&line, out, net.heading_at(lane, join)),
        lane: lane as i32,
        join,
        from: s - 3.5,
        gate: 0.0,
    })
}

/// Even poses along `line`: the front axle on it, the rear dragged behind.
fn drag(line: &[[f32; 2]], start: [f32; 2], end: [f32; 2]) -> Vec<Step> {
    let base = WHEELBASE as f32;
    let half = 0.5 * base;
    // The centre starts and ends on the line, so the front axle runs half a base further.
    let mut pts = vec![add(line[0], start, half)];
    let past = |q: &&[f32; 2]| dist(**q, line[0]) > half + 0.05;
    pts.extend(line[1..].iter().filter(past));
    let last = line[line.len() - 1];
    pts.push(add(last, end, half));
    let mut rear = add(line[0], start, -half);
    let mut out = vec![Step {
        front: pts[0],
        rear,
    }];
    let total: f32 = pts.windows(2).map(|w| dist(w[0], w[1])).sum();
    let n = (total / STEP).round().max(1.0);
    let step = total / n;
    let (mut i, mut done) = (0, 0.0);
    for k in 1..=n as usize {
        let want = step * k as f32;
        while i + 2 < pts.len() && done + dist(pts[i], pts[i + 1]) < want {
            done += dist(pts[i], pts[i + 1]);
            i += 1;
        }
        let t = (want - done) / dist(pts[i], pts[i + 1]).max(1e-6);
        let front = mix(pts[i], pts[i + 1], t.min(1.0));
        let v = unit([front[0] - rear[0], front[1] - rear[1]]);
        rear = add(front, v, -base);
        out.push(Step { front, rear });
    }
    out
}

#[cfg(test)]
#[path = "stations_tests.rs"]
mod tests;
