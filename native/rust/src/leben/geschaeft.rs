//! Shops of the city (ramen bar, grocery, fashion, records, hairdresser, pet supplies and
//! vending machines): one data-driven catalog (`geschaefte.json`) and one purchase rule.
//!
//! Not the phone's app store (`laden.rs`). Pure logic without Godot types (`cargo test`): the
//! server checks every purchase here, the caller books `kosten` from the cash and stores the
//! changed avatar. Where shops stand is decided in `geschaeft_ort.rs`.

use std::sync::LazyLock;

use serde::{Deserialize, Serialize};
use serde_json::Value;

use super::geschaeft_figur::{ablegen, anziehen, traegt};
#[cfg(test)]
use super::geschaeft_kasse::PROZENT_NORMAL;
use super::geschaeft_kasse::{Kasse, stueckpreis};
use super::inventar::{self, Posten};
use super::moebel_angebot;
use super::musik;
use super::{Fehler, Leben};

/// Most owned unique goods (clothes, records) kept in `sammlung`.
pub const MAX_SAMMLUNG: usize = 200;

/// One good on a shelf.
#[derive(Clone, Debug, Deserialize, Serialize, PartialEq)]
pub struct Ware {
    pub id: String,
    /// `gegenstand`, `verzehr` (eaten or drunk at the counter), `kleidung`, `friseur` or
    /// `platte`.
    pub art: String,
    /// Filled from `gegenstaende.json` for items.
    #[serde(default)]
    pub name: String,
    /// CR per piece.
    pub preis: i64,
    /// Avatar part `[slot, id]` to put on; the slots `outfit` (a whole 3D outfit) and
    /// `accessoire` (worn beside the others) are no parts of their own.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub teil: Option<(String, String)>,
    /// Avatar colour `[role, index]` to set.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub farbe: Option<(String, i64)>,
    /// Further colours that belong to it.
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub farben: Vec<(String, i64)>,
    /// Lowest standing that may buy it.
    #[serde(default)]
    pub ansehen: i64,
    /// Most pieces per purchase (stack size for items, else 1).
    #[serde(default)]
    pub max: i64,
}

/// One kind of shop.
#[derive(Clone, Debug, Deserialize, Serialize, PartialEq)]
pub struct Art {
    pub id: String,
    pub name: String,
    /// Text of the neon sign over the door ("" for vending machines).
    pub schild: String,
    /// Opening hours in game hours; equal means always open, past midnight is allowed.
    pub oeffnet: f64,
    pub schliesst: f64,
    /// How many shops of this kind a city gets at most (vending machines: see
    /// `geschaeft_ort.rs`).
    pub anzahl: usize,
    /// Parts of model names that fit this kind, best first.
    pub modelle: Vec<String>,
    pub sortiment: Vec<Ware>,
}

#[derive(Debug, Deserialize)]
struct Datei {
    platten_preis: i64,
    arten: Vec<Art>,
}

/// Kind of the vending machines.
pub const AUTOMAT: &str = "automat";
/// Kinds at the counters of the pubs and clubs (`sim/nightlife.rs`).
pub const BAR: &str = "bar";
pub const CLUB: &str = "club";
/// Kind whose goods are the records of the radio stations.
pub const PLATTEN: &str = "schallplatten";
/// Kind whose goods are the furniture of the shop way (`moebel_angebot.rs`); bought
/// through the apartment rules into the furniture storage, not into `leben`.
pub const MOEBEL: &str = "moebel";

/// All kinds with resolved goods (names, stack limits, records from the music catalog).
pub static ARTEN: LazyLock<Vec<Art>> = LazyLock::new(|| {
    let datei: Datei = serde_json::from_str(include_str!("geschaefte.json"))
        .expect("geschaefte.json is checked by the tests");
    let mut arten = datei.arten;
    for art in &mut arten {
        if art.id == PLATTEN {
            art.sortiment.extend(platten(datei.platten_preis));
        }
        if art.id == MOEBEL {
            art.sortiment.extend(moebel());
        }
        for w in &mut art.sortiment {
            if w.art == "moebel" {
                continue;
            }
            if w.art == "gegenstand" {
                if let Some(def) = inventar::gegenstand(&w.id) {
                    w.name = def.name.clone();
                    w.max = def.stapel;
                }
            } else {
                w.max = 1;
                if w.art == "verzehr"
                    && w.name.is_empty()
                    && let Some(def) = inventar::gegenstand(&w.id)
                {
                    w.name = def.name.clone();
                }
            }
        }
    }
    arten
});

