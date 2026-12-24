//! The inventory: stacks of items that are data (`gegenstaende.json`).
//!
//! Changes are all or nothing; no client message adds items, only rules such as orders and
//! mini-games do.

use std::sync::LazyLock;

use serde::{Deserialize, Serialize};
use serde_json::Value;

use super::jobs::{Abrechnung, ausruhen};
use super::{Fehler, Leben};

/// Most different stacks a player can carry.
pub const MAX_PLAETZE: usize = 24;

#[derive(Debug, Deserialize, Serialize)]
pub struct GegenstandDef {
    pub id: String,
    pub name: String,
    /// Most pieces in one stack.
    pub stapel: i64,
    /// Sell price in CR per piece (0 = cannot be sold).
    #[serde(default)]
    pub preis: i64,
    /// Product group in the shops ("" = not sold there).
    #[serde(default, skip_serializing_if = "String::is_empty")]
    pub gruppe: String,
    /// Shop price in CR at the normal price level.
    #[serde(default)]
    pub laden: i64,
    /// What using it does; the piece is gone afterwards.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub nutzen: Option<Nutzen>,
    /// How much a present of it pleases a resident (0 = no present).
    #[serde(default)]
    pub geschenk: i64,
}

/// Using an item rests the player: `prozent` more pay for `minuten`.
#[derive(Clone, Debug, Deserialize, Serialize, PartialEq)]
pub struct Nutzen {
    /// `essen`, `trinken`, `pflege`, `heilen` or `lesen`.
    pub art: String,
    pub prozent: i64,
    pub minuten: i64,
}

/// One stack in the inventory; `name` is filled from the data.
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct Posten {
    pub id: String,
    pub anzahl: i64,
}

pub static GEGENSTAENDE: LazyLock<Vec<GegenstandDef>> = LazyLock::new(|| {
    serde_json::from_str(include_str!("gegenstaende.json"))
        .expect("gegenstaende.json is checked by the tests")
});

pub fn gegenstand(id: &str) -> Option<&'static GegenstandDef> {
    GEGENSTAENDE.iter().find(|g| g.id == id)
}

/// How many pieces of `id` the player carries.
pub fn anzahl(leben: &Leben, id: &str) -> i64 {
    leben
        .inventar
        .iter()
        .find(|p| p.id == id)
        .map_or(0, |p| p.anzahl)
}

/// Whether all `posten` fit at once.
fn passt(leben: &Leben, posten: &[Posten]) -> Result<(), Fehler> {
    let mut neu = 0;
    for p in posten {
        let def = gegenstand(&p.id).ok_or(Fehler::GegenstandUnbekannt)?;
        let da = anzahl(leben, &p.id);
        if p.anzahl < 1 || da + p.anzahl > def.stapel {
            return Err(Fehler::InventarVoll);
        }
        neu += usize::from(da == 0);
    }
    if leben.inventar.len() + neu > MAX_PLAETZE {
        return Err(Fehler::InventarVoll);
    }
    Ok(())
}

/// Adds all `posten` or nothing.
pub fn erhalten(leben: &mut Leben, posten: &[Posten]) -> Result<(), Fehler> {
    passt(leben, posten)?;
    for p in posten {
        match leben.inventar.iter_mut().find(|q| q.id == p.id) {
            Some(q) => q.anzahl += p.anzahl,
            None => leben.inventar.push(p.clone()),
        }
    }
    Ok(())
}

/// Removes all `posten` or nothing; empty stacks disappear.
pub fn abgeben(leben: &mut Leben, posten: &[Posten]) -> Result<(), Fehler> {
    if posten
        .iter()
        .any(|p| p.anzahl < 1 || anzahl(leben, &p.id) < p.anzahl)
    {
        return Err(Fehler::GegenstandFehlt);
    }
    for p in posten {
        if let Some(q) = leben.inventar.iter_mut().find(|q| q.id == p.id) {
            q.anzahl -= p.anzahl;
        }
    }
    leben.inventar.retain(|q| q.anzahl > 0);
    Ok(())
}

/// Reads a stored inventory; unknown items and broken stacks are dropped, counts are clamped.
pub fn lesen(v: &Value, leben: &mut Leben) {
    for p in posten(v.get("inventar").unwrap_or(&Value::Null)) {
        let rest = gegenstand(&p.id).map_or(0, |d| d.stapel) - anzahl(leben, &p.id);
        let n = p.anzahl.min(rest);
        if n > 0 {
            let _ = erhalten(
                leben,
                &[Posten {
                    id: p.id,
                    anzahl: n,
                }],
            );
        }
    }
}

