//! Several homes per player: besides the home they live in, every bought apartment the
//! player uses or keeps empty (`eigentum.rs`, state `selbst`/`leer`) can be furnished.
//! A bought apartment's room model is `wohnung:<address>`; its size comes from the cut of
//! the apartment (`interior/wohnung.rs`). Furnishing is stored per home under a key: the
//! player id for the home, `<player id>|<address>` for a bought one.

use serde_json::Value;

use super::eigentum;
use super::einrichtung_fenster::Loch;
use super::hausraeume;
use super::moebel_katalog::{BODEN_Y, RaumSpec};
use crate::interior::masse::{ALTE_MASSE, MASSE, Masse};
use crate::interior::{ausblick, grundriss, layout, wohnung};

/// Room model prefix of a bought apartment.
pub const PREFIX: &str = "wohnung:";
/// Marker in [`RaumSpec::typ`] for room models made from an address.
pub const TYP_MARKE: &str = "wohnung:";

/// Storage key of the furnishing of `besitzer`'s home `adresse` (`""` = the home they live in).
pub fn schluessel(besitzer: &str, adresse: &str) -> String {
    if adresse.is_empty() {
        besitzer.to_string()
    } else {
        format!("{besitzer}|{adresse}")
    }
}

/// The player a furnishing key belongs to (their furniture storage is shared by all homes).
pub fn spieler_von(schluessel: &str) -> &str {
    schluessel.split('|').next().unwrap_or(schluessel)
}

/// Room model of bought apartment `adresse`.
pub fn typ_von(adresse: &str) -> String {
    if let Some(typ) = hausraeume::typ_von(adresse) {
        return typ;
    }
    format!("{PREFIX}{adresse}")
}

/// Room model of bought apartment `adresse` as the game builds it, at least `breite` ×
/// `tiefe` big (the building's real unit, `InteriorFlatModel`): `wohnung:<adresse>~<b>x<t>`.
#[cfg(test)]
pub fn typ_mit_masse(adresse: &str, breite: f64, tiefe: f64) -> String {
    format!("{PREFIX}{adresse}~{breite:.1}x{tiefe:.1}")
}

/// Address and least size of a bought-apartment room model.
fn teile(typ: &str) -> Option<(&str, f64, f64)> {
    let rest = typ.strip_prefix(PREFIX)?;
    let Some((adresse, masse)) = rest.split_once('~') else {
        return Some((rest, 0.0, 0.0));
    };
    let (b, t) = masse.split_once('x')?;
    let (b, t) = (b.parse::<f64>().ok()?, t.parse::<f64>().ok()?);
    (b.is_finite() && t.is_finite() && (0.0..=40.0).contains(&b) && (0.0..=40.0).contains(&t))
        .then_some((adresse, b, t))
}

/// The floor plan of a bought-apartment room model (`interior/grundriss.rs`).
pub(super) fn plan(typ: &str) -> Option<grundriss::Grundriss> {
    plan_mit(typ, &MASSE)
}

/// The floor plan as it was before the rooms grew (`umbau.rs`).
pub(super) fn plan_alt(typ: &str) -> Option<grundriss::Grundriss> {
    plan_mit(typ, &ALTE_MASSE)
}

fn plan_mit(typ: &str, m: &Masse) -> Option<grundriss::Grundriss> {
    let (adresse, b, t) = teile(typ)?;
    let a = wohnung::adresse(adresse)?;
    Some(grundriss::plan_mit(&wohnung::zuschnitt(&a), b, t, m))
}

/// Room of model `typ` when it names a bought apartment: the floor inside the outer walls
/// of its plan as one room, centred, the entrance on the front wall (−z). The plan's frame
/// has the door wall at z = 0: plan point = room point + (`breite`/2 + wall, `tiefe`/2 + wall).
pub fn raum(typ: &str) -> Option<RaumSpec> {
    if let Some(r) = hausraeume::raum(typ) {
        return Some(r);
    }
    let g = plan(typ)?;
    let breite = g.breite - 2.0 * grundriss::T;
    let tiefe = g.tiefe - 2.0 * grundriss::T;
    Some(RaumSpec {
        typ: TYP_MARKE,
        breite,
        tiefe,
        hoehe: g.hoehe,
        decke: unterseite(&g) - (layout::SLAB - BODEN_Y),
        decke_bis: f64::INFINITY,
        tuer_x: g.tuer_x - g.breite * 0.5,
        tuer_z: -tiefe * 0.5,
    })
}

