//! Lines of the subway, and taking things out again.

use crate::map::Map;
use crate::metro::check;
use crate::metro::doc::Service;
use crate::subway;
use crate::subway_build::Work;
use crate::subway_words::{self, finding};
use serde_json::{Value, json};

/// New values of a line; None = as it is or automatic.
#[derive(Default)]
pub struct LineWish {
    pub name: Option<String>,
    pub color: Option<String>,
    pub stops: Option<Vec<u32>>,
    pub headway: Option<f64>,
    pub cars: Option<u32>,
    pub train: Option<String>,
}

pub fn line_set(map: &mut Map, id: Option<u32>, c: LineWish) -> Result<Value, String> {
    let mut w = Work::new(map)?;
    for s in c.stops.iter().flatten() {
        w.known(*s)?;
    }
    let id = match id {
        Some(id) => id,
        None => {
            let stops = c.stops.clone().filter(|s| s.len() >= 2);
            let stops = stops.ok_or("a new line needs stops: at least two station ids in order")?;
            w.doc.start(stops).ok_or("too many lines")?
        }
    };
    let most = c.stops.as_ref().map(|s| w.doc.most_cars(s));
    let known = |l: &&mut Service| l.id == id;
    let Some(l) = w.doc.services.iter_mut().find(known) else {
        return Err(format!("no line {id}; metro_info lists them"));
    };
    if let Some(s) = c.stops {
        l.stops = s;
    }
    if let Some(n) = c.name {
        l.name = n.chars().take(100).collect();
    }
    l.color = c.color.unwrap_or(std::mem::take(&mut l.color));
    l.train = c.train.unwrap_or(std::mem::take(&mut l.train));
    l.headway = c.headway.unwrap_or(l.headway);
    l.cars = c
        .cars
        .or(most.map(|m| m.min(l.cars.max(1))))
        .unwrap_or(l.cars);
    let out = json!({"line": subway_words::line(l)});
    w.finish(map, "line not set", out)
}

/// Takes out a station (its neighbours are joined if possible), a track or a line.
pub fn remove(map: &mut Map, kind: &str, id: u32) -> Result<Value, String> {
    let doc = subway::read(map)?;
    let gone = || format!("no {kind} {id}; metro_info lists them");
    let mut net = doc.net();
    let site = subway::site(map);
    let mut out = doc.clone();
    match kind {
        "station" => {
            net.station(id).ok_or_else(gone)?;
            net.remove_station(id, &site);
            out = doc.merged(&net, &site);
        }
        "track" => {
            let n = net.tracks.len();
            net.tracks.retain(|t| t.id != id);
            if net.tracks.len() == n {
                return Err(gone());
            }
            out = doc.merged(&net, &site);
        }
        _ => {
            out.services.retain(|l| l.id != id);
            if out.services.len() == doc.services.len() {
                return Err(gone());
            }
        }
    }
    subway::store(map, &out);
    // Building steps are refused, removing never is: what is left open is only told.
    let found = check::check(&out, &site);
    Ok(
        json!({"removed": format!("{kind} {id}"), "subway": subway_words::overview(&out),
        "findings": found.iter().map(|f| finding(&out, f)).collect::<Vec<_>>()}),
    )
}
