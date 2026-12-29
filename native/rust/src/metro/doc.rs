//! The subway as the map stores it (key `ubahn`): lines, stations and tracks. Reading checks
//! everything and collects German messages like `MapValidator`.

use super::curve::Node;
use super::net::{Net, Point, Side, Station, Track};
use super::read::{Reader, list, number, text};
use serde_json::Value;
use std::collections::HashSet;

/// Length of one station module in m.
pub const MODULE: f64 = 16.0;
pub const MAX_LINES: usize = 32;
pub const MAX_STATIONS: usize = 200;
pub const MAX_TRACKS: usize = 400;
pub const MAX_POINTS: usize = 5000;
const KINDS: [&str; 1] = ["flach"];
/// Kinds of trains; `alt` is what maps said before there was a choice, the standard one.
pub const TRAINS: [&str; 4] = ["alt", "stadtbahn", "nachtlinie", "modern"];
const WALLS: [&str; 3] = ["fliesen", "beton", "glas"];
/// Places for stairs: a, b at the start of the axis (left, right), c, d at its end.
const SPOTS: [&str; 4] = ["a", "b", "c", "d"];

#[derive(Clone, Debug, PartialEq)]
pub struct Hall {
    pub station: Station,
    pub name: String,
    pub kind: String,
    pub wall: String,
    /// Used places for stairs.
    pub exits: Vec<String>,
}

#[derive(Clone, Debug, PartialEq)]
pub struct Stretch {
    pub track: Track,
    /// Height supports (distance, rail top), water already considered.
    pub profile: Vec<(f64, f64)>,
}

#[derive(Clone, Debug, PartialEq)]
pub struct Service {
    pub id: u32,
    pub name: String,
    pub color: String,
    /// Stations in order.
    pub stops: Vec<u32>,
    /// Seconds between two trains.
    pub headway: f64,
    pub cars: u32,
    pub train: String,
}

#[derive(Clone, Debug, Default, PartialEq)]
pub struct Doc {
    pub services: Vec<Service>,
    pub halls: Vec<Hall>,
    pub stretches: Vec<Stretch>,
}

impl Doc {
    pub fn parse(json: &str) -> Result<Self, Vec<String>> {
        let v: Value = serde_json::from_str(json).map_err(|e| vec![format!("ubahn: {e}")])?;
        Self::read(&v)
    }

    pub fn read(v: &Value) -> Result<Self, Vec<String>> {
        let mut r = Reader::default();
        if !v.is_object() {
            return Err(vec!["ubahn: Objekt erwartet".into()]);
        }
        let halls: Vec<Hall> = r.items(v, "bahnhoefe", MAX_STATIONS, hall);
        let ids: HashSet<u32> = halls.iter().map(|h| h.station.id).collect();
        let stretches: Vec<Stretch> = r.items(v, "strecken", MAX_TRACKS, stretch);
        let services: Vec<Service> = r.items(v, "linien", MAX_LINES, service);
        r.unique("bahnhoefe", halls.iter().map(|h| h.station.id));
        r.unique("strecken", stretches.iter().map(|t| t.track.id));
        r.unique("linien", services.iter().map(|s| s.id));
        let mut used = HashSet::new();
        for s in stretches.iter().flat_map(|t| [t.track.a, t.track.b]) {
            let Some(side) = s else { continue };
            if !ids.contains(&side.0) {
                r.err(format!("strecken: Bahnhof {} gibt es nicht", side.0));
            } else if !used.insert(side) {
                r.err(format!(
                    "strecken: Bahnhof {} ist doppelt angeschlossen",
                    side.0
                ));
            }
        }
        for id in services.iter().flat_map(|s| &s.stops) {
            if !ids.contains(id) {
                r.err(format!("linien: Bahnhof {id} gibt es nicht"));
            }
        }
        r.done(Self {
            services,
            halls,
            stretches,
        })
    }

    pub fn net(&self) -> Net {
        let stations: Vec<Station> = self.halls.iter().map(|h| h.station.clone()).collect();
        let tracks: Vec<Track> = self.stretches.iter().map(|t| t.track.clone()).collect();
        let ids = stations.iter().map(|s| s.id);
        let next = ids.chain(tracks.iter().map(|t| t.id)).max().unwrap_or(0);
        Net {
            next,
            stations,
            tracks,
        }
    }
}

