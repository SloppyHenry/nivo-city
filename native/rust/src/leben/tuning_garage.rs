//! The player's garage: which cars the workshop sells, and swapping between the owned ones.
//!
//! One car is the active one (the plan everyone sees); every other owned car waits in the
//! garage with its own plan. Buying or taking another car puts the active one into the garage.

use std::collections::BTreeMap;

use serde::Serialize;

use super::eigenes_auto::MODELL;
use super::tuning::{Bauplan, kosten};

/// Cars for sale with their price in CR; the first one belongs to everybody.
pub const AUTOS: [(&str, i64); 18] = [
    (MODELL, 0),
    ("car_micro_city", 9_000),
    ("car_city_compact", 12_000),
    ("car_hatchback", 14_000),
    ("car_station_wagon", 18_000),
    ("car_minivan", 20_000),
    ("car_retro_classic", 22_000),
    ("util_pickup_truck", 24_000),
    ("car_city_suv", 26_000),
    ("car_retro_bulli", 28_000),
    ("car_ev_sedan", 32_000),
    ("car_ev_crossover", 34_000),
    ("car_offroad_4x4", 36_000),
    ("car_convertible", 38_000),
    ("car_muscle_v8", 45_000),
    ("car_roadster", 48_000),
    ("car_luxury_sedan", 55_000),
    ("car_neon_coupe", 65_000),
];

/// Biggest rims (inches) that go no deeper into the fender than the factory wheel, in every ride
/// height and at full lock, measured on the models (tools/tuning/radkasten.gd). The other cars
/// end at 21 inches, which were always on sale.
const ZOLL_MAX: [(&str, i64); 11] = [
    (MODELL, 23),
    ("car_micro_city", 24),
    ("car_city_compact", 24),
    ("car_hatchback", 23),
    ("car_retro_classic", 23),
    ("car_retro_bulli", 23),
    ("car_ev_crossover", 23),
    ("car_offroad_4x4", 22),
    ("car_roadster", 23),
    ("car_neon_coupe", 23),
    ("util_pickup_truck", 24),
];

/// Biggest rim size for car type `typ` in inches.
pub fn zoll_max(typ: &str) -> i64 {
    let typ = if typ.is_empty() { MODELL } else { typ };
    ZOLL_MAX.iter().find(|(t, _)| *t == typ).map_or(21, |z| z.1)
}

/// Owned cars that are not the active one: type -> plan.
pub type Garage = BTreeMap<String, Bauplan>;

/// The type of a plan; plans from before the garage are the first car.
pub fn modell(p: &Bauplan) -> &str {
    if p.modell.is_empty() {
        MODELL
    } else {
        &p.modell
    }
}

/// Price of the car type `typ`, `None` if the workshop does not sell it.
pub fn preis(typ: &str) -> Option<i64> {
    let typ = if typ.is_empty() { MODELL } else { typ };
    AUTOS.iter().find(|(t, _)| *t == typ).map(|(_, p)| *p)
}

/// The result of a purchase.
#[derive(Clone, Debug, PartialEq, Serialize)]
pub struct Wechsel {
    pub kosten: i64,
    pub garage: Garage,
}

/// The factory plan of car type `typ`.
pub fn werk(typ: &str) -> Bauplan {
    Bauplan {
        modell: typ.to_string(),
        ..Bauplan::werk()
    }
}

/// Turns the active car `aktiv` into `wunsch`: either parts for the same car, or another car
/// (from the garage for free, else bought), which may already carry new parts.
pub fn wechseln(aktiv: &Bauplan, garage: &Garage, wunsch: &Bauplan) -> Wechsel {
    let neu = modell(wunsch);
    let mut garage = garage.clone();
    if neu == modell(aktiv) {
        garage.remove(neu);
        return Wechsel {
            kosten: kosten(aktiv, wunsch),
            garage,
        };
    }
    let (kauf, basis) = match garage.remove(neu) {
        Some(plan) => (0, plan),
        None => (preis(neu).unwrap_or(0), werk(neu)),
    };
    garage.insert(modell(aktiv).to_string(), aktiv.clone());
    Wechsel {
        kosten: kauf + kosten(&basis, wunsch),
        garage,
    }
}

/// A stored garage without unknown cars and without the active one; each plan knows its type.
pub fn bereinigt(garage: Garage, aktiv: &Bauplan) -> Garage {
    garage
        .into_iter()
        .filter(|(typ, _)| preis(typ).is_some() && !typ.is_empty() && typ != modell(aktiv))
        .map(|(typ, plan)| {
            let plan = Bauplan {
                modell: typ.clone(),
                ..plan
            };
            (typ, plan)
        })
        .collect()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn everybody_starts_with_the_first_car() {
        assert_eq!(modell(&Bauplan::werk()), MODELL);
        assert_eq!(preis(""), Some(0));
        assert_eq!(preis("emg_police_patrol"), None);
    }

    #[test]
    fn buying_a_car_keeps_the_old_one() {
        let alt = Bauplan {
            spoiler: "nc_heck_ducktail".into(),
            ..Bauplan::werk()
        };
        let kauf = wechseln(&alt, &Garage::new(), &werk("car_muscle_v8"));
        assert_eq!(kauf.kosten, 45_000);
        assert_eq!(kauf.garage[MODELL].spoiler, "nc_heck_ducktail");
        let zurueck = wechseln(&werk("car_muscle_v8"), &kauf.garage, &kauf.garage[MODELL]);
        assert_eq!(zurueck.kosten, 0, "owned cars come out for free");
        assert!(zurueck.garage.contains_key("car_muscle_v8"));
        assert!(!zurueck.garage.contains_key(MODELL));
    }

    #[test]
    fn parts_on_a_new_car_are_paid_too() {
        let wunsch = Bauplan {
            haube: "nc_haube_carbon".into(),
            ..werk("car_hatchback")
        };
        let w = wechseln(&Bauplan::werk(), &Garage::new(), &wunsch);
        assert_eq!(w.kosten, 14_000 + 2_300);
    }

    #[test]
    fn a_broken_garage_is_cleaned() {
        let mut g = Garage::new();
        g.insert("ufo".into(), Bauplan::werk());
        g.insert(MODELL.into(), Bauplan::werk());
        g.insert("car_roadster".into(), Bauplan::werk());
        let g = bereinigt(g, &Bauplan::werk());
        assert_eq!(g.len(), 1);
        assert_eq!(g["car_roadster"].modell, "car_roadster");
    }
}
