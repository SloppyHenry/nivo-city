//! All hoists and gates of a map.

use serde::Deserialize;
use serde_json::{Value, json};

use super::device::{Device, Plan};
use super::lift::Lift;
use super::wind::{self, Levers, Names, Rotor};
use crate::parking::barrier::Barrier;

/// Someone calls the hoist from this close to its middle (m, on the ground) …
const REACH: f64 = 5.0;
/// … standing at most this far from the height of a stop or of the cabin.
const REACH_Y: f64 = 3.0;
/// A car this close in front of or behind a boom opens it (m).
const NEAR: f64 = 9.0;
/// Room beside the boom that still counts as the lane (m).
const BESIDE: f64 = 0.6;
/// Below this distance somebody is under the boom (m): half a car, or a person.
const UNDER_CAR: f64 = 3.2;
const UNDER_WALKER: f64 = 1.0;
const DRIVER: &str = "auto";
/// The desk opens the barriers of a gate this close (m) for so long (s).
const GATE_REACH: f64 = 700.0;
const GATE_S: f64 = 20.0;
/// Somebody works a machine from this close to its desk (m).
pub const DESK_REACH: f64 = 3.0;
/// News of the wind turbines go out this often (s); between them the clients count on.
const WIND_NEWS_S: f64 = 8.0;
const TOO_FAR: &str = "Dafür bist du zu weit weg";

#[derive(Clone, Debug, Deserialize)]
struct RawLift {
    at: [f64; 2],
    #[serde(rename = "halte")]
    stops: Vec<f64>,
}

#[derive(Clone, Debug, Deserialize)]
struct RawBoom {
    at: [f64; 2],
    #[serde(rename = "breite_m")]
    width: f64,
}

#[derive(Clone, Debug, Default, Deserialize)]
pub struct Layout {
    #[serde(default, rename = "aufzug")]
    lift: Option<RawLift>,
    #[serde(default, rename = "schranken")]
    booms: Vec<RawBoom>,
    #[serde(default, rename = "geraete")]
    pub devices: Vec<Plan>,
    #[serde(default, rename = "windrad")]
    pub wind: Option<Names>,
}

/// Where a model stands: origin and its x and z axes on the ground.
#[derive(Clone, Copy, Debug, Deserialize)]
pub struct Place {
    pub o: [f64; 3],
    pub x: [f64; 3],
    pub z: [f64; 3],
}

impl Place {
    pub fn local(&self, p: [f64; 3]) -> [f64; 3] {
        let d = [p[0] - self.o[0], p[1] - self.o[1], p[2] - self.o[2]];
        [
            d[0] * self.x[0] + d[2] * self.x[2],
            d[1],
            d[0] * self.z[0] + d[2] * self.z[2],
        ]
    }

    /// Turn of a nacelle here that faces the wind at game second `s`.
    fn wind_side(&self, s: f64) -> f64 {
        wind::direction(s) - self.z[0].atan2(self.z[2])
    }
}

struct Boom {
    at: [f64; 2],
    half: f64,
    barrier: Barrier,
    /// Seconds a desk still holds it open.
    held: f64,
}

struct Site {
    id: String,
    place: Place,
    lift: Option<([f64; 2], Lift)>,
    booms: Vec<Boom>,
    devices: Vec<Device>,
    wind: Option<(Names, Rotor)>,
}

impl Site {
    fn levers(&self, names: &Names) -> Levers {
        let at = |n: &String| {
            (self.devices.iter().find(|d| d.plan.name == *n)).map_or(0, |d| d.to as i64)
        };
        Levers {
            on: at(&names.main) == 1,
            brake: at(&names.brake) == 1,
            feather: at(&names.pitch) == 1,
            yaw: at(&names.yaw),
        }
    }
}

#[derive(Default)]
pub struct Works {
    sites: Vec<Site>,
    changed: bool,
    /// Wind of the weather (0 to 1), the game second, and how old the last news are (s).
    weather: [f64; 2],
    news: f64,
}