fn hall(v: &Value) -> Result<Hall, String> {
    let modules = number(v, "module")?;
    if !(2.0..=4.0).contains(&modules) || modules.fract() != 0.0 {
        return Err("module: 2 bis 4".into());
    }
    let mut exits = Vec::new();
    for e in list(v, "aufgaenge", SPOTS.len())? {
        let spot = text(e, "platz")?;
        if !SPOTS.contains(&spot.as_str()) || exits.contains(&spot) || text(e, "art")? != "treppe" {
            return Err("aufgaenge: ungültig oder doppelt".into());
        }
        exits.push(spot);
    }
    Ok(Hall {
        station: Station {
            id: id(v)?,
            x: number(v, "x")?,
            z: number(v, "z")?,
            h: number(v, "h")?,
            y: number(v, "y")?,
            len: modules * MODULE,
        },
        name: text(v, "name")?,
        kind: one_of(v, "art", &KINDS)?,
        wall: one_of(v, "wand", &WALLS)?,
        exits,
    })
}

fn stretch(v: &Value) -> Result<Stretch, String> {
    let points = list(v, "punkte", MAX_POINTS)?
        .iter()
        .map(point)
        .collect::<Option<Vec<Point>>>()
        .ok_or("punkte: [x, z, h, k, y oder null, fest] erwartet")?;
    let pair = |p: &Value| Some((p.get(0)?.as_f64()?, p.get(1)?.as_f64()?));
    let profile = list(v, "profil", MAX_POINTS)?
        .iter()
        .map(pair)
        .collect::<Option<Vec<(f64, f64)>>>()
        .filter(|p| p.len() >= 2 && p.windows(2).all(|w| w[1].0 > w[0].0))
        .ok_or("profil: mindestens zwei Stützen [Weg, Höhe], aufsteigend")?;
    let track = Track {
        id: id(v)?,
        a: side(v, "a")?,
        b: side(v, "b")?,
        points,
    };
    if track.nodes_count() < 2 {
        return Err("weniger als zwei Punkte".into());
    }
    Ok(Stretch { track, profile })
}

fn service(v: &Value) -> Result<Service, String> {
    let stops = list(v, "halte", MAX_STATIONS)?
        .iter()
        .map(|s| whole(s.as_f64()))
        .collect::<Option<Vec<u32>>>()
        .ok_or("halte: Nummern von Bahnhöfen erwartet")?;
    let (headway, cars) = (number(v, "takt")?, number(v, "wagen")?);
    if !(30.0..=3600.0).contains(&headway) {
        return Err("takt: 30 bis 3600 Sekunden".into());
    }
    if !(1.0..=4.0).contains(&cars) || cars.fract() != 0.0 {
        return Err("wagen: 1 bis 4".into());
    }
    let color = text(v, "farbe")?;
    if color.len() != 6 || !color.chars().all(|c| c.is_ascii_hexdigit()) {
        return Err("farbe: sechs Hexziffern erwartet".into());
    }
    Ok(Service {
        id: id(v)?,
        name: text(v, "name")?,
        color,
        stops,
        headway,
        cars: cars as u32,
        train: one_of(v, "zug", &TRAINS)?,
    })
}

fn whole(v: Option<f64>) -> Option<u32> {
    v.filter(|v| v.fract() == 0.0 && (1.0..=1e9).contains(v))
        .map(|v| v as u32)
}

fn id(v: &Value) -> Result<u32, String> {
    whole(v.get("id").and_then(Value::as_f64)).ok_or("id: ganze Zahl ab 1 erwartet".into())
}

fn one_of(v: &Value, key: &str, known: &[&str]) -> Result<String, String> {
    let t = text(v, key)?;
    if known.contains(&t.as_str()) {
        Ok(t)
    } else {
        Err(format!("{key}: nur {}", known.join(", ")))
    }
}

/// Station side `[id, 0 or 1]`; null or missing = open end.
fn side(v: &Value, key: &str) -> Result<Option<Side>, String> {
    let Some(s) = v.get(key).filter(|s| !s.is_null()) else {
        return Ok(None);
    };
    let id = whole(s.get(0).and_then(Value::as_f64));
    let end = s.get(1).and_then(Value::as_f64);
    match (id, end) {
        (Some(id), Some(e)) if e == 0.0 || e == 1.0 => Ok(Some((id, e == 1.0))),
        _ => Err(format!("{key}: [Bahnhof, 0 oder 1] erwartet")),
    }
}

fn point(v: &Value) -> Option<Point> {
    let f = |i: usize| {
        let n = v.get(i).and_then(Value::as_f64);
        n.filter(|n| n.abs() <= super::read::LIMIT)
    };
    let y = v.get(4)?;
    Some(Point {
        node: Node {
            x: f(0)?,
            z: f(1)?,
            h: f(2)?,
            k: f(3)?,
        },
        y: if y.is_null() { None } else { Some(f(4)?) },
        fix: f(5)? != 0.0,
    })
}
