//! The pubs, bars and clubs with points of use (`nachtleben_punkte.json`, written by
//! `tools/dev/karten/nachtleben_punkte.gd` from the models): counters, seats, dance floors,
//! smokers, queue … and where they lie in the world for a house standing in the city.
//! Model coordinates are Godot's (front -z, y up), `rot` is in degrees, 0 looks to the front.

use std::collections::BTreeMap;
use std::sync::LazyLock;

use serde::Deserialize;

use super::crowd_places::Kind;

const DATA: &str = include_str!("nachtleben_punkte.json");
/// Group of the houses, and the ship.
pub const GROUP: &str = "nachtleben/";
pub const SHIP: &str = "partyschiff/partyschiff";

/// The radio station (`leben::musik`) that plays in the pub, bar or club `model`.
pub fn station(model: &str) -> Option<&'static str> {
    if model == SHIP {
        return Some("neon84");
    }
    Some(match model.strip_prefix(GROUP)? {
        "techno_club" => "untergrund",
        "grossraumdisco" => "neon84",
        "strandbar" | "shisha_lounge" => "orbit",
        "rooftop_bar" | "billardkneipe" => "nachtschicht",
        "irish_pub" => "klavierbar",
        _ => "blaue_stunde",
    })
}

#[derive(Clone, Debug, Deserialize)]
pub struct Clip {
    pub dauer: f32,
    /// Seated, lying or perched: the hips stay on the furniture.
    #[serde(default)]
    pub sitzt: bool,
}

/// One point of use.
#[derive(Clone, Debug, Deserialize)]
pub struct Spot {
    pub art: String,
    pub innen: bool,
    /// Feet of the figure.
    pub pos: [f32; 3],
    pub rot: f32,
    #[serde(default)]
    pub clips: Vec<String>,
    #[serde(default)]
    pub breite: f32,
    #[serde(default)]
    pub tiefe: f32,
    /// Seat cushion height in model space (0 if standing/none).
    #[serde(default)]
    pub hoehe: f32,
    /// In a flat of the house: no guests there.
    #[serde(default)]
    pub privat: bool,
}

#[derive(Clone, Debug, Default, Deserialize)]
pub struct House {
    /// Middle of the model and the way from there to in front of the door (x, z).
    #[serde(default)]
    pub mitte: [f32; 2],
    #[serde(default)]
    pub vorn: [f32; 2],
    #[serde(default)]
    pub tuer: [f32; 2],
    pub punkte: Vec<Spot>,
}

#[derive(Deserialize)]
struct Data {
    clips: BTreeMap<String, Clip>,
    haeuser: BTreeMap<String, House>,
}

static ALL: LazyLock<Data> =
    LazyLock::new(|| serde_json::from_str(DATA).expect("nachtleben_punkte.json"));

/// The house `model` ("group/name"), if it has points of use.
pub fn house(model: &str) -> Option<&'static House> {
    ALL.haeuser.get(crate::hausart::ohne_ort(model))
}

pub fn models() -> impl Iterator<Item = &'static str> {
    ALL.haeuser.keys().map(String::as_str)
}

pub fn clips() -> impl Iterator<Item = &'static str> {
    ALL.clips.keys().map(String::as_str)
}

pub fn clip(name: &str) -> Option<&'static Clip> {
    ALL.clips.get(name)
}

/// Music and dancing, or drinks and talk (opening hours see `crowd_venue::busy`).
pub fn kind(model: &str) -> Kind {
    match super::crowd_venue::classify(model) {
        Some(Kind::Club) => Kind::Club,
        _ => Kind::Bar,
    }
}

/// Unit vector (x, z) somebody with `rot` (degrees) looks along.
pub fn looks(rot: f32) -> [f32; 2] {
    let a = rot.to_radians();
    [-libm::sinf(a), -libm::cosf(a)]
}

/// Where a house stands: maps its points into the world (seen from above).
#[derive(Clone, Copy, Debug)]
pub struct Frame {
    pub origin: [f32; 2],
    cos: f32,
    sin: f32,
}

