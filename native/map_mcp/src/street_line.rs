//! Heights of a new street, the model of the editor's street tools (`RoadLift`,
//! `RoadCrossings`): every point may have a height above or below the terrain; a raised or
//! lowered piece runs evenly between its points, the others follow the terrain. Profiles,
//! crossings and construction kinds come from the game's Rust code.

use crate::catalog;
use crate::geo::{self, P};
use crate::levels::{Ground, Line, Rules};
use crate::street_kind::classify::{self, BRIDGE, SAMPLE, TUNNEL};
use crate::street_kind::{cross, sample};
use crate::street_profile::line::{self, LineSpec};
use crate::street_profile::straight::straight;

/// A street ending this close to another one (m) ends on it.
const END_ON: f32 = 1.0;

/// A place whose height is given: station and height.
type Pin = (f32, f32);

pub struct Request<'a> {
    pub pts: &'a [P],
    /// Height above the terrain per point; None = only a point of the course.
    pub rel: &'a [Option<f32>],
    /// Height of the street joined at the start / end.
    pub joined: [Option<f32>; 2],
    pub forced: u8,
    /// An end lies above or below another street without joining it.
    pub apart: bool,
    pub rail: bool,
    pub rules: Rules,
}

/// A junction with another street: station, place, segment id.
pub struct Meet {
    pub s: f32,
    pub p: P,
    pub seg: i64,
}

pub struct Shape {
    /// Points (x, y, z) of the profile.
    pub pts: Vec<[f32; 3]>,
    pub meets: Vec<Meet>,
    /// Streets passed over or under.
    pub over: usize,
    /// Raised or lowered by hand.
    pub hand: bool,
    /// The profile has to be stored; otherwise the game computes the same one on load.
    pub store: bool,
    pub grade: f32,
    pub kinds: Vec<(f32, f32, u8)>,
    pub warning: Option<String>,
}

fn rule(k: &str, d: f32) -> f32 {
    catalog::get().num(&["street_heights", k], d)
}

pub fn shape(ground: &Ground, net: &[Line], rq: &Request) -> Result<Shape, String> {
    let legs = legs(ground, rq);
    let free = build(ground, rq, &legs, &[]);
    let (meets, pins, over) = crossings(ground, net, rq, &free)?;
    let pts = if pins.is_empty() {
        free
    } else {
        build(ground, rq, &legs, &pins)
    };
    let hand = rq
        .rel
        .iter()
        .flatten()
        .any(|v| v.abs() > rule("hand_tol", 0.3))
        || legs.iter().any(|l| l.even && rq.forced == 0);
    let mut out = Shape {
        grade: grade(&pts),
        kinds: classify::classify(&sample::samples(&ground.field(), &pts), rq.forced),
        store: hand || rq.forced != 0 || over > 0 || rq.apart,
        pts,
        meets,
        over,
        hand,
        warning: None,
    };
    if let Some(why) = problem(ground, rq, &out) {
        if out.store {
            return Err(why);
        }
        out.warning = Some(why);
    }
    Ok(out)
}

/// Piece between two given heights.
struct Leg {
    from: Pin,
    to: Pin,
    even: bool,
}

fn legs(ground: &Ground, rq: &Request) -> Vec<Leg> {
    let last = rq.pts.len() - 1;
    let mut fixed: Vec<(Pin, bool)> = Vec::new();
    let mut acc = 0.0;
    for (i, p) in rq.pts.iter().enumerate() {
        if i > 0 {
            acc += geo::dist(rq.pts[i - 1], *p);
        }
        let joined = if i == 0 {
            rq.joined[0]
        } else if i == last {
            rq.joined[1]
        } else {
            None
        };
        let given = rq.rel.get(i).copied().flatten();
        if given.is_none() && i != 0 && i != last {
            continue;
        }
        let base = ground.street(*p);
        let y = joined.unwrap_or(base + given.unwrap_or(0.0));
        fixed.push(((acc, y), (y - base).abs() >= rule("even_from", 1.9)));
    }
    fixed
        .windows(2)
        .map(|w| Leg {
            from: w[0].0,
            to: w[1].0,
            even: rq.forced != 0 || w[0].1 || w[1].1,
        })
        .collect()
}

/// Profile through all legs, each also through the `pins` (junctions) inside it.
fn build(ground: &Ground, rq: &Request, legs: &[Leg], pins: &[Pin]) -> Vec<[f32; 3]> {
    let mut out: Vec<[f32; 3]> = Vec::new();
    for l in legs {
        let mut stops = vec![l.from];
        stops.extend(
            pins.iter()
                .filter(|p| p.0 > l.from.0 + 0.5 && p.0 < l.to.0 - 0.5),
        );
        stops.push(l.to);
        for w in stops.windows(2) {
            let xz = cut(rq.pts, w[0].0, w[1].0);
            let piece = between(ground, rq, &xz, w[0].1, w[1].1, l.even);
            out.extend(piece.into_iter().skip(usize::from(!out.is_empty())));
        }
    }
    out
}

fn between(g: &Ground, rq: &Request, xz: &[P], ya: f32, yb: f32, even: bool) -> Vec<[f32; 3]> {
    let r = rq.rules;
    if even {
        return straight(xz, ya, yb, r.limit, 2.0 * r.round);
    }
    let spec = LineSpec {
        pts: xz,
        ya,
        yb,
        limit: r.limit,
        flat_a: 0.0,
        flat_b: 0.0,
        round: r.round,
    };
    line::profile(&g.field(), &spec)
}

