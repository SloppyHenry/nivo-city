//! What is wrong with a subway; `words` has the texts.

use super::doc::{Doc, Hall, Service, Stretch};
use super::line::Line;
use super::mouths::Mouth;
use super::net::{MIN_PIECE, MIN_RADIUS, Net};
use super::profile::MAX_GRADE;
use super::rooms::{TUNNEL, rooms};
use super::route::{Broken, Route};
use super::shafts::shafts;
use super::site::Site;
use super::timetable::{CAR, Timetable};
use crate::underground::{EARTH, Kind as RoomKind, Room, Rooms};

/// Radius that switches need in m.
const SWITCH_RADIUS: f64 = 100.0;
/// Largest height difference between a station and the street above it in m.
const UNEVEN: f64 = 0.3;
/// Earth between the tunnel and the street in m.
const COVER: f64 = 0.8;
/// Rounding of stored numbers.
const SLACK: f64 = 1e-3;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Kind {
    /// Curve too tight; value = radius.
    Radius = 1,
    /// Too steep; value = grade.
    Grade = 2,
    /// Points too close together or no curve between them; value = distance.
    Piece = 3,
    /// The track ends without a station.
    OpenEnd = 4,
    /// Something else lies here; value = kind of the room.
    Blocked = 5,
    /// Tunnel too close below the ground; value = earth above it.
    Shallow = 6,
    /// Station does not lie right below the street; value = difference.
    Uneven = 7,
    /// No stairs; value = 1 if one platform is reachable.
    NoStairs = 8,
    /// Fewer than two stops.
    FewStops = 9,
    /// No track to the next station; value = its id.
    NoTrack = 10,
    /// The train would have to turn around in a station on the way.
    Turn = 11,
    /// Train longer than the platform; value = its length.
    LongTrain = 12,
    /// Trains come too close to each other; value = next headway in s that works, 0 = none.
    Headway = 13,
    /// Curve where trains change lanes; value = radius.
    Switch = 14,
    /// No line stops here.
    NoLine = 15,
    /// The station (value 0) or its stairs (value 1..4 = a..d) lie in a house.
    House = 16,
    /// Stairs come up on a roadway; value = place 1..4.
    Road = 17,
    /// Station (value 0), stairs (1..4) or tunnel (5) lie in water.
    Water = 18,
}

#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Finding {
    pub kind: Kind,
    pub x: f64,
    pub z: f64,
    /// Station, track or line.
    pub id: u32,
    pub value: f64,
}

fn found(kind: Kind, at: [f64; 2], id: u32, value: f64) -> Finding {
    Finding {
        kind,
        x: at[0],
        z: at[1],
        id,
        value,
    }
}

/// All findings; `site` is what surrounds the subway.
pub fn check(doc: &Doc, site: &Site) -> Vec<Finding> {
    let net = doc.net();
    let mut out = Vec::new();
    for h in &doc.halls {
        hall(doc, h, site, &mut out);
    }
    for t in &doc.stretches {
        stretch(&net, t, site, &mut out);
    }
    for s in &doc.services {
        service(doc, s, &mut out);
    }
    blocked(&net, rooms(doc), &site.others, &mut out);
    out
}

/// A station that lies badly at this place.
pub fn place(h: &Hall, site: &Site, out: &mut Vec<Finding>) {
    let s = &h.station;
    let at = [s.x, s.z];
    match site.hall(s) {
        Mouth::House => out.push(found(Kind::House, at, s.id, 0.0)),
        Mouth::Water => out.push(found(Kind::Water, at, s.id, 0.0)),
        _ => {
            let flat = s.y - super::line::FLAT;
            let ends = [s.end(false).pos(), at, s.end(true).pos()];
            let worst = ends.map(|p| flat - site.surface(p[0], p[1]));
            let worst = worst.into_iter().max_by(|a, b| a.abs().total_cmp(&b.abs()));
            if let Some(d) = worst.filter(|d| d.abs() > UNEVEN) {
                out.push(found(Kind::Uneven, at, s.id, d));
            }
        }
    }
    for q in shafts(h).iter().filter(|q| q.used) {
        let kind = match site.mouth(q) {
            Mouth::Free => continue,
            Mouth::House => Kind::House,
            Mouth::Road => Kind::Road,
            Mouth::Water => Kind::Water,
        };
        out.push(found(kind, [q.x, q.z], s.id, (q.place + 1) as f64));
    }
}

fn hall(doc: &Doc, h: &Hall, site: &Site, out: &mut Vec<Finding>) {
    let s = &h.station;
    let at = [s.x, s.z];
    place(h, site, out);
    // a and c lead to the left platform, b and d to the right one.
    let side = |one: [&str; 2]| h.exits.iter().any(|e| one.contains(&e.as_str()));
    let reached = u8::from(side(["a", "c"])) + u8::from(side(["b", "d"]));
    if reached < 2 {
        out.push(found(Kind::NoStairs, at, s.id, f64::from(reached)));
    }
    if !doc.services.iter().any(|l| l.stops.contains(&s.id)) {
        out.push(found(Kind::NoLine, at, s.id, 0.0));
    }
}