/// Stacks from a JSON list as Godot writes it (counts as floats); broken entries are dropped.
pub fn posten(v: &Value) -> Vec<Posten> {
    let liste = v.as_array().map_or(&[][..], Vec::as_slice);
    liste
        .iter()
        .filter_map(|item| {
            let id = item.get("id")?.as_str()?;
            let n = item
                .get("anzahl")?
                .as_f64()
                .filter(|f| f.is_finite() && *f >= 1.0)?;
            gegenstand(id).map(|def| Posten {
                id: def.id.clone(),
                anzahl: (n as i64).min(def.stapel),
            })
        })
        .collect()
}

/// Drops `anzahl` pieces of `id` from the inventory.
pub fn wegwerfen(leben: &mut Leben, id: &str, anzahl: i64) -> Result<(), Fehler> {
    let def = gegenstand(id).ok_or(Fehler::GegenstandUnbekannt)?;
    abgeben(
        leben,
        &[Posten {
            id: def.id.clone(),
            anzahl,
        }],
    )
}

/// Sells `anzahl` pieces of `id` for `def.preis * anzahl` CR.
pub fn verkaufen(leben: &mut Leben, id: &str, anzahl: i64) -> Result<Abrechnung, Fehler> {
    let def = gegenstand(id).ok_or(Fehler::GegenstandUnbekannt)?;
    if def.preis <= 0 {
        return Err(Fehler::GegenstandNichtVerkaeuflich);
    }
    abgeben(
        leben,
        &[Posten {
            id: def.id.clone(),
            anzahl,
        }],
    )?;
    Ok(Abrechnung {
        job: format!("verkauf:{}", def.id),
        lohn: def.preis * anzahl,
        voll: true,
    })
}

/// Uses one piece of `id`: food, drinks, care and reading rest the player.
pub fn benutzen(leben: &mut Leben, id: &str, jetzt: i64) -> Result<(), Fehler> {
    let def = gegenstand(id).ok_or(Fehler::GegenstandUnbekannt)?;
    let nutzen = def.nutzen.as_ref().ok_or(Fehler::GegenstandOhneNutzen)?;
    wegwerfen(leben, id, 1)?;
    ausruhen(leben, nutzen.prozent, nutzen.minuten * 60, jetzt);
    Ok(())
}

/// Adds `name`, `preis`, `nutzen` and `geschenk` to every stack in the list `out[key]`, e.g. of an outgoing inventory.
pub fn beschriften(out: &mut Value, key: &str) {
    let Some(liste) = out.get_mut(key).and_then(Value::as_array_mut) else {
        return;
    };
    for item in liste {
        let id = item.get("id").and_then(Value::as_str).unwrap_or("");
        if let Some(def) = gegenstand(id) {
            item["name"] = Value::from(def.name.as_str());
            item["preis"] = Value::from(def.preis);
            if let Some(n) = &def.nutzen {
                item["nutzen"] = Value::from(n.art.as_str());
            }
            if def.geschenk > 0 {
                item["geschenk"] = Value::from(def.geschenk);
            }
        }
    }
}

#[cfg(test)]
mod tests {
    use serde_json::json;

    use super::*;

    fn p(id: &str, anzahl: i64) -> Posten {
        Posten {
            id: id.into(),
            anzahl,
        }
    }

    #[test]
    fn data_is_usable() {
        for def in GEGENSTAENDE.iter() {
            assert!(def.stapel >= 1 && !def.name.is_empty(), "{}", def.id);
            assert_eq!(def.gruppe.is_empty(), def.laden == 0, "{}", def.id);
            if let Some(n) = &def.nutzen {
                assert!(n.prozent > 0 && n.minuten > 0, "{}", def.id);
            }
        }
        let ids: std::collections::HashSet<_> = GEGENSTAENDE.iter().map(|g| &g.id).collect();
        assert_eq!(ids.len(), GEGENSTAENDE.len());
    }

    #[test]
    fn items_stack_and_leave_again() {
        let mut leben = Leben::neu(0);
        erhalten(&mut leben, &[p("pommes", 2)]).unwrap();
        erhalten(&mut leben, &[p("pommes", 3), p("leine", 1)]).unwrap();
        assert_eq!((anzahl(&leben, "pommes"), leben.inventar.len()), (5, 2));
        abgeben(&mut leben, &[p("pommes", 5)]).unwrap();
        assert_eq!(leben.inventar, vec![p("leine", 1)]);
    }