/// Part of the polyline between two stations.
pub fn cut(pts: &[P], a: f32, b: f32) -> Vec<P> {
    let mut out = vec![geo::at(pts, a).0];
    let mut acc = 0.0;
    for w in pts.windows(2) {
        acc += geo::dist(w[0], w[1]);
        if acc > a + 1e-3 && acc < b - 1e-3 {
            out.push(w[1]);
        }
    }
    out.push(geo::at(pts, b).0);
    out
}

/// Crossings by station, and existing streets that end on the new one (T junctions, which
/// the crossing test of the game leaves to the network code). One entry per place.
fn meeting_places(free: &[[f32; 3]], others: &[Vec<[f32; 3]>]) -> Vec<cross::Crossing> {
    let mut out = cross::crossings(free, others);
    let xz: Vec<P> = free.iter().map(|p| [p[0], p[2]]).collect();
    let total = geo::length(&xz);
    for (other, l) in others.iter().enumerate() {
        for e in l.first().into_iter().chain(l.last()) {
            let (s, d) = geo::station(&xz, [e[0], e[2]]);
            if d < END_ON && s > END_ON && s < total - END_ON {
                out.push(cross::Crossing {
                    s,
                    x: e[0],
                    z: e[2],
                    y_new: height_at(free, s),
                    y_other: e[1],
                    other,
                });
            }
        }
    }
    out.sort_by(|a, b| a.s.total_cmp(&b.s));
    out.dedup_by(|a, b| (a.s - b.s).abs() < END_ON && (a.y_other - b.y_other).abs() < END_ON);
    out
}

/// Crossings with the network: far enough apart in height they pass, otherwise they are
/// junctions at the height of the other street.
fn crossings(
    ground: &Ground,
    net: &[Line],
    rq: &Request,
    free: &[[f32; 3]],
) -> Result<(Vec<Meet>, Vec<Pin>, usize), String> {
    let same: Vec<&Line> = net.iter().filter(|l| l.rail == rq.rail).collect();
    let others: Vec<Vec<[f32; 3]>> = same.iter().map(|l| l.pts.clone()).collect();
    let min_gap = rule("min_gap", 5.0);
    let (mut meets, mut pins, mut over) = (Vec::new(), Vec::new(), 0);
    for c in meeting_places(free, &others) {
        let gap = (c.y_new - c.y_other).abs();
        let place = format!("at x {:.0}, z {:.0}", c.x, c.z);
        if gap >= min_gap {
            over += 1;
            continue;
        }
        if rq.forced != 0 {
            return Err(format!(
                "only {gap:.1} m between the streets {place}; a bridge or tunnel needs {min_gap} m"
            ));
        }
        let other = same[c.other];
        let s = classify::Sample {
            s: c.s,
            road: c.y_other,
            ground: ground.field().height(c.x, c.z),
            water: ground.field().water_level(c.x, c.z),
        };
        if matches!(classify::kind_of(&s, other.forced), BRIDGE | TUNNEL) {
            return Err(format!(
                "crosses a bridge or tunnel {place} with {gap:.1} m height gap; {min_gap} m needed"
            ));
        }
        meets.push(Meet {
            s: c.s,
            p: [c.x, c.z],
            seg: other.id,
        });
        pins.push((c.s, c.y_other));
    }
    Ok((meets, pins, over))
}

pub fn grade(pts: &[[f32; 3]]) -> f32 {
    pts.windows(2)
        .map(|w| {
            let run = (w[1][0] - w[0][0]).hypot(w[1][2] - w[0][2]);
            if run > 0.05 {
                (w[1][1] - w[0][1]).abs() / run
            } else {
                0.0
            }
        })
        .fold(0.0, f32::max)
}

/// Why the editor would refuse this street: too steep or too low over water.
fn problem(ground: &Ground, rq: &Request, s: &Shape) -> Option<String> {
    if s.grade > rq.rules.limit + 1e-3 {
        return Some(format!(
            "too steep: {:.1} % where the class allows {:.1} %; use a longer ramp or a smaller height difference",
            s.grade * 100.0,
            rq.rules.limit * 100.0
        ));
    }
    let (at, miss) = sample::lowest_over_water(&sample::samples(&ground.field(), &s.pts))?;
    let tunnel = s
        .kinds
        .iter()
        .any(|k| k.2 == TUNNEL && at >= k.0 - SAMPLE && at <= k.1 + SAMPLE);
    (!tunnel).then(|| format!("{miss:.1} m too low over water at {at:.0} m along the street"))
}

/// Height of the profile at station `s`.
pub fn height_at(pts: &[[f32; 3]], s: f32) -> f32 {
    let mut acc = 0.0;
    for w in pts.windows(2) {
        let l = (w[1][0] - w[0][0]).hypot(w[1][2] - w[0][2]);
        if s <= acc + l && l > 1e-6 {
            return w[0][1] + (w[1][1] - w[0][1]) * ((s - acc) / l).clamp(0.0, 1.0);
        }
        acc += l;
    }
    pts.last().map_or(0.0, |p| p[1])
}
