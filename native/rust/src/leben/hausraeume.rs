//! Houses that are sold whole and bring their own rooms and furniture: behind the street door lie
//! the rooms of the model, no generated plan. Everybody sees them, the owner puts furniture of
//! their own on every storey, around the furniture that belongs to the house.
//!
//! Every storey is a furnishing of its own. Its address is that of the house with the storey
//! behind a plus sign (`altstadt/haus_erker@1,2#0.5+2`, the ground floor without), its room model
//! `wohnung:<house>+<storey>`. Sizes and what is in the way come from
//! `resources/interiors/hausraeume.json` (written by `tools/dev/innenraum/haus_raeume.gd`).
//!
//! Only the houses of [`FREIGEGEBEN`] are opened like this. The table may hold more of them: every
//! other house keeps its generated plan and the furniture in it.
//!
//! [`umstellen`] turns furnishings of the generated plan into these: all pieces go into the
//! owner's storage, own walls, gaps and wallpapers are paid back. Afterwards the room model names
//! the new rooms, so it happens once.

use std::collections::BTreeMap;
use std::sync::OnceLock;

use serde::{Deserialize, Serialize};

use super::einrichtung::{self as e, WohnungStand, Wohnungen};
use super::einrichtung_fenster::Loch;
use super::moebel_katalog::{BODEN_Y, RaumSpec};
use super::moebel_lager as lager;
use super::wohnung_raum::{self, PREFIX, Sperren, TYP_MARKE};
use crate::interior::ausblick::{self, Ausblick};
use crate::interior::wohnung::{self, Adresse};

/// Houses whose rooms are open. Opening one sends the furniture of its owners into their storage,
/// so no tool adds to this list and no new model gets in by itself: every house is a decision.
pub const FREIGEGEBEN: [&str; 24] = [
    "altstadt/eckhaus_90",
    "altstadt/eckhaus_90_wohnen",
    "altstadt/haus_baecker_wohnen",
    "altstadt/haus_bar_wohnen",
    "altstadt/haus_buch_wohnen",
    "altstadt/haus_durchfahrt",
    "altstadt/haus_erker",
    "altstadt/haus_erker_wohnen",
    "altstadt/haus_fachwerk",
    "altstadt/haus_fachwerk_wohnen",
    "altstadt/haus_hoch",
    "altstadt/haus_hoch_wohnen",
    "altstadt/haus_mansard",
    "altstadt/haus_mansard_wohnen",
    "altstadt/haus_schmal",
    "bahnhofsviertel/pfandhaus_wohnen",
    "chinatown/teehaus_wohnen",
    "hinterhoefe/hinterhaus",
    "kulturmeile/plattenladen_wohnen",
    "slums/huette_anbau",
    "slums/huette_klein",
    "villen/villa_artdeco",
    "villen/villa_backstein",
    "villen/villa_modern",
];

/// Stands between the address of a house and the storey.
pub const EBENE: char = '+';
/// `masse` of these furnishings (`umbau.rs`): a save from before gets a copy on loading.
pub const STAND_MASSE: u64 = 3;
/// Clear height of the rooms (m).
const HOEHE: f64 = 2.5;
/// Upper storeys have no street door to keep free.
const KEINE_TUER: f64 = -1000.0;
const WAENDE: [&str; 4] = ["-x", "+x", "-z", "+z"];

#[derive(Debug, Deserialize)]
struct Etage {
    /// Box of the rooms, x0, z0, x1, z1 in the model.
    rect: [f64; 4],
    /// The same with niches and passages: the facade table counts from there.
    kasten: [f64; 4],
    boden: f64,
    tuer: Option<f64>,
    zu: Vec<[f64; 4]>,
    decke: Vec<[f64; 4]>,
    /// Wall, from, to, lower and upper edge above the floor.
    wand: Vec<(String, f64, f64, f64, f64)>,
}

impl Etage {
    fn mitte(&self) -> [f64; 2] {
        let r = self.rect;
        [(r[0] + r[2]) * 0.5, (r[1] + r[3]) * 0.5]
    }

    fn im_raum(&self, rects: &[[f64; 4]]) -> Vec<[f64; 4]> {
        let [mx, mz] = self.mitte();
        rects
            .iter()
            .map(|r| [r[0] - mx, r[1] - mz, r[2] - mx, r[3] - mz])
            .collect()
    }
}

