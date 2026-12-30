//! Godot binding (`ParkingNative`): the server keeps one object with the state of all sites.
//! Answers are JSON text; a refused request gives `{"fehler": text}`.

use godot::prelude::*;
use serde_json::{Value, json};

use super::Refusal;
use super::barrier;
use super::occupancy::Wish;
use super::site::{self, Size, Way};
use super::state::{Driver, Event, Parking, Spot};
use super::stay::asked;
use super::ticket::{Funds, Payment};

/// Bays and barriers of the known models, `tools/dev/parking_sites.py` writes it.
static LAYOUTS: std::sync::LazyLock<Value> = std::sync::LazyLock::new(|| {
    serde_json::from_str(include_str!("parking_sites.json")).expect("parking_sites.json")
});

fn text(v: &Value) -> GString {
    GString::from(&v.to_string())
}

/// NaN stands for an unknown height.
fn spot(at: Vector2, y: f64) -> Spot {
    Spot {
        at: [f64::from(at.x), f64::from(at.y)],
        y: y.is_finite().then_some(y),
    }
}

fn answer(res: Result<Payment, Refusal>) -> GString {
    text(&match res {
        Ok(p) => json!({ "fehler": "", "zahlung": p }),
        Err(e) => json!({ "fehler": e.text() }),
    })
}

fn events(list: &[Event]) -> GString {
    if list.is_empty() {
        return GString::new();
    }
    text(&list.iter().map(Event::json).collect())
}

#[derive(GodotClass)]
#[class(init, base = RefCounted)]
pub struct ParkingNative {
    state: Parking,
    who: String,
    car: String,
    funds: Funds,
}

impl ParkingNative {
    /// The driver of [`Self::set_driver`] together with the state.
    fn split(&mut self) -> (&mut Parking, Driver<'_>) {
        let driver = Driver {
            id: &self.who,
            car: &self.car,
            funds: self.funds,
        };
        (&mut self.state, driver)
    }
}

#[godot_api]
impl ParkingNative {
    /// Whether models named `model` ("group/model") have bays.
    #[func]
    fn known(model: GString) -> bool {
        LAYOUTS.get(model.to_string()).is_some()
    }

    /// After this long (s) without an answer of the server the way out opens by itself.
    #[func]
    fn help_seconds() -> f64 {
        barrier::HELP_S
    }

    /// Seconds a boom takes to open or close.
    #[func]
    fn move_seconds() -> f64 {
        barrier::MOVE_S
    }

    /// The sites of the map `[{modell, x, z, o, felder?, anlage?, tarif?}]`: what an entry leaves
    /// out comes from the known layouts. Returns how many there are.
    #[func]
    fn set_sites(&mut self, raw: GString) -> i64 {
        let mut list: Vec<Value> = serde_json::from_str(&raw.to_string()).unwrap_or_default();
        for v in &mut list {
            let model = v["modell"].as_str().unwrap_or("").to_string();
            let known = LAYOUTS.get(&model).and_then(Value::as_object);
            if let (Some(entry), Some(known)) = (v.as_object_mut(), known) {
                for (k, part) in known {
                    entry.entry(k).or_insert_with(|| part.clone());
                }
            }
        }
        self.state
            .set_sites(site::read(&Value::Array(list).to_string()));
        self.state.sites().len() as i64
    }

    /// Who acts in the calls that follow: the player, the car and the money at hand.
    #[func]
    fn set_driver(&mut self, who: GString, car: GString, cash: i64, bank: i64) {
        self.who = who.to_string();
        self.car = car.to_string();
        self.funds = Funds { cash, bank };
    }

    /// The button at the entrance; `size` = length, width, height. `{fehler, zahlung}`.
    #[func]
    fn enter(&mut self, site: GString, at: Vector2, y: f64, size: Vector3, now: f64) -> GString {
        let size = Size {
            length: f64::from(size.x),
            width: f64::from(size.y),
            height: f64::from(size.z),
        };
        let (state, driver) = self.split();
        answer(state.enter(&site.to_string(), &driver, spot(at, y), size, now))
    }

    /// Pays inside, on foot or in the car. `{fehler, zahlung}`.
    #[func]
    fn pay(&mut self, site: GString, at: Vector2, now: f64) -> GString {
        let (state, driver) = self.split();
        answer(state.pay(&site.to_string(), &driver, spot(at, f64::NAN), now))
    }

    /// The button at the way out. `{fehler, zahlung}`.
    #[func]
    fn leave(&mut self, site: GString, at: Vector2, y: f64, now: f64) -> GString {
        let (state, driver) = self.split();
        answer(state.leave(&site.to_string(), &driver, spot(at, y), now))
    }

    /// The car drove from `from` to `to`; "" or the events (`ein`, `aus`).
    #[func]
    fn drive(&mut self, from: Vector2, to: Vector2, y: f64, length: f64, now: f64) -> GString {
        let (state, driver) = self.split();
        let from = [f64::from(from.x), f64::from(from.y)];
        events(&state.drive(&driver, from, spot(to, y), length, now))
    }

    /// `car` was left at `at`; `[site, bay]`, empty outside the bays.
    #[func]
    fn park(
        &mut self,
        car: GString,
        at: Vector2,
        y: f64,
        length: f64,
        now: f64,
    ) -> PackedStringArray {
        match self.state.park(&car.to_string(), spot(at, y), length, now) {
            Some((site, bay)) => PackedStringArray::from(&[(&site).into(), (&bay).into()][..]),
            None => PackedStringArray::new(),
        }
    }

    /// `car` does not exist any more.
    #[func]
    fn gone(&mut self, car: GString) {
        self.state.gone(&car.to_string());
    }

