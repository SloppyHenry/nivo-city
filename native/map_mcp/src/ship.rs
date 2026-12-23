//! The party ship at its pier: an entry of `props`. (x, z) is the edge of the bank, the pier runs
//! out along -z of `rot` with the ship across its end (sizes of `PartyShip` in the game).

use crate::geo::{self, P};
use crate::house_spot::{Spots, samples};
use crate::map::Map;
use crate::streets::{num, r2};
use serde_json::{Value, json};

/// `typ` of the entry.
pub const KIND: &str = "partyschiff";
/// Water the ship with its platform takes, in the pier's space (x0, z0, x1, z1).
const HULL: [f32; 4] = [-13.0, -21.6, 16.0, -10.0];
const JETTY: [f32; 4] = [-1.25, -10.0, 1.25, -1.0];
/// End of the gangway on land.
const FOOT: P = [0.0, 4.0];
/// The bank may be this much higher than the water; the gangway is only 4 m long (m).
const BANK: f32 = 3.0;
/// How far from the asked point a bank is looked for (m).
const REACH: i32 = 40;

fn at(c: P, rot: f32, p: P) -> P {
    let (s, k) = rot.to_radians().sin_cos();
    [c[0] + p[0] * k + p[1] * s, c[1] - p[0] * s + p[1] * k]
}

fn area(c: P, rot: f32, r: [f32; 4]) -> [P; 4] {
    [[r[0], r[1]], [r[2], r[1]], [r[2], r[3]], [r[0], r[3]]].map(|p| at(c, rot, p))
}

/// Outline of the ship for the preview.
pub fn outline(v: &Value) -> [P; 4] {
    area([num(v, "x"), num(v, "z")], num(v, "rot"), HULL)
}

pub fn is_ship(v: &Value) -> bool {
    v.get("typ").and_then(Value::as_str) == Some(KIND)
}

/// Everything wrong with a ship at `c`; `skip` is its own number in `props`.
fn issues(map: &Map, spots: &Spots, c: P, rot: f32, skip: Option<usize>) -> Vec<String> {
    let mut out = Vec::new();
    let wet = |p: &P| spots.water.is_water(p[0], p[1]);
    let hull = area(c, rot, HULL);
    if !samples(&hull).iter().all(wet) {
        out.push("not enough water for the ship (29 m wide, 10 to 22 m from the bank)".into());
    }
    if !samples(&area(c, rot, JETTY)).iter().all(wet) {
        out.push("the pier does not stand in water".into());
    }
    let foot = at(c, rot, FOOT);
    if wet(&foot) {
        out.push("the gangway does not reach the bank (4 m behind the point must be land)".into());
    } else {
        let mid = at(c, rot, [1.5, -16.0]);
        let rise = map.ground(foot[0], foot[1]) - spots.water.level(mid[0], mid[1]);
        if rise > BANK {
            out.push(format!(
                "the bank is {rise:.1} m above the water, at most {BANK} m"
            ));
        }
    }
    let whole = area(c, rot, [HULL[0], HULL[1], HULL[2], FOOT[1]]);
    if spots
        .houses
        .iter()
        .any(|(_, q)| geo::inside(q, foot) || samples(&hull).iter().any(|p| geo::inside(q, *p)))
    {
        out.push("a house stands in the way".into());
    }
    if spots
        .bands
        .iter()
        .any(|(a, b, half, _)| geo::poly_near_seg(&hull, *a, *b, *half))
    {
        out.push("a street crosses the ship".into());
    }
    let near = |(i, v): (usize, &Value)| {
        Some(i) != skip && is_ship(v) && geo::dist([num(v, "x"), num(v, "z")], c) < 32.0
    };
    if map.list("props").iter().enumerate().any(near) {
        out.push("another ship lies within 32 m".into());
    }
    let b = spots.bounds;
    if whole
        .iter()
        .any(|p| p[0] < b[0] || p[0] > b[2] || p[1] < b[1] || p[1] > b[3])
    {
        out.push("reaches over the edge of the map".into());
    }
    out
}

/// Problems of the ships `ids` of `props`.
pub fn report(map: &Map, ids: &[usize]) -> Vec<Value> {
    let spots = Spots::of(map);
    let list = map.list("props");
    let mut out = Vec::new();
    for &i in ids {
        let Some(v) = list.get(i).filter(|v| is_ship(v)) else {
            continue;
        };
        let bad = issues(
            map,
            &spots,
            [num(v, "x"), num(v, "z")],
            num(v, "rot"),
            Some(i),
        );
        if !bad.is_empty() {
            out.push(json!({"index": i, "issues": bad}));
        }
    }
    out
}

/// Moors a ship: with `rot` exactly there, otherwise at the nearest bank with room.
pub fn moor(map: &mut Map, p: P, rot: Option<f32>) -> Result<Value, String> {
    let spots = Spots::of(map);
    let (c, rot) = match rot {
        Some(r) => (p, r),
        None => bank(map, &spots, p).ok_or(format!(
            "no bank with room for the ship within {REACH} m: it needs about 30 x 22 m of open water in front of low land"
        ))?,
    };
    let bad = issues(map, &spots, c, rot, None);
    if !bad.is_empty() {
        return Err(format!("the ship cannot lie there: {}", bad.join("; ")));
    }
    let e = json!({"typ": KIND, "x": r2(c[0]), "z": r2(c[1]), "rot": r2(rot.rem_euclid(360.0))});
    map.list_mut("props").push(e.clone());
    let mut out = e;
    out["index"] = json!(map.list("props").len() - 1);
    Ok(out)
}

/// The nearest point where land turns into water and the ship fits, with its direction.
fn bank(map: &Map, spots: &Spots, p: P) -> Option<(P, f32)> {
    let wet = |q: P| spots.water.is_water(q[0], q[1]);
    let mut all: Vec<(i32, P, f32)> = Vec::new();
    for step in 0..36 {
        let rot = step as f32 * 10.0;
        for d in -REACH..=REACH {
            let q = at(p, rot, [0.0, d as f32]);
            if !wet(q) && wet(at(q, rot, [0.0, -1.0])) {
                all.push((d.abs(), q, rot));
            }
        }
    }
    all.sort_by_key(|e| e.0);
    let fits = |e: &(i32, P, f32)| issues(map, spots, e.1, e.2, None).is_empty();
    // Among the nearest that fit, the one that looks straight out: most even on both sides.
    let first = all.iter().position(fits)?;
    let near = all[first].0 + 5;
    let skew = |e: &(i32, P, f32)| {
        let side = |x: f32| -> i32 {
            (-20..20)
                .find(|z| !wet(at(e.1, e.2, [x, *z as f32])))
                .unwrap_or(20)
        };
        (side(-12.0) - side(12.0)).abs()
    };
    let best = all[first..].iter().filter(|e| e.0 <= near && fits(e));
    best.min_by_key(|e| (skew(e), e.0)).map(|e| (e.1, e.2))
}