/// What the new rooms sent away, until the owner walks in and is told.
#[derive(Clone, Debug, Default, PartialEq, Serialize, Deserialize)]
pub struct Umstellung {
    pub moebel: usize,
    pub geld: i64,
}

fn haeuser() -> &'static BTreeMap<String, Vec<Etage>> {
    static ALLE: OnceLock<BTreeMap<String, Vec<Etage>>> = OnceLock::new();
    ALLE.get_or_init(|| {
        let text = include_str!("../../../../resources/interiors/hausraeume.json");
        let alle = serde_json::from_str(text).expect("hausraeume.json is checked by the tests");
        #[cfg(test)]
        let alle = tests::mit_fremdem(alle);
        alle
    })
}

fn etagen(a: &Adresse) -> Option<&'static [Etage]> {
    let modell = a.haus.split('@').next()?;
    if !a.ganz() || !FREIGEGEBEN.contains(&modell) {
        return None;
    }
    haeuser().get(modell).map(Vec::as_slice)
}

/// Address of the house and storey: `a#0.5+2` -> (`a#0.5`, 2).
fn teile(adresse: &str) -> Option<(&str, usize)> {
    match adresse.split_once(EBENE) {
        Some((haus, n)) => Some((haus, n.parse().ok()?)),
        None => Some((adresse, 0)),
    }
}

/// The address of the house without the storey.
pub fn haus_von(adresse: &str) -> &str {
    adresse.split(EBENE).next().unwrap_or(adresse)
}

/// Storeys of the house `adresse` that brings its own rooms, 0 for every other home.
pub fn anzahl(adresse: &str) -> usize {
    wohnung::adresse(haus_von(adresse))
        .and_then(|a| etagen(&a))
        .map_or(0, <[Etage]>::len)
}

/// Room model of `adresse` if it is a storey of such a house.
pub fn typ_von(adresse: &str) -> Option<String> {
    let (haus, n) = teile(adresse)?;
    (n < anzahl(haus)).then(|| format!("{PREFIX}{haus}{EBENE}{n}"))
}

/// Addresses of all storeys of the house `adresse` with their names; empty for other homes.
pub fn ebenen(adresse: &str) -> Vec<(String, String)> {
    (0..anzahl(adresse))
        .map(|n| match n {
            0 => (adresse.to_string(), "Erdgeschoss".to_string()),
            _ => (format!("{adresse}{EBENE}{n}"), format!("{n}. Stock")),
        })
        .collect()
}

fn etage(typ: &str) -> Option<(&'static Etage, &str, usize)> {
    let (haus, n) = typ.strip_prefix(PREFIX)?.split_once(EBENE)?;
    let n = n.parse::<usize>().ok()?;
    let a = wohnung::adresse(haus)?;
    let modell = haus.split('@').next()?;
    Some((etagen(&a)?.get(n)?, modell, n))
}

/// Whether `typ` is a storey of such a house: walls, floors and wallpapers belong to it.
pub fn ist(typ: &str) -> bool {
    etage(typ).is_some()
}

/// Height of the floor and middle of the storey `typ` in the house model: x, y, z.
pub fn ort(typ: &str) -> Option<[f64; 3]> {
    let (g, ..) = etage(typ)?;
    let [x, z] = g.mitte();
    Some([x, g.boden - BODEN_Y, z])
}

pub fn raum(typ: &str) -> Option<RaumSpec> {
    let (g, ..) = etage(typ)?;
    let [x0, z0, x1, z1] = g.rect;
    let tiefe = z1 - z0;
    Some(RaumSpec {
        typ: TYP_MARKE,
        breite: x1 - x0,
        tiefe,
        hoehe: HOEHE,
        decke: BODEN_Y + HOEHE,
        decke_bis: f64::INFINITY,
        tuer_x: g.tuer.map_or(0.0, |x| x - g.mitte()[0]),
        tuer_z: g.tuer.map_or(KEINE_TUER, |_| -tiefe * 0.5),
    })
}

pub fn sperren(typ: &str) -> Option<Sperren> {
    let (g, ..) = etage(typ)?;
    Some(Sperren {
        boden: g.im_raum(&g.zu),
        decke: g.im_raum(&g.decke),
    })
}

