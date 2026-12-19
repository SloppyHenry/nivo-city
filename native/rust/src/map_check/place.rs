//! Placement rules: buildings (street access, water), streets in water without a bridge,
//! player start, stops and tunnels.

use super::index::{EdgeIndex, Filter};
use super::input::{BUILT_BRIDGE, BUILT_TUNNEL, CANAL_BRIDGE, Input, Kind, Out, PROFILE, RAIL};
use super::net::{START_MAX, START_NEAR};

/// A building is connected if a street or path lies within this distance of its edge.
pub const HOUSE_REACH: f32 = 25.0;
/// A stop must lie within this distance of a drivable street's centre line.
pub const STOP_REACH: f32 = 6.0;
/// Sampling step along streets in m.
const STEP: f32 = 4.0;
/// A street deck less than this above the water surface stands in the water.
const DECK_CLEAR: f32 = 0.5;
/// Deeper than this under the ground a street runs in a tunnel.
pub const TUNNEL_DEPTH: f32 = 2.0;

pub fn houses(inp: &Input, idx: &EdgeIndex, out: &mut Out) {
    for h in &inp.houses {
        let p = [h.x, h.z];
        if inp.water.is_water(h.x, h.z) {
            out.add(Kind::HouseInWater, p, 0.0, 0.0);
            continue;
        }
        let size = h.hx.max(h.hz);
        let reach = HOUSE_REACH + size;
        if idx.nearest(inp, p, reach, Filter::NoRail).is_infinite() {
            out.add(Kind::HouseNoStreet, p, 0.0, HOUSE_REACH);
        }
    }
}

pub fn start(inp: &Input, idx: &EdgeIndex, out: &mut Out) {
    let st = inp.start;
    let p = [st.x, st.z];
    let placeholder = st.x == 0.0 && st.z == 0.0 && st.rot.abs() < 0.001;
    let reach = if placeholder { START_NEAR } else { START_MAX };
    if !st.set && idx.nearest(inp, p, reach, Filter::Drivable).is_infinite() {
        out.add(Kind::NoStart, p, 0.0, 0.0);
        return;
    }
    if inp.water.is_water(st.x, st.z) {
        out.add(Kind::StartInWater, p, 0.0, 0.0);
    }
    if inp.houses.iter().any(|h| h.contains(st.x, st.z, 0.0)) {
        out.add(Kind::StartInHouse, p, 0.0, 0.0);
    }
}

pub fn stops(inp: &Input, idx: &EdgeIndex, out: &mut Out) {
    for s in &inp.stops {
        if idx
            .nearest(inp, *s, STOP_REACH, Filter::Drivable)
            .is_infinite()
        {
            out.add(Kind::StopNoStreet, *s, 0.0, STOP_REACH);
        }
    }
}

/// Samples (x, z, y) every [STEP] m along a polyline, ends included.
fn samples(line: &[[f32; 3]]) -> Vec<[f32; 3]> {
    let mut v = Vec::new();
    for w in line.windows(2) {
        let l = (w[1][0] - w[0][0]).hypot(w[1][1] - w[0][1]);
        let n = ((l / STEP).ceil() as usize).max(1);
        for k in 0..n {
            let t = k as f32 / n as f32;
            v.push([0, 1, 2].map(|i| w[0][i] + (w[1][i] - w[0][i]) * t));
        }
    }
    if let Some(last) = line.last() {
        v.push(*last);
    }
    v
}

/// Streets whose deck lies in the water without being a bridge. Streets without a stored
/// profile get their heights at load time and become bridges over water by themselves.
pub fn streets_in_water(inp: &Input, out: &mut Out) {
    for s in &inp.segs {
        if s.has(RAIL) || s.has(CANAL_BRIDGE) || s.has(BUILT_BRIDGE) || !s.has(PROFILE) {
            continue;
        }
        for q in samples(inp.line(s)) {
            let lv = inp.water.level(q[0], q[1]);
            if lv.is_nan() {
                continue;
            }
            if q[2] < lv + DECK_CLEAR {
                out.add(Kind::StreetInWater, [q[0], q[1]], lv, q[2]);
                break;
            }
        }
    }
}

/// Tunnels (only streets with a stored profile or built as tunnel): a street end deep
/// under the ground without another arm has no exit; a place where a tunnel comes up
/// (portal) must not lie in the water.
pub fn tunnels(inp: &Input, deg: &[u32], out: &mut Out) {
    if !inp.tunnels {
        return;
    }
    for s in &inp.segs {
        if s.has(RAIL) || s.count < 2 {
            continue;
        }
        // Without a stored profile the street follows the ground and is never a tunnel.
        if !s.has(PROFILE) && !s.has(BUILT_TUNNEL) {
            continue;
        }
        // Built as tunnel: below the ground at all is inside it.
        let depth = if s.has(BUILT_TUNNEL) {
            0.5
        } else {
            TUNNEL_DEPTH
        };
        let under = |q: [f32; 3]| q[2] < inp.water.ground(q[0], q[1]) - depth;
        let line = inp.line(s);
        for (node, q) in [(s.a, line[0]), (s.b, line[line.len() - 1])] {
            if under(q) && deg.get(node).copied().unwrap_or(0) <= 1 {
                out.add(Kind::TunnelNoExit, [q[0], q[1]], 0.0, 0.0);
            }
        }
        let pts = samples(line);
        for w in pts.windows(2) {
            if under(w[0]) != under(w[1]) {
                let q = if under(w[0]) { w[1] } else { w[0] };
                if inp.water.is_water(q[0], q[1]) {
                    out.add(Kind::PortalUnderWater, [q[0], q[1]], 0.0, 0.0);
                }
            }
        }
    }
}