/// Underside of what lies above the entrance level (ceiling slab or the floor upstairs), in
/// the height of the plan.
fn unterseite(g: &grundriss::Grundriss) -> f64 {
    g.blocks
        .iter()
        .filter(|b| matches!(b.role, layout::CEILING | layout::FLOOR))
        .map(|b| b.min[1])
        .filter(|y| (1.0..=g.hoehe + 0.01).contains(y))
        .fold(g.hoehe, f64::min)
}

/// What is in the way in room `typ`, as floor rectangles `[x0, z0, x1, z1]`.
#[derive(Clone, Debug, Default)]
pub struct Sperren {
    /// For pieces on the floor ([`hindernisse`]).
    pub boden: Vec<[f64; 4]>,
    /// For pieces at the ceiling ([`decken_hindernisse`]).
    pub decke: Vec<[f64; 4]>,
}

pub fn sperren(typ: &str) -> Sperren {
    hausraeume::sperren(typ).unwrap_or_else(|| Sperren {
        boden: hindernisse(typ),
        decke: decken_hindernisse(typ),
    })
}

/// Inner walls of a bought apartment where they reach the ceiling (door lintels too) and the
/// flight of stairs, above which the ceiling is open.
fn decken_hindernisse(typ: &str) -> Vec<[f64; 4]> {
    let Some(g) = plan(typ) else {
        return super::wohnung_waende::feste(typ).decke;
    };
    let (mx, mz) = (g.breite * 0.5, g.tiefe * 0.5);
    let oben = unterseite(&g);
    g.blocks
        .iter()
        .filter(|b| match b.role {
            layout::WALL | layout::PARTITION => b.min[1] < oben - 0.05 && b.max[1] > oben - 0.5,
            layout::FLOOR => b.min[1] > 0.1 && b.min[1] < 1.0,
            _ => false,
        })
        .map(|b| [b.min[0] - mx, b.min[2] - mz, b.max[0] - mx, b.max[2] - mz])
        .collect()
}

/// Inner walls and built-in units of a bought apartment as floor rectangles in room
/// coordinates `[x0, z0, x1, z1]`, else the fixed walls. Furniture must stay clear of them.
pub fn hindernisse(typ: &str) -> Vec<[f64; 4]> {
    if let Some(s) = hausraeume::sperren(typ) {
        return s.boden;
    }
    let Some(g) = plan(typ) else {
        return super::wohnung_waende::feste(typ).boden;
    };
    let (mx, mz) = (g.breite * 0.5, g.tiefe * 0.5);
    let innen = |b: &layout::Block| {
        b.min[0] > grundriss::T - 0.01
            && b.max[0] < g.breite - grundriss::T + 0.01
            && b.min[2] > grundriss::T - 0.01
            && b.max[2] < g.tiefe - grundriss::T + 0.01
    };
    g.blocks
        .iter()
        .filter(|b| {
            matches!(
                b.role,
                layout::WALL | layout::PARTITION | grundriss::MOEBEL | grundriss::KUECHE
            )
        })
        .filter(|b| b.min[1] < 1.0 && b.max[1] > 0.4 && innen(b))
        .map(|b| [b.min[0] - mx, b.min[2] - mz, b.max[0] - mx, b.max[2] - mz])
        .collect()
}

/// Windows of a bought apartment on the storey that can be furnished, in room coordinates.
/// Curtains are the only wall pieces in front of them (`einrichtung_fenster.rs`).
pub fn fenster(typ: &str) -> Vec<Loch> {
    if let Some(l) = hausraeume::loecher(typ) {
        return l;
    }
    let Some(g) = plan(typ) else {
        return Vec::new();
    };
    let unten = g.fenster.iter().filter(|p| p.hoehe[0] < g.hoehe);
    unten
        .map(|p| {
            let (wand, lang) = match p.wand {
                ausblick::VORN => ("-z", g.breite),
                ausblick::HINTEN => ("+z", g.breite),
                ausblick::LINKS => ("-x", g.tiefe),
                _ => ("+x", g.tiefe),
            };
            Loch {
                wand,
                lage: p.lage.map(|v| v - lang * 0.5),
                hoehe: p.hoehe,
            }
        })
        .collect()
}

/// Opening of the entrance door of a bought apartment, like [`fenster`].
pub fn eingang(typ: &str) -> Option<Loch> {
    let g = plan(typ)?;
    let mitte = g.tuer_x - g.breite * 0.5;
    Some(Loch {
        wand: "-z",
        lage: [mitte - g.m.tuer * 0.5, mitte + g.m.tuer * 0.5],
        hoehe: [0.0, layout::SLAB + g.m.tuer_h],
    })
}

/// Whether stored model `alt` is the same bought apartment as `neu` but without its size.
pub fn ohne_masse(alt: &str, neu: &str) -> bool {
    teile(alt).is_some_and(|(a, b, _)| b == 0.0 && neu.starts_with(&format!("{PREFIX}{a}~")))
}