/// Where nothing hangs on the outer walls of `typ`: windows, furniture of the house and
/// stretches without a wall.
pub fn loecher(typ: &str) -> Option<Vec<Loch>> {
    let (g, modell, n) = etage(typ)?;
    let mitte = g.mitte();
    let quer = |wand: &str| if wand.ends_with('x') { 1 } else { 0 };
    let mut out: Vec<Loch> = g
        .wand
        .iter()
        .filter_map(|(w, von, bis, y0, y1)| {
            let wand = *WAENDE.iter().find(|k| *k == w)?;
            Some(Loch {
                wand,
                lage: [von - mitte[quer(wand)], bis - mitte[quer(wand)]],
                hoehe: [BODEN_Y + y0, BODEN_Y + y1],
            })
        })
        .collect();
    let fassade = Ausblick::im_modell(modell, 0, 0).map_or(&[][..], |a| a.fenster(n));
    out.extend(fassade.iter().map(|f| {
        let wand = match f.wand {
            ausblick::VORN => "-z",
            ausblick::HINTEN => "+z",
            ausblick::LINKS => "-x",
            _ => "+x",
        };
        let i = quer(wand);
        let (von, lang) = (g.kasten[i], g.kasten[i + 2] - g.kasten[i]);
        Loch {
            wand,
            lage: f.anteil.map(|u| von + u * lang - mitte[i]),
            hoehe: [f.unten, f.unten + f.hoehe].map(|v| BODEN_Y + v * HOEHE),
        }
    }));
    Some(out)
}

/// Furnishings of the generated plan become those of the new rooms, see above. What is up to
/// date stays untouched.
pub fn umstellen(w: &mut Wohnungen) {
    let offen: Vec<String> = w
        .eintraege
        .iter()
        .filter(|(k, s)| soll(k).is_some_and(|t| t.as_deref() != Some(s.typ.as_str())))
        .map(|(k, _)| k.clone())
        .collect();
    for key in offen {
        let Some(mut stand) = w.eintraege.remove(&key) else {
            continue;
        };
        let typ = soll(&key).flatten();
        if let Some(t) = typ.as_ref().filter(|t| nur_umgezogen(&stand.typ, t)) {
            stand.typ.clone_from(t);
            w.eintraege.insert(key, stand);
            continue;
        }
        let spieler = wohnung_raum::spieler_von(&key).to_string();
        let l = w.lager.entry(spieler).or_default();
        let weg = ausraeumen(&stand, l);
        w.lager.retain(|_, l| !l.is_empty());
        let u = w.umstellung.entry(haus_von(&key).to_string()).or_default();
        u.moebel += weg.moebel;
        u.geld += weg.geld;
        if let Some(t) = typ {
            w.eintraege.insert(key, leer(&t, &stand));
        }
    }
}

/// Room model the furnishing under `key` must have: `None` = not our business, `Some(None)` = a
/// storey the house does not have (any more).
fn soll(key: &str) -> Option<Option<String>> {
    let (_, adresse) = key.split_once('|')?;
    match typ_von(adresse) {
        Some(t) => Some(Some(t)),
        None => adresse.contains(EBENE).then_some(None),
    }
}

/// The same storey of the same model at another place (`umzug.rs`).
fn nur_umgezogen(alt: &str, neu: &str) -> bool {
    let gleich = |t: &str| etage(t).map(|(_, modell, n)| (modell.to_string(), n));
    gleich(alt).is_some() && gleich(alt) == gleich(neu)
}

/// Empties `stand` into the storage `l`, however full it is; walls and wallpapers are paid.
fn ausraeumen(stand: &WohnungStand, l: &mut lager::Lager) -> Umstellung {
    let mut geld = stand.waende.iter().map(e::wand_preis).sum::<i64>();
    geld += stand.abriss.len() as i64 * e::ABRISS_PREIS;
    geld += super::einrichtung_flaechen::bezahlt(stand);
    for m in &stand.moebel {
        lager::einlagern_vom_umzug(l, &m.teil, &m.farbe, 1);
    }
    Umstellung {
        moebel: stand.moebel.len(),
        geld,
    }
}

/// The empty storey `typ`; who may visit and the ratings stay.
fn leer(typ: &str, alt: &WohnungStand) -> WohnungStand {
    let mut neu = e::standard_stand(typ);
    neu.rev = alt.rev + 1;
    neu.naechste_id = alt.naechste_id;
    neu.besuch.clone_from(&alt.besuch);
    neu.bewertungen.clone_from(&alt.bewertungen);
    neu
}

#[cfg(test)]
#[path = "hausraeume_tests.rs"]
mod tests;