    /// The tow service took the car away. `{fehler, zahlung}`.
    #[func]
    fn towed(&mut self, now: f64) -> GString {
        let (state, driver) = self.split();
        answer(Ok(state.towed(&driver, now)))
    }

    /// Moves the barriers; `walkers` are (x, height, z), an unknown height is NaN. "" or the
    /// events (`umsetzen`).
    #[func]
    fn tick(&mut self, dt: f64, now: f64, walkers: PackedVector3Array) -> GString {
        let walkers: Vec<Spot> = (walkers.as_slice().iter())
            .map(|w| spot(Vector2::new(w.x, w.z), f64::from(w.y)))
            .collect();
        events(&self.state.tick(dt, now, &walkers))
    }

    /// `who` (a city car, a station's vehicle …) takes a bay; "" or why not.
    #[func]
    fn occupy(&mut self, site: GString, bay: GString, who: GString) -> GString {
        let Some(s) = self.state.site(&site.to_string()).cloned() else {
            return Refusal::UnknownSite.text().into();
        };
        let res = (self.state.occupancy).occupy(&s, &bay.to_string(), &who.to_string());
        res.map_or_else(|e| e.text().into(), |()| GString::new())
    }

    /// `[x, z, yaw, height, level]` of bay number `i` of a site, empty if there is none.
    #[func]
    fn bay_place(&self, site: GString, i: i64) -> PackedFloat64Array {
        let site = self.state.site(&site.to_string());
        let bay = site.and_then(|s| s.bays.get(usize::try_from(i).ok()?));
        bay.map_or_else(PackedFloat64Array::new, |b| {
            let yaw = b.out[0].atan2(b.out[1]);
            PackedFloat64Array::from(&[b.at[0], b.at[1], yaw, b.floor, b.level as f64][..])
        })
    }

    /// Whether `car` stands in a bay.
    #[func]
    fn has_bay(&self, car: GString) -> bool {
        self.state.occupancy.bay_of(&car.to_string()).is_some()
    }

    /// `who` leaves its bay; true if it had one.
    #[func]
    fn release(&mut self, who: GString) -> bool {
        self.state.occupancy.release(&who.to_string())
    }

    /// Who stands in a bay, "" for nobody.
    #[func]
    fn occupant(&self, site: GString, bay: GString) -> GString {
        (self
            .state
            .occupancy
            .who(&site.to_string(), &bay.to_string()))
        .map_or_else(GString::new, Into::into)
    }

    /// Free bays; `level` -1000 and `kind` "" mean all.
    #[func]
    fn free_count(&self, site: GString, level: i64, kind: GString) -> i64 {
        let kind = kind.to_string();
        let wish = Wish {
            level: (level != ANY_LEVEL).then_some(level),
            kind: (!kind.is_empty()).then_some(&kind),
            size: None,
        };
        (self.state.site(&site.to_string()))
            .map_or(0, |s| self.state.occupancy.free(s, wish).count() as i64)
    }

    /// `[{id, frei, gesamt, ebenen, schranken}]` for everyone.
    #[func]
    fn view(&self) -> GString {
        text(&self.state.view())
    }

    /// True once after the view changed.
    #[func]
    fn take_changed(&mut self) -> bool {
        self.state.take_changed()
    }

    /// `{anlage, seit, betrag, frei_bis, offen}` of the driver, only `offen` without a ticket.
    #[func]
    fn ticket(&self, now: f64) -> GString {
        text(&self.state.ticket_view(&self.who, &self.car, now))
    }

    /// Names of all sites, in the order of [`Self::set_sites`].
    #[func]
    fn site_names(&self) -> PackedStringArray {
        let names = self.state.sites().iter().map(|s| GString::from(&s.key));
        names.collect()
    }

    /// The barriers of a site, seven numbers each: x, z, direction x, z, width, height of the
    /// ground, 1 on the way out.
    #[func]
    fn gates(&self, site: GString) -> PackedFloat64Array {
        let site = self.state.site(&site.to_string());
        let gates = site.iter().flat_map(|s| &s.gates);
        gates
            .flat_map(|g| {
                let out = f64::from(u8::from(g.way == Way::Out));
                [g.at[0], g.at[1], g.dir[0], g.dir[1], g.width, g.floor, out]
            })
            .collect()
    }

    /// The machine a car at `at` can use: `[site, "ein" | "aus"]`, empty without one.
    #[func]
    fn machine(&self, at: Vector2, y: f64) -> PackedStringArray {
        let spot = spot(at, y);
        let near = self.state.sites().iter().filter(|s| s.near(spot.at));
        for s in near {
            for (way, name) in [(Way::In, "ein"), (Way::Out, "aus")] {
                if s.gates.iter().any(|g| g.way == way) && asked(s, way, spot).is_ok() {
                    return PackedStringArray::from(&[(&s.key).into(), name.into()][..]);
                }
            }
        }
        PackedStringArray::new()
    }

    /// Opening (0 to 1) of a barrier.
    #[func]
    fn opening(&self, site: GString, gate: i64) -> f64 {
        self.state.opening(&site.to_string(), gate.max(0) as usize)
    }

    /// Whether the boom of a barrier is in the way.
    #[func]
    fn blocks(&self, site: GString, gate: i64) -> bool {
        self.state.blocks(&site.to_string(), gate.max(0) as usize)
    }

    /// The state to keep over a restart.
    #[func]
    fn save(&self) -> GString {
        text(&self.state.save())
    }

    #[func]
    fn load(&mut self, raw: GString) {
        let v = serde_json::from_str(&raw.to_string()).unwrap_or(Value::Null);
        self.state.load(&v);
    }
}

const ANY_LEVEL: i64 = -1000;