impl Works {
    /// Sites keep their state when they are placed again.
    pub fn place(&mut self, list: Vec<(String, Layout, Place)>) {
        let mut old = std::mem::take(&mut self.sites);
        for (id, layout, place) in list {
            let kept = old.iter().position(|s| s.id == id);
            let mut site = match kept {
                Some(i) => old.swap_remove(i),
                None => Site {
                    id,
                    place,
                    wind: layout.wind.map(|names| {
                        let yaw = place.wind_side(self.weather[1]);
                        (names, Rotor::from_list(&[0.0, 0.0, yaw]))
                    }),
                    lift: (layout.lift.filter(|l| !l.stops.is_empty()))
                        .map(|l| (l.at, Lift::new(l.stops))),
                    booms: (layout.booms.iter())
                        .map(|b| Boom {
                            at: b.at,
                            half: b.width * 0.5,
                            barrier: Barrier::default(),
                            held: 0.0,
                        })
                        .collect(),
                    devices: (layout.devices.into_iter())
                        .filter_map(Device::new)
                        .collect(),
                },
            };
            site.place = place;
            self.sites.push(site);
        }
        self.changed = true;
    }

    pub fn len(&self) -> usize {
        self.sites.len()
    }

    /// Empty if it worked, else what to tell the player at `at`.
    pub fn call(&mut self, id: &str, stop: usize, at: [f64; 3]) -> &'static str {
        let Some(site) = self.sites.iter_mut().find(|s| s.id == id) else {
            return "Diesen Aufzug gibt es nicht";
        };
        let p = site.place.local(at);
        let Some((axis, lift)) = site.lift.as_mut() else {
            return "Diesen Aufzug gibt es nicht";
        };
        let flat = (p[0] - axis[0]).hypot(p[2] - axis[1]);
        // Of a figure on dry land the server knows no height: then the place on the map decides.
        let level = p[1].is_nan()
            || (lift.stops.iter().copied())
                .chain([lift.pose().y])
                .any(|y| (y - p[1]).abs() <= REACH_Y);
        // The comparison is turned around so that a broken place (NaN) is refused as well.
        if !(flat <= REACH && level) {
            return TOO_FAR;
        }
        if lift.call(stop) {
            ""
        } else {
            "Diesen Halt gibt es nicht"
        }
    }

    /// Somebody at `at` works a machine: it goes on to its next position. Empty if it worked,
    /// else what to tell the player.
    pub fn work(&mut self, id: &str, name: &str, at: [f64; 3]) -> &'static str {
        const NONE: &str = "Dieses Gerät gibt es nicht";
        let Some(site) = self.sites.iter_mut().find(|s| s.id == id) else {
            return NONE;
        };
        let p = site.place.local(at);
        let Some(i) = site.devices.iter().position(|d| d.plan.name == name) else {
            return NONE;
        };
        let plan = site.devices[i].plan.clone();
        let yaw = site.wind.as_ref().map_or(0.0, |(_, r)| r.yaw);
        let p = if plan.on_nacelle {
            let (sin, cos) = yaw.sin_cos();
            [p[0] * cos - p[2] * sin, p[1], p[0] * sin + p[2] * cos]
        } else {
            p
        };
        let flat = (p[0] - plan.at[0]).hypot(p[2] - plan.at[2]);
        let level = p[1].is_nan() || (p[1] - plan.at[1]).abs() <= REACH_Y;
        if !(flat <= DESK_REACH && level) {
            return TOO_FAR;
        }
        if site.devices[i].moving() {
            return "Einen Moment, da bewegt sich noch etwas";
        }
        let free = |n: &String| (site.devices.iter()).all(|d| d.plan.name != *n || d.at_rest());
        if !plan.lock.as_ref().is_none_or(free) {
            return "Erst muss der andere Kran in die Ruhelage";
        }
        let mut moves = plan.puts.clone();
        if let Some((other, by)) = &plan.pushes {
            let to = (site.devices.iter().find(|d| d.plan.name == *other))
                .map(|d| (d.to, d.further(*by)));
            match to {
                Some((now, next)) if now != next => moves.push((other.clone(), next)),
                _ => return "Weiter geht es nicht",
            }
        }
        let asked = |d: &Device| moves.iter().any(|(n, _)| *n == d.plan.name);
        if site.devices.iter().any(|d| asked(d) && d.moving()) {
            return "Einen Moment, da bewegt sich noch etwas";
        }
        for (other, to) in &moves {
            for d in site.devices.iter_mut().filter(|d| d.plan.name == *other) {
                d.go(*to);
            }
        }
        if let Some((other, to)) = &plan.sets {
            for d in site.devices.iter_mut().filter(|d| d.plan.name == *other) {
                d.go(*to);
            }
        }
        if plan.gates {
            let here = site.place.o;
            self.open_gate(here);
        }
        if let Some(site) = self.sites.iter_mut().find(|s| s.id == id) {
            site.devices[i].next();
        }
        self.changed = true;
        ""
    }

    /// Holds the barriers of the gate nearest to `at` open for a while.
    fn open_gate(&mut self, at: [f64; 3]) {
        let far = |s: &Site| (s.place.o[0] - at[0]).hypot(s.place.o[2] - at[2]);
        let near = (self.sites.iter_mut())
            .filter(|s| !s.booms.is_empty() && far(s) <= GATE_REACH)
            .min_by(|a, b| far(a).total_cmp(&far(b)));
        for boom in near.into_iter().flat_map(|s| s.booms.iter_mut()) {
            boom.held = GATE_S;
        }
    }

    /// Wind of the weather (0 to 1) at game second `s`.
    pub fn weather(&mut self, wind: f64, s: f64) {
        self.weather = [wind, s];
    }

    fn turn(&mut self, dt: f64) {
        let [wind, s] = self.weather;
        self.news += dt.max(0.0);
        for site in &mut self.sites {
            let Some((names, mut rotor)) = site.wind.clone() else {
                continue;
            };
            rotor.step(dt, wind, site.place.wind_side(s), site.levers(&names));
            site.wind = Some((names, rotor));
            self.changed |= self.news >= WIND_NEWS_S;
        }
        if self.news >= WIND_NEWS_S {
            self.news = 0.0;
        }
    }

    pub fn step(&mut self, dt: f64, cars: &[[f64; 3]], walkers: &[[f64; 3]]) {
        self.turn(dt);
        for site in &mut self.sites {
            if let Some((_, lift)) = site.lift.as_mut() {
                self.changed |= lift.step(dt);
            }
            for device in &mut site.devices {
                self.changed |= device.step(dt);
            }
            for boom in &mut site.booms {
                boom.held = (boom.held - dt.max(0.0)).max(0.0);
                let along = |p: &[f64; 3]| {
                    let q = site.place.local(*p);
                    let beside = (q[0] - boom.at[0]).abs() <= boom.half + BESIDE;
                    (beside && (q[1].is_nan() || q[1].abs() < 4.0))
                        .then_some((q[2] - boom.at[1]).abs())
                };
                let closest =
                    |list: &[[f64; 3]]| list.iter().filter_map(along).fold(f64::INFINITY, f64::min);
                let car = closest(cars);
                let under = car <= UNDER_CAR || closest(walkers) <= UNDER_WALKER;
                let was = boom.barrier.wants_open();
                if car <= NEAR || boom.held > 0.0 {
                    boom.barrier.open_for(DRIVER);
                } else {
                    boom.barrier.passed(DRIVER);
                }
                boom.barrier.step(dt, under);
                self.changed |= was != boom.barrier.wants_open();
            }
        }
    }

    pub fn take_changed(&mut self) -> bool {
        std::mem::take(&mut self.changed)
    }

    /// `[{id, von, nach, seit, schranken: [1 = up], geraete: {name: [von, nach, seit]}}]`; `seit` =
    /// seconds since the ride or the move began.
    pub fn view(&self) -> Value {
        (self.sites.iter())
            .map(|s| {
                let (from, to, t) = s
                    .lift
                    .as_ref()
                    .map_or((0, 0, 0.0), |(_, l)| (l.from, l.to, l.t));
                let up: Vec<i64> = s
                    .booms
                    .iter()
                    .map(|b| i64::from(b.barrier.wants_open()))
                    .collect();
                let machines: serde_json::Map<String, Value> = (s.devices.iter())
                    .map(|d| (d.plan.name.clone(), json!([d.from, d.to, d.t])))
                    .collect();
                let mut out = json!({
                    "id": s.id, "von": from, "nach": to, "seit": t,
                    "schranken": up, "geraete": machines,
                });
                if let Some((_, rotor)) = &s.wind {
                    out["wind"] = json!(rotor.list());
                }
                out
            })
            .collect()
    }
}
