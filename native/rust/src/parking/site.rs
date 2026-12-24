//! Bays, barriers and price of a parking site, in the model and placed in the world.

use serde::Deserialize;

/// One game hour in seconds of the game clock.
pub const HOUR_S: f64 = 60.0;
/// Most bays and barriers of one site (against broken data).
const MAX_BAYS: usize = 400;
const MAX_BARRIERS: usize = 8;
/// A car whose height is known stands on the level nearest to it, at most this far off.
const LEVEL_REACH: f64 = 1.6;

/// A bay as the models name it (`parkfelder_json`), model frame: x right, z back.
#[derive(Clone, Debug, Deserialize)]
struct RawBay {
    id: String,
    #[serde(default, rename = "etage")]
    level: i64,
    at: [f64; 2],
    #[serde(default = "forward")]
    out: [f64; 2],
    #[serde(default)]
    floor: f64,
    #[serde(rename = "laenge")]
    length: f64,
    #[serde(rename = "breite")]
    width: f64,
    #[serde(default = "open_sky", rename = "hoehe")]
    height: f64,
    #[serde(default = "car", rename = "art")]
    kind: String,
    /// Kept for occupants whose id starts with this (a station's vehicle).
    #[serde(default, rename = "fuer")]
    reserved: String,
}

fn forward() -> [f64; 2] {
    [0.0, -1.0]
}

fn open_sky() -> f64 {
    9.0
}

fn car() -> String {
    "pkw".to_string()
}

#[derive(Clone, Debug, Deserialize)]
struct RawBarrier {
    #[serde(rename = "art")]
    kind: String,
    at: [f64; 2],
    #[serde(rename = "breite_m")]
    width: f64,
    #[serde(default)]
    floor: f64,
}

#[derive(Clone, Debug, Deserialize)]
struct RawLane {
    #[serde(rename = "richtung")]
    dir: [f64; 2],
}

#[derive(Clone, Debug, Default, Deserialize)]
struct RawLanes {
    #[serde(rename = "ein")]
    enter: Option<RawLane>,
    #[serde(rename = "aus")]
    leave: Option<RawLane>,
}

#[derive(Clone, Debug, Default, Deserialize)]
struct RawLayout {
    #[serde(default, rename = "zugelassene_hoehe_m")]
    clearance: Option<f64>,
    #[serde(default, rename = "schranken")]
    barriers: Vec<RawBarrier>,
    #[serde(default, rename = "fahrspuren")]
    lanes: RawLanes,
}

/// Price: free time, then per started hour up to a cap; `entry` is paid once on the way in.
#[derive(Clone, Copy, Debug, PartialEq, Deserialize)]
#[serde(default)]
pub struct Rate {
    #[serde(rename = "frei_s")]
    pub free_s: f64,
    #[serde(rename = "stunde")]
    pub hour: i64,
    #[serde(rename = "hoechstens")]
    pub cap: i64,
    #[serde(rename = "eintritt")]
    pub entry: i64,
}

impl Default for Rate {
    /// Two game hours free, then 1 CR per started hour, 20 CR at most.
    fn default() -> Rate {
        Rate {
            free_s: 2.0 * HOUR_S,
            hour: 1,
            cap: 20,
            entry: 0,
        }
    }
}

impl Rate {
    fn checked(self) -> Rate {
        Rate {
            free_s: if self.free_s.is_finite() {
                self.free_s.max(0.0)
            } else {
                0.0
            },
            hour: self.hour.clamp(0, 1_000),
            cap: self.cap.clamp(0, 10_000),
            entry: self.entry.clamp(0, 10_000),
        }
    }

    /// What `stay` seconds cost by the hour.
    pub fn price(&self, stay: f64) -> i64 {
        let over = stay - self.free_s;
        if !over.is_finite() || over <= 0.0 {
            return 0;
        }
        let hours = (over / HOUR_S).ceil().min(1.0e6) as i64;
        (hours * self.hour).min(self.cap)
    }
}