/// One record per radio station, so the shop always matches the radio.
fn platten(preis: i64) -> Vec<Ware> {
    musik::KATALOG
        .sender
        .iter()
        .map(|s| Ware {
            id: format!("platte_{}", s.id),
            art: "platte".into(),
            name: format!("LP {} ({})", s.name, s.genre),
            preis,
            teil: None,
            farbe: None,
            farben: Vec::new(),
            ansehen: 0,
            max: 1,
        })
        .collect()
}

/// The furniture sold in the shop, at catalog prices.
fn moebel() -> Vec<Ware> {
    moebel_angebot::angebote(moebel_angebot::GESCHAEFT)
        .into_iter()
        .map(|a| Ware {
            id: a.teil,
            art: "moebel".into(),
            name: a.name,
            preis: a.preis,
            teil: None,
            farbe: None,
            farben: Vec::new(),
            ansehen: 0,
            max: moebel_angebot::max_menge(),
        })
        .collect()
}

pub fn art(id: &str) -> Option<&'static Art> {
    ARTEN.iter().find(|a| a.id == id)
}

/// Whether a shop with hours `oeffnet`..`schliesst` is open at game hour `stunde`.
pub fn offen(art: &Art, stunde: f64) -> bool {
    let (a, b, h) = (art.oeffnet, art.schliesst, stunde.rem_euclid(24.0));
    if (a - b).abs() < 1e-9 || (a == 0.0 && b == 24.0) {
        return true;
    }
    if a < b {
        h >= a && h < b
    } else {
        h >= a || h < b
    }
}

/// Why a purchase was refused; [`Weigerung::text`] is shown to the player.
#[derive(Clone, Debug, PartialEq)]
pub enum Weigerung {
    LadenUnbekannt,
    WareUnbekannt,
    Geschlossen(i64, i64),
    MengeFalsch,
    SchonGekauft,
    TraegstDuSchon,
    FigurFehlt,
    Leben(Fehler),
}

impl Weigerung {
    pub fn text(&self) -> String {
        match self {
            Weigerung::LadenUnbekannt => "Diesen Laden gibt es nicht".into(),
            Weigerung::WareUnbekannt => "Das gibt es hier nicht".into(),
            Weigerung::Geschlossen(a, b) => {
                format!("Geschlossen. Geöffnet von {a} bis {b} Uhr")
            }
            Weigerung::MengeFalsch => "Diese Menge geht nicht".into(),
            Weigerung::SchonGekauft => "Das hast du schon".into(),
            Weigerung::TraegstDuSchon => "Das trägst du schon".into(),
            Weigerung::FigurFehlt => "Deine Figur lässt sich gerade nicht ändern".into(),
            Weigerung::Leben(f) => f.text().into(),
        }
    }
}

/// A purchase that went through.
#[derive(Clone, Debug, PartialEq, Serialize)]
pub struct Kauf {
    /// CR to book from the cash (0 for putting on owned clothes again).
    pub kosten: i64,
    /// The changed avatar profile, if the purchase changes the figure.
    pub avatar: Option<Value>,
    /// Receipt line for the player.
    pub text: String,
}

/// [`kaufen_bei`] at normal prices.
#[cfg(test)]
pub fn kaufen(
    leben: &mut Leben,
    art_id: &str,
    ware_id: &str,
    menge: i64,
    bargeld: i64,
    stunde: f64,
    avatar: &Value,
) -> Result<Kauf, Weigerung> {
    let kasse = Kasse {
        bargeld,
        stunde,
        prozent: PROZENT_NORMAL,
    };
    kaufen_bei(leben, art_id, ware_id, menge, &kasse, avatar)
}