impl Frame {
    /// Local vector `from` lies along world vector `to`, local point `at` at `world`.
    pub fn new(from: [f32; 2], to: [f32; 2], at: [f32; 2], world: [f32; 2]) -> Self {
        let len = (from[0].hypot(from[1]) * to[0].hypot(to[1])).max(1e-6);
        let mut f = Frame {
            origin: [0.0; 2],
            cos: (from[0] * to[0] + from[1] * to[1]) / len,
            sin: (from[0] * to[1] - from[1] * to[0]) / len,
        };
        let d = f.turn(at);
        f.origin = [world[0] - d[0], world[1] - d[1]];
        f
    }

    pub fn turn(&self, v: [f32; 2]) -> [f32; 2] {
        [
            v[0] * self.cos - v[1] * self.sin,
            v[0] * self.sin + v[1] * self.cos,
        ]
    }

    pub fn at(&self, p: [f32; 2]) -> [f32; 2] {
        let d = self.turn(p);
        [self.origin[0] + d[0], self.origin[1] + d[1]]
    }
}

/// The queue spots of the house `model` with its middle at `pos` and `front` as the way to
/// its door, nearest to the door first; empty without a queue.
pub fn queue(model: &str, pos: [f32; 2], front: [f32; 2]) -> Vec<[f32; 2]> {
    let Some(h) = house(model) else {
        return Vec::new();
    };
    let frame = Frame::new(h.vorn, front, h.mitte, pos);
    let far = |s: &Spot| (s.pos[0] - h.tuer[0]).hypot(s.pos[2] - h.tuer[1]);
    let mut spots: Vec<&Spot> = h.punkte.iter().filter(|s| s.art == "schlange").collect();
    spots.sort_by(|a, b| far(a).total_cmp(&far(b)));
    let at = |s: &&Spot| frame.at([s.pos[0], s.pos[2]]);
    spots.iter().map(at).collect()
}

/// The places guests of the house `model` are served at: in front of every till, as
/// (x, height, z) of the model, and the way (x, z) the staff looks.
pub fn tills(model: &str) -> Vec<([f32; 3], [f32; 2])> {
    /// From the staff behind the counter to the guest in front of it (m).
    const ACROSS: f32 = 1.6;
    let Some(h) = house(model) else {
        return Vec::new();
    };
    let guest = |s: &Spot| {
        let d = looks(s.rot);
        let [x, y, z] = s.pos;
        ([x + d[0] * ACROSS, y, z + d[1] * ACROSS], d)
    };
    let tills = h.punkte.iter().filter(|s| s.art == "kasse");
    tills.map(guest).collect()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn every_house_has_a_till_and_known_clips() {
        assert_eq!(models().filter(|m| m.starts_with(GROUP)).count(), 11);
        for m in models() {
            assert!(!tills(m).is_empty(), "{m}");
            for s in &house(m).unwrap().punkte {
                for c in &s.clips {
                    assert!(clip(c).is_some_and(|c| c.dauer > 0.0), "{m} {c}");
                }
            }
        }
    }

    #[test]
    fn houses_are_bars_or_clubs() {
        for (m, want) in [
            ("nachtleben/kneipe_ecke", Kind::Bar),
            ("nachtleben/brauhaus", Kind::Bar),
            ("nachtleben/livemusik", Kind::Club),
            ("nachtleben/grossraumdisco", Kind::Club),
            ("nachtleben/techno_club", Kind::Club),
            ("nachtleben/strandbar", Kind::Bar),
            (SHIP, Kind::Club),
        ] {
            assert_eq!(super::super::crowd_venue::classify(m), Some(want), "{m}");
        }
        for m in models() {
            assert!(super::super::crowd_venue::classify(m).is_some(), "{m}");
        }
    }

    /// A turned house: the queue turns with it and starts at the door.
    #[test]
    fn queue_turns_with_the_house() {
        let m = "nachtleben/techno_club";
        let h = house(m).unwrap();
        let plain = queue(m, h.mitte, h.vorn);
        assert_eq!(plain.len(), 9);
        let turned = queue(m, [100.0, 50.0], [-h.vorn[1], h.vorn[0]]);
        for (p, t) in plain.iter().zip(&turned) {
            let d = [p[0] - h.mitte[0], p[1] - h.mitte[1]];
            assert!((t[0] - (100.0 - d[1])).abs() < 0.01, "{t:?}");
            assert!((t[1] - (50.0 + d[0])).abs() < 0.01, "{t:?}");
        }
    }
}