/// A site as the caller hands it over.
#[derive(Clone, Debug, Deserialize)]
struct RawSite {
    #[serde(rename = "modell")]
    model: String,
    /// Where the model stands: x and z axis of its frame and its origin (x, y, z).
    x: [f64; 3],
    z: [f64; 3],
    o: [f64; 3],
    #[serde(rename = "felder")]
    bays: Vec<RawBay>,
    #[serde(default, rename = "anlage")]
    layout: RawLayout,
    /// Without a price here a site with barriers takes [`Rate::default`], others are free.
    #[serde(default, rename = "tarif")]
    rate: Option<Rate>,
}

/// A bay in the world.
#[derive(Clone, Debug, PartialEq)]
pub struct Bay {
    pub id: String,
    pub level: i64,
    pub at: [f64; 2],
    /// Direction a car leaves in.
    pub out: [f64; 2],
    pub floor: f64,
    pub length: f64,
    pub width: f64,
    pub height: f64,
    pub kind: String,
    pub reserved: String,
}

/// Size of a vehicle.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Size {
    pub length: f64,
    pub width: f64,
    pub height: f64,
}

impl Bay {
    pub fn fits(&self, s: &Size) -> bool {
        s.length <= self.length && s.width <= self.width && s.height <= self.height
    }

    /// Whether a car centred at `p` stands in this bay.
    pub fn holds(&self, p: [f64; 2]) -> bool {
        let d = [p[0] - self.at[0], p[1] - self.at[1]];
        let along = d[0] * self.out[0] + d[1] * self.out[1];
        let across = d[0] * self.out[1] - d[1] * self.out[0];
        along.abs() <= self.length / 2.0 && across.abs() <= self.width / 2.0
    }
}

/// Which way a barrier lets cars through.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Way {
    In,
    Out,
}

/// A barrier in the world.
#[derive(Clone, Debug, PartialEq)]
pub struct Gate {
    pub way: Way,
    pub at: [f64; 2],
    /// Direction cars pass it in.
    pub dir: [f64; 2],
    pub width: f64,
    pub floor: f64,
}

impl Gate {
    /// Position of `p` along the lane (0 = under the boom, negative = before it); None beside it.
    pub fn along(&self, p: [f64; 2]) -> Option<f64> {
        let d = [p[0] - self.at[0], p[1] - self.at[1]];
        let across = d[0] * self.dir[1] - d[1] * self.dir[0];
        (across.abs() <= self.width / 2.0 + 0.5).then_some(d[0] * self.dir[0] + d[1] * self.dir[1])
    }

    /// False if the height is known and belongs to another level.
    pub fn on_level(&self, y: Option<f64>) -> bool {
        y.is_none_or(|y| (y - self.floor).abs() <= LEVEL_REACH)
    }
}

/// A site in the world.
#[derive(Clone, Debug, PartialEq)]
pub struct Site {
    pub key: String,
    pub model: String,
    pub at: [f64; 2],
    /// Everything of the site lies within this distance of `at`.
    pub reach: f64,
    pub clearance: Option<f64>,
    pub bays: Vec<Bay>,
    pub gates: Vec<Gate>,
    pub rate: Option<Rate>,
}

/// Tenths of a metre, so that rounding noise never makes another site of it.
fn tenth(v: f64) -> f64 {
    let r = (v * 10.0).round() / 10.0;
    if r == 0.0 { 0.0 } else { r }
}

fn unit(d: [f64; 2]) -> Option<[f64; 2]> {
    let l = d[0].hypot(d[1]);
    (l.is_finite() && l > 1.0e-6).then(|| [d[0] / l, d[1] / l])
}

impl RawSite {
    fn point(&self, p: [f64; 2]) -> [f64; 2] {
        let d = self.turned(p);
        [self.o[0] + d[0], self.o[2] + d[1]]
    }

    fn turned(&self, d: [f64; 2]) -> [f64; 2] {
        [
            self.x[0] * d[0] + self.z[0] * d[1],
            self.x[2] * d[0] + self.z[2] * d[1],
        ]
    }