/// Buys `menge` of `ware_id` in a shop of kind `art_id`; `avatar` is the full avatar profile
/// (`AvatarConfig.to_dict`). All or nothing: on an error `leben` stays as it was.
pub fn kaufen_bei(
    leben: &mut Leben,
    art_id: &str,
    ware_id: &str,
    menge: i64,
    kasse: &Kasse,
    avatar: &Value,
) -> Result<Kauf, Weigerung> {
    let (bargeld, stunde) = (kasse.bargeld, kasse.stunde);
    let art = art(art_id).ok_or(Weigerung::LadenUnbekannt)?;
    let ware = art
        .sortiment
        .iter()
        .find(|w| w.id == ware_id)
        .ok_or(Weigerung::WareUnbekannt)?;
    if !offen(art, stunde) {
        return Err(Weigerung::Geschlossen(
            art.oeffnet as i64,
            art.schliesst as i64,
        ));
    }
    if menge < 1 || menge > ware.max {
        return Err(Weigerung::MengeFalsch);
    }
    if ware.art == "moebel" {
        // Furniture goes into the storage through the apartment rules (`moebel_angebot.rs`).
        return Err(Weigerung::WareUnbekannt);
    }
    if leben.ruf.ansehen < ware.ansehen {
        return Err(Weigerung::Leben(Fehler::AnsehenZuNiedrig));
    }
    let besitzt = leben.sammlung.iter().any(|s| s == &ware.id);
    let kosten = if ware.art == "kleidung" && besitzt {
        0
    } else {
        stueckpreis(ware, kasse.prozent) * menge
    };
    if kosten > bargeld {
        return Err(Weigerung::Leben(Fehler::ZuWenigGeld));
    }
    let mut neu = None;
    let mut abgelegt = false;
    match ware.art.as_str() {
        "gegenstand" => inventar::erhalten(
            leben,
            &[Posten {
                id: ware.id.clone(),
                anzahl: menge,
            }],
        )
        .map_err(Weigerung::Leben)?,
        // Consumed on the spot, nothing to carry.
        "verzehr" => {}
        "platte" if besitzt => return Err(Weigerung::SchonGekauft),
        "platte" => sammeln(leben, &ware.id)?,
        _ => {
            let figur = if besitzt && traegt(avatar, ware) {
                abgelegt = true;
                ablegen(avatar, ware)
            } else {
                anziehen(avatar, ware)?
            };
            if ware.art == "kleidung" && !besitzt {
                sammeln(leben, &ware.id)?;
            }
            neu = Some(figur);
        }
    }
    let text = match (ware.art.as_str(), kosten) {
        ("kleidung", 0) if abgelegt => format!("{} abgelegt", ware.name),
        ("kleidung", 0) => format!("{} angezogen", ware.name),
        ("gegenstand", _) => format!("{} × {} für {} Gelt", menge, ware.name, kosten),
        _ => format!("{} für {} Gelt", ware.name, kosten),
    };
    Ok(Kauf {
        kosten,
        avatar: neu,
        text,
    })
}

fn sammeln(leben: &mut Leben, id: &str) -> Result<(), Weigerung> {
    if leben.sammlung.len() >= MAX_SAMMLUNG {
        return Err(Weigerung::Leben(Fehler::InventarVoll));
    }
    leben.sammlung.push(id.to_string());
    Ok(())
}

/// Reads the owned unique goods of a stored `leben`; unknown ids and doubles are dropped.
pub fn lesen(v: &Value, leben: &mut Leben) {
    let liste = v.get("sammlung").and_then(Value::as_array);
    for id in liste.into_iter().flatten().filter_map(Value::as_str) {
        let bekannt = ARTEN
            .iter()
            .flat_map(|a| a.sortiment.iter())
            .any(|w| w.id == id && (w.art == "kleidung" || w.art == "platte"));
        if bekannt && !leben.sammlung.iter().any(|s| s == id) {
            let _ = sammeln(leben, id);
        }
    }
}