fn stretch(net: &Net, t: &Stretch, site: &Site, out: &mut Vec<Finding>) {
    let id = t.track.id;
    let line = Line::stored(net, &t.track, &t.profile);
    for (i, w) in line.nodes.windows(2).enumerate() {
        let at = [0.5 * (w[0].x + w[1].x), 0.5 * (w[0].z + w[1].z)];
        let far = w[0].dist(w[1].pos());
        let Some(els) = line.pieces[i].as_ref().filter(|_| far > MIN_PIECE - SLACK) else {
            out.push(found(Kind::Piece, at, id, far));
            continue;
        };
        let radius = 1.0 / super::curve::max_curvature(els).max(1e-9);
        if radius < MIN_RADIUS * (1.0 - SLACK) {
            out.push(found(Kind::Radius, at, id, radius));
        }
    }
    let all = (0..line.pieces.len()).flat_map(|i| line.sections(i, 4.0));
    let shallow = all
        .map(|q| (site.surface(q.x, q.z) - q.y - TUNNEL[1], q))
        .min_by(|a, b| a.0.total_cmp(&b.0));
    if let Some((earth, q)) = shallow.filter(|s| s.0 < COVER) {
        if site.is_water(q.x, q.z) {
            out.push(found(Kind::Water, [q.x, q.z], id, 5.0));
        } else {
            out.push(found(Kind::Shallow, [q.x, q.z], id, earth));
        }
    }
    let grade = line.profile.steepest();
    let ends = [line.nodes.first(), line.nodes.last()].map(|n| n.map(|n| n.pos()));
    if let Some(at) = ends[0].filter(|_| grade > MAX_GRADE * (1.0 + SLACK)) {
        out.push(found(Kind::Grade, at, id, grade));
    }
    for (side, at) in [(t.track.a, ends[0]), (t.track.b, ends[1])] {
        if let (None, Some(at)) = (side, at) {
            out.push(found(Kind::OpenEnd, at, id, 0.0));
        }
    }
}

fn service(doc: &Doc, l: &Service, out: &mut Vec<Finding>) {
    let hall = |id: u32| doc.halls.iter().find(|h| h.station.id == id);
    let spot = |id: u32| hall(id).map_or([0.0; 2], |h| [h.station.x, h.station.z]);
    let first = l.stops.first().copied().unwrap_or(0);
    let route = match Route::new(doc, l) {
        Ok(r) => r,
        Err(e) => {
            out.push(match e {
                Broken::Short => found(Kind::FewStops, spot(first), l.id, l.stops.len() as f64),
                Broken::Gap(a, b) => found(Kind::NoTrack, spot(a), l.id, f64::from(b)),
                Broken::Turn(a) => found(Kind::Turn, spot(a), l.id, f64::from(a)),
            });
            return;
        }
    };
    let length = CAR * f64::from(l.cars);
    let short = l.stops.iter().filter_map(|id| hall(*id));
    for h in short.filter(|h| h.station.len < length) {
        out.push(found(Kind::LongTrain, spot(h.station.id), l.id, length));
    }
    for r in route.changes {
        let k = (0..=22).map(|i| route.bend(r[0] + (r[1] - r[0]) * f64::from(i) / 22.0));
        let radius = 1.0 / k.fold(1e-9, f64::max);
        if radius < SWITCH_RADIUS {
            let q = route.spot(0.5 * (r[0] + r[1]), true);
            out.push(found(Kind::Switch, [q.x, q.z], l.id, radius));
        }
    }
    let times = Timetable::new(route, l);
    if let Some(s) = times.conflict() {
        let q = times.route.spot(s, true);
        let next = next_headway(doc, l).unwrap_or(0.0);
        out.push(found(Kind::Headway, [q.x, q.z], l.id, next));
    }
}

/// Next longer time between two trains (whole 10 s) at which none come too close.
fn next_headway(doc: &Doc, l: &Service) -> Option<f64> {
    let first = (l.headway / 10.0).floor() as u32 + 1;
    let all = (first..=60).map(|i| f64::from(10 * i));
    all.into_iter().find(|h| {
        let slower = Service {
            headway: *h,
            ..l.clone()
        };
        let route = Route::new(doc, &slower);
        route.is_ok_and(|r| Timetable::new(r, &slower).conflict().is_none())
    })
}

/// Own rooms against each other and against everything else; one finding per pair.
fn blocked(net: &Net, own: Vec<Room>, others: &Rooms, out: &mut Vec<Finding>) {
    let mut seen = Vec::new();
    let joined = |a: &Room, b: &Room| {
        let (t, s) = match (a.kind, b.kind) {
            (RoomKind::MetroTunnel, RoomKind::MetroStation) => (a.owner, b.owner),
            (RoomKind::MetroStation, RoomKind::MetroTunnel) => (b.owner, a.owner),
            _ => return a.kind == b.kind && a.owner == b.owner,
        };
        let track = net.tracks.iter().find(|x| x.id == t);
        track.is_some_and(|x| [x.a, x.b].iter().flatten().any(|e| e.0 == s))
    };
    for (i, a) in own.iter().enumerate() {
        let near = own[i + 1..].iter().filter(|b| !joined(a, b));
        for b in near.chain(&others.all).filter(|b| b.meets(a, EARTH)) {
            let pair = (a.kind as u8, a.owner, b.kind as u8, b.owner);
            if !seen.contains(&pair) {
                seen.push(pair);
                let value = f64::from(b.kind as i32);
                out.push(found(Kind::Blocked, a.outline.middle(), a.owner, value));
            }
        }
    }
}