/// Whether `typ` is a bought apartment with the size the game builds it.
pub fn mit_groesse(typ: &str) -> bool {
    teile(typ).is_some_and(|(_, b, _)| b > 0.0) && ist_wohnung(typ)
}

/// Whether `typ` is a valid bought-apartment room model.
pub fn ist_wohnung(typ: &str) -> bool {
    raum(typ).is_some()
}

/// Checks that the player (their `leben` JSON) may furnish `adresse` and returns its room
/// model: they must own it and use it themselves or keep it empty (no tenant inside). `adresse`
/// may name a storey of a house (`hausraeume.rs`).
pub fn einrichtbar(leben: &Value, adresse: &str) -> Result<String, &'static str> {
    let gekauft = hausraeume::haus_von(adresse);
    let e = leben["eigentum"]
        .as_array()
        .into_iter()
        .flatten()
        .find(|e| e["adresse"].as_str() == Some(gekauft))
        .ok_or("Diese Wohnung gehört dir nicht")?;
    match e["stand"].as_str().unwrap_or("") {
        eigentum::SELBST | eigentum::LEER => {}
        _ => return Err("Die Wohnung ist vermietet"),
    }
    let typ = typ_von(adresse);
    if ist_wohnung(&typ) {
        Ok(typ)
    } else {
        Err("Diese Wohnung gibt es nicht")
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;

    const ADR: &str = "altstadt/haus_a@10,20#2.1";

    #[test]
    fn keys_keep_the_home_and_separate_bought_flats() {
        assert_eq!(schluessel("p1", ""), "p1");
        assert_eq!(schluessel("p1", ADR), format!("p1|{ADR}"));
        assert_eq!(spieler_von(&schluessel("p1", ADR)), "p1");
        assert_eq!(spieler_von("p1"), "p1");
    }

    #[test]
    fn a_bought_flat_has_a_room_from_its_cut() {
        let r = raum(&typ_von(ADR)).expect("room");
        assert!(r.breite > 4.0 && r.tiefe > 4.0);
        assert!(r.tuer_x.abs() <= r.breite * 0.5);
        assert!((r.tuer_z + r.tiefe * 0.5).abs() < 1e-9);
        assert!(raum("innen/wohnen/einzimmer").is_none());
        assert!(raum("wohnung:kaputt").is_none());
    }

    #[test]
    fn the_room_follows_the_game_plan_and_knows_its_inner_walls() {
        let small = raum(&typ_von(ADR)).expect("room");
        let big = raum(&typ_mit_masse(ADR, 25.0, 11.0)).expect("room");
        assert!(big.breite > small.breite && (big.breite - (25.0 - 0.4)).abs() < 1e-6);
        assert!(
            !hindernisse(&typ_mit_masse(ADR, 12.0, 11.0)).is_empty(),
            "bath, walls"
        );
        assert!(hindernisse("innen/wohnen/wg_zimmer").is_empty());
        assert!(ohne_masse(&typ_von(ADR), &typ_mit_masse(ADR, 12.0, 11.0)));
        assert!(raum("wohnung:x~1x").is_none());
    }

    #[test]
    fn furniture_keeps_clear_of_inner_walls() {
        use crate::leben::einrichtung::{self, Wohnungen};
        let typ = typ_mit_masse(ADR, 12.0, 11.0);
        let r = hindernisse(&typ)[0];
        let (cx, cz) = ((r[0] + r[2]) * 0.5, (r[1] + r[3]) * 0.5);
        let mut w = Wohnungen::default();
        let key = schluessel("p1", ADR);
        let a = json!({"art": "setzen", "teil": "stuhl_holz", "x": cx, "z": cz});
        let res = einrichtung::anwenden(&mut w, &key, &typ, &a, 10_000);
        assert_eq!(res.err(), Some("Dort steht eine Wand"));
        assert!(w.eintraege[&key].moebel.is_empty(), "nothing stays");
    }

    #[test]
    fn only_own_used_or_empty_flats_can_be_furnished() {
        let leben = json!({"eigentum": [
            {"adresse": ADR, "stand": "selbst"},
            {"adresse": "altstadt/haus_a@10,20#3.1", "stand": "vermietet"},
        ]});
        assert_eq!(einrichtbar(&leben, ADR), Ok(typ_von(ADR)));
        assert!(einrichtbar(&leben, "altstadt/haus_a@10,20#3.1").is_err());
        assert!(einrichtbar(&leben, "altstadt/haus_a@10,20#4.1").is_err());
    }
}
