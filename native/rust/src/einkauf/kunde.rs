//! What a customer carries through the shop, and paying for all of it at once.

use serde_json::Value;

use super::plan::ware;
use crate::leben::Leben;
use crate::leben::geschaeft::{Art, Weigerung, kaufen_bei};
use crate::leben::geschaeft_kasse::{Kasse, stueckpreis};
use crate::leben::moebel_angebot;

/// Pieces one can carry in the hands, over the arm (clothes), in a basket and in a cart.
const HAND: usize = 3;
const ARM: usize = 6;
const KORB: usize = 12;
const WAGEN: usize = 40;
/// Most pieces on the service counter and on the delivery list.
const THEKE: usize = 12;
const LIEFERUNG: usize = 10;

/// One piece taken from compartment `fach`.
#[derive(Clone, Debug, PartialEq)]
pub struct Stueck {
    pub fach: usize,
    pub ware: String,
    /// `hand`, `theke` (lies on the service counter) or `liefern`.
    pub wo: Wo,
    pub gescannt: bool,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Wo {
    Hand,
    Theke,
    Liefern,
}

#[derive(Clone, Debug, Default)]
pub struct Kunde {
    /// "" (hands), `korb` or `wagen`.
    pub korb: String,
    pub stuecke: Vec<Stueck>,
    /// The till the goods lie on.
    pub kasse: Option<usize>,
    pub kabine: Option<usize>,
    /// Time of the last action (server seconds).
    pub zuletzt: f64,
}

impl Kunde {
    /// Whether one more piece fits `wo`.
    pub fn platz(&self, art: &Art, wo: Wo) -> bool {
        let da = self.stuecke.iter().filter(|s| s.wo == wo).count();
        da < match (wo, self.korb.as_str()) {
            (Wo::Theke, _) => THEKE,
            (Wo::Liefern, _) => LIEFERUNG,
            (Wo::Hand, "korb") => KORB,
            (Wo::Hand, "wagen") => WAGEN,
            (Wo::Hand, _) if art.form == "kleidung" => ARM,
            (Wo::Hand, _) => HAND,
        }
    }

    /// Goods and how many of each, in the order they were taken.
    pub fn posten(&self) -> Vec<(String, i64)> {
        let mut out: Vec<(String, i64)> = Vec::new();
        for s in &self.stuecke {
            match out.iter_mut().find(|p| p.0 == s.ware) {
                Some(p) => p.1 += 1,
                None => out.push((s.ware.clone(), 1)),
            }
        }
        out
    }
}

/// A paid basket.
#[derive(Clone, Debug, PartialEq)]
pub struct Bon {
    pub leben: Leben,
    /// Price of everything but the deliveries.
    pub kosten: i64,
    /// The changed figure, if clothes were bought.
    pub avatar: Option<Value>,
    /// Furniture to deliver: part, count, way of buying (`moebel_angebot`), price of all.
    pub lieferung: Vec<(String, i64, String, i64)>,
}

/// Buys `posten` at once in a shop of kind `art`: everything or nothing. Whoever is inside
/// may still pay after closing time.
pub fn bezahlen(
    leben: &Leben,
    art: &Art,
    posten: &[(String, i64)],
    kasse: &Kasse,
    avatar: &Value,
) -> Result<Bon, Weigerung> {
    let mut bon = Bon {
        leben: leben.clone(),
        kosten: 0,
        avatar: None,
        lieferung: Vec::new(),
    };
    let mut bar = kasse.bargeld;
    for (id, menge) in posten {
        let w = ware(art, id).ok_or(Weigerung::WareUnbekannt)?;
        let kosten = if w.art == "moebel" {
            let a = moebel_angebot::angebot(id).ok_or(Weigerung::WareUnbekannt)?;
            let weg = if a.weg == moebel_angebot::ONLINE {
                moebel_angebot::ONLINE
            } else {
                moebel_angebot::GESCHAEFT
            };
            let preis = stueckpreis(w, kasse.prozent) * menge;
            if preis > bar {
                return Err(Weigerung::Leben(crate::leben::Fehler::ZuWenigGeld));
            }
            bon.lieferung.push((id.clone(), *menge, weg.into(), preis));
            preis
        } else {
            let k = Kasse {
                bargeld: bar,
                stunde: art.oeffnet,
                prozent: kasse.prozent,
            };
            let figur = bon.avatar.as_ref().unwrap_or(avatar);
            let kauf = kaufen_bei(&mut bon.leben, &art.id, id, *menge, &k, figur)?;
            if kauf.avatar.is_some() {
                bon.avatar = kauf.avatar;
            }
            bon.kosten += kauf.kosten;
            kauf.kosten
        };
        bar -= kosten;
    }
    Ok(bon)
}

/// The figure `avatar` in the clothes `ids`, whatever they cost and whoever may buy them.
pub fn anprobe(art: &Art, avatar: &Value, ids: impl Iterator<Item = String>) -> Option<Value> {
    let mut leben = Leben::neu(0);
    leben.ruf.ansehen = 100;
    let posten: Vec<_> = ids.map(|id| (id, 1)).collect();
    let bon = bezahlen(&leben, art, &posten, &reich(art), avatar).ok()?;
    Some(bon.avatar.unwrap_or_else(|| avatar.clone()))
}

fn reich(art: &Art) -> Kasse {
    Kasse {
        bargeld: i64::MAX / 4,
        stunde: art.oeffnet,
        prozent: 100,
    }
}

/// Whether the player could take all of `posten` home, money aside: room in the pockets,
/// standing, nothing bought twice.
pub fn probe(
    leben: &Leben,
    art: &Art,
    posten: &[(String, i64)],
    avatar: &Value,
) -> Result<(), Weigerung> {
    bezahlen(leben, art, posten, &reich(art), avatar).map(|_| ())
}