    #[test]
    fn changes_are_all_or_nothing() {
        let mut leben = Leben::neu(0);
        erhalten(&mut leben, &[p("leine", 1)]).unwrap();
        let vorher = leben.clone();
        assert_eq!(
            erhalten(&mut leben, &[p("pommes", 1), p("leine", 1)]),
            Err(Fehler::InventarVoll)
        );
        assert_eq!(
            abgeben(&mut leben, &[p("leine", 1), p("pommes", 1)]),
            Err(Fehler::GegenstandFehlt)
        );
        assert_eq!(
            erhalten(&mut leben, &[p("raumschiff", 1)]),
            Err(Fehler::GegenstandUnbekannt)
        );
        assert_eq!(
            erhalten(&mut leben, &[p("pommes", 0)]),
            Err(Fehler::InventarVoll)
        );
        assert_eq!(leben, vorher);
    }

    #[test]
    fn the_slots_are_limited() {
        let mut leben = Leben::neu(0);
        // More item kinds than slots may exist; fill the slots with the first ones.
        for def in GEGENSTAENDE.iter().take(MAX_PLAETZE) {
            erhalten(&mut leben, &[p(&def.id, 1)]).unwrap();
        }
        while leben.inventar.len() < MAX_PLAETZE {
            leben.inventar.push(p("x", 1));
        }
        leben.inventar.retain(|q| q.id != "pommes");
        leben.inventar.push(p("y", 1));
        assert_eq!(
            erhalten(&mut leben, &[p("pommes", 1)]),
            Err(Fehler::InventarVoll)
        );
    }

    #[test]
    fn a_stored_inventory_is_read_carefully() {
        let mut leben = Leben::neu(0);
        let raw = json!({"inventar": [
            {"id": "pommes", "anzahl": 4.0}, {"id": "pommes", "anzahl": 40.0},
            {"id": "raumschiff", "anzahl": 1}, {"id": "leine", "anzahl": -3},
            {"anzahl": 2}, 7,
        ]});
        lesen(&raw, &mut leben);
        assert_eq!(leben.inventar, vec![p("pommes", 10)]);
        let mut out = json!({"inventar": [{"id": "pommes", "anzahl": 10}]});
        beschriften(&mut out, "inventar");
        assert_eq!(out["inventar"][0]["name"], "Pommes-Tüte");
        assert_eq!(out["inventar"][0]["preis"], 4);
    }

    #[test]
    fn food_is_eaten_and_rests_the_player() {
        let mut leben = Leben::neu(0);
        erhalten(&mut leben, &[p("apfel", 2), p("schrauben", 1)]).unwrap();
        benutzen(&mut leben, "apfel", 1000).unwrap();
        assert_eq!(anzahl(&leben, "apfel"), 1);
        let e = leben.erholung.unwrap();
        assert_eq!((e.prozent, e.bis), (3, 1000 + 6 * 60));
        let vorher = leben.clone();
        assert_eq!(
            benutzen(&mut leben, "schrauben", 1000),
            Err(Fehler::GegenstandOhneNutzen)
        );
        assert_eq!(
            benutzen(&mut leben, "banane", 1000),
            Err(Fehler::GegenstandFehlt)
        );
        assert_eq!(leben, vorher);
    }

    #[test]
    fn drop_and_sell_items() {
        let mut leben = Leben::neu(0);
        erhalten(&mut leben, &[p("pommes", 3), p("paket", 1)]).unwrap();
        wegwerfen(&mut leben, "pommes", 1).unwrap();
        assert_eq!(anzahl(&leben, "pommes"), 2);
        let sold = verkaufen(&mut leben, "pommes", 2).unwrap();
        assert_eq!(sold.lohn, 8);
        assert_eq!(sold.job, "verkauf:pommes");
        assert_eq!(anzahl(&leben, "pommes"), 0);
        assert_eq!(
            verkaufen(&mut leben, "paket", 1),
            Err(Fehler::GegenstandNichtVerkaeuflich)
        );
        assert_eq!(
            wegwerfen(&mut leben, "pommes", 1),
            Err(Fehler::GegenstandFehlt)
        );
        assert_eq!(
            verkaufen(&mut leben, "raumschiff", 1),
            Err(Fehler::GegenstandUnbekannt)
        );
    }
}