    fn placed(&self) -> Option<Site> {
        let numbers = self.x.iter().chain(&self.z).chain(&self.o);
        if self.model.is_empty() || !numbers.clone().all(|v| v.is_finite()) {
            return None;
        }
        let bays: Vec<Bay> = self
            .bays
            .iter()
            .take(MAX_BAYS)
            .filter_map(|b| self.bay(b))
            .collect();
        let gates: Vec<Gate> = (self.layout.barriers.iter().take(MAX_BARRIERS))
            .filter_map(|b| self.gate(b))
            .collect();
        let at = [self.o[0], self.o[2]];
        let far = |p: &[f64; 2]| (p[0] - at[0]).hypot(p[1] - at[1]);
        let reach = (bays.iter().map(|b| far(&b.at)))
            .chain(gates.iter().map(|g| far(&g.at)))
            .fold(0.0, f64::max);
        let rate = self.rate.map(Rate::checked);
        Some(Site {
            key: format!("{}@{},{}", self.model, tenth(at[0]), tenth(at[1])),
            model: self.model.clone(),
            at,
            reach: reach + 25.0,
            clearance: self.layout.clearance.filter(|c| c.is_finite() && *c > 0.0),
            rate: rate.or_else(|| (!gates.is_empty()).then(Rate::default)),
            bays,
            gates,
        })
    }

    fn bay(&self, b: &RawBay) -> Option<Bay> {
        let sizes = [b.length, b.width, b.height, b.floor, b.at[0], b.at[1]];
        if b.id.is_empty() || !sizes.iter().all(|v| v.is_finite()) {
            return None;
        }
        Some(Bay {
            id: b.id.clone(),
            level: b.level,
            at: self.point(b.at),
            out: unit(self.turned(b.out))?,
            floor: self.o[1] + b.floor,
            length: b.length,
            width: b.width,
            height: b.height,
            kind: b.kind.clone(),
            reserved: b.reserved.clone(),
        })
    }

    fn gate(&self, b: &RawBarrier) -> Option<Gate> {
        let (way, lane) = match b.kind.as_str() {
            "ein" => (Way::In, self.layout.lanes.enter.as_ref()?),
            "aus" => (Way::Out, self.layout.lanes.leave.as_ref()?),
            _ => return None,
        };
        let numbers = [b.width, b.floor, b.at[0], b.at[1]];
        numbers.iter().all(|v| v.is_finite()).then_some(())?;
        Some(Gate {
            way,
            at: self.point(b.at),
            dir: unit(self.turned(lane.dir))?,
            width: b.width,
            floor: self.o[1] + b.floor,
        })
    }
}

/// Sites from their JSON list. One broken entry does not cost the others; of two sites at the
/// same place only the first counts.
pub fn read(text: &str) -> Vec<Site> {
    let list: Vec<serde_json::Value> = serde_json::from_str(text).unwrap_or_default();
    let mut out: Vec<Site> = Vec::new();
    for v in list {
        let site = serde_json::from_value::<RawSite>(v)
            .ok()
            .and_then(|r| r.placed());
        if let Some(s) = site
            && out.iter().all(|o| o.key != s.key)
        {
            out.push(s);
        }
    }
    out
}

impl Site {
    pub fn bay(&self, id: &str) -> Option<&Bay> {
        self.bays.iter().find(|b| b.id == id)
    }

    /// Bay with a car centred at `p` in it. Decks lie above each other: without a height the
    /// answer is None where more than one level has a bay there.
    pub fn bay_at(&self, p: [f64; 2], y: Option<f64>) -> Option<&Bay> {
        let mut hits = self.bays.iter().filter(|b| b.holds(p));
        match y {
            Some(y) => hits
                .filter(|b| (b.floor - y).abs() <= LEVEL_REACH)
                .min_by(|a, b| (a.floor - y).abs().total_cmp(&(b.floor - y).abs())),
            None => hits.next().filter(|_| hits.next().is_none()),
        }
    }

    pub fn near(&self, p: [f64; 2]) -> bool {
        (p[0] - self.at[0]).hypot(p[1] - self.at[1]) <= self.reach
    }
}
