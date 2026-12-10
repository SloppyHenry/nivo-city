//! Small orders from NPC contacts (`npc_auftraege.json`): take one, carry or fetch the items,
//! hand them in for pay. One order at a time; only NPCs in the contact list give orders.

use std::sync::LazyLock;

use serde::{Deserialize, Serialize};
use serde_json::Value;

use super::inventar::{self, Posten};
use super::jobs::Abrechnung;
use super::{Fehler, Leben};

#[derive(Debug, Deserialize, Serialize)]
pub struct AuftragDef {
    pub id: String,
    pub npc: String,
    pub titel: String,
    pub text: String,
    /// Items handed over when the order is taken.
    #[serde(default)]
    pub mitgeben: Vec<Posten>,
    /// Items taken back when the order is handed in.
    pub braucht: Vec<Posten>,
    pub lohn: i64,
    #[serde(default)]
    pub ruf_ansehen: i64,
    #[serde(default)]
    pub ruf_strasse: i64,
    /// Items given on top of the pay.
    #[serde(default)]
    pub belohnung: Vec<Posten>,
}

/// The taken order.
#[derive(Clone, Debug, PartialEq, Serialize)]
pub struct NpcAuftrag {
    pub id: String,
    pub titel: String,
    pub seit: i64,
}

pub static AUFTRAEGE: LazyLock<Vec<AuftragDef>> = LazyLock::new(|| {
    serde_json::from_str(include_str!("npc_auftraege.json"))
        .expect("npc_auftraege.json is checked by the tests")
});

pub fn auftrag(id: &str) -> Option<&'static AuftragDef> {
    AUFTRAEGE.iter().find(|a| a.id == id)
}

/// Orders the player can see: those of NPCs in the contact list.
pub fn angebot(leben: &Leben) -> Vec<&'static AuftragDef> {
    AUFTRAEGE
        .iter()
        .filter(|a| leben.kontakte.iter().any(|k| k.id == a.npc))
        .collect()
}

pub fn annehmen(leben: &mut Leben, id: &str, jetzt: i64) -> Result<(), Fehler> {
    if leben.npc_auftrag.is_some() {
        return Err(Fehler::AuftragLaeuft);
    }
    let def = auftrag(id).ok_or(Fehler::AuftragUnbekannt)?;
    if !angebot(leben).iter().any(|a| a.id == def.id) {
        return Err(Fehler::AuftragUnbekannt);
    }
    if !def.mitgeben.is_empty() {
        inventar::erhalten(leben, &def.mitgeben)?;
    }
    leben.npc_auftrag = Some(NpcAuftrag {
        id: def.id.clone(),
        titel: def.titel.clone(),
        seit: jetzt,
    });
    Ok(())
}

/// Hands the items in; the caller books `lohn` into the wallet.
pub fn abgeben(leben: &mut Leben) -> Result<Abrechnung, Fehler> {
    let id = leben
        .npc_auftrag
        .as_ref()
        .ok_or(Fehler::KeinAuftrag)?
        .id
        .clone();
    let def = auftrag(&id).ok_or(Fehler::AuftragUnbekannt)?;
    let vorher = leben.clone();
    inventar::abgeben(leben, &def.braucht)?;
    if !def.belohnung.is_empty()
        && let Err(e) = inventar::erhalten(leben, &def.belohnung)
    {
        *leben = vorher;
        return Err(e);
    }
    leben.npc_auftrag = None;
    leben.ruf.aendern(def.ruf_ansehen, def.ruf_strasse);
    Ok(Abrechnung {
        job: def.id.clone(),
        lohn: def.lohn,
        voll: true,
    })
}

/// Gives the order back; items handed over for it go back too, as far as they are still there.
pub fn abbrechen(leben: &mut Leben) -> Result<(), Fehler> {
    let laufend = leben.npc_auftrag.take().ok_or(Fehler::KeinAuftrag)?;
    for p in auftrag(&laufend.id).map_or(&[][..], |d| d.mitgeben.as_slice()) {
        let n = inventar::anzahl(leben, &p.id).min(p.anzahl);
        if n > 0 {
            let _ = inventar::abgeben(
                leben,
                &[Posten {
                    id: p.id.clone(),
                    anzahl: n,
                }],
            );
        }
    }
    Ok(())
}

/// Reads a stored order; an unknown one is dropped.
pub fn lesen(v: &Value) -> Option<NpcAuftrag> {
    let a = v.get("npc_auftrag")?;
    let def = auftrag(a.get("id")?.as_str()?)?;
    Some(NpcAuftrag {
        id: def.id.clone(),
        titel: def.titel.clone(),
        seit: a.get("seit").and_then(Value::as_f64).unwrap_or(0.0) as i64,
    })
}

#[cfg(test)]
mod tests {
    use super::super::kontakte::{self, Art};
    use super::*;

    #[test]
    fn data_is_usable() {
        for a in AUFTRAEGE.iter() {
            assert!(kontakte::npc(&a.npc).is_some(), "{}", a.id);
            assert!(a.lohn >= 0 && !a.braucht.is_empty(), "{}", a.id);
            let alle = a.mitgeben.iter().chain(&a.braucht).chain(&a.belohnung);
            for p in alle {
                assert!(
                    inventar::gegenstand(&p.id).is_some() && p.anzahl > 0,
                    "{}",
                    a.id
                );
            }
        }
    }

    #[test]
    fn a_delivery_hands_items_over_and_back() {
        let mut leben = Leben::neu(0);
        annehmen(&mut leben, "pakete_kalle", 5).unwrap();
        assert_eq!(inventar::anzahl(&leben, "paket"), 3);
        assert_eq!(
            annehmen(&mut leben, "leine_paulsen", 6),
            Err(Fehler::AuftragLaeuft)
        );
        let done = abgeben(&mut leben).unwrap();
        assert_eq!((done.lohn, leben.ruf.strassenruf), (35, 1));
        assert!(leben.inventar.is_empty() && leben.npc_auftrag.is_none());
    }

    #[test]
    fn only_contacts_give_orders() {
        let mut leben = Leben::neu(0);
        assert_eq!(
            annehmen(&mut leben, "pommes_bauhof", 0),
            Err(Fehler::AuftragUnbekannt)
        );
        assert_eq!(angebot(&leben).len(), 2);
        kontakte::hinzufuegen(&mut leben, "npc:imbiss_chefin", Art::Npc, 0).unwrap();
        annehmen(&mut leben, "pommes_bauhof", 0).unwrap();
        assert_eq!(abgeben(&mut leben), Err(Fehler::GegenstandFehlt));
        inventar::erhalten(
            &mut leben,
            &[Posten {
                id: "pommes".into(),
                anzahl: 4,
            }],
        )
        .unwrap();
        assert_eq!(abgeben(&mut leben).unwrap().lohn, 30);
        assert_eq!(inventar::anzahl(&leben, "pommes"), 1);
        assert_eq!(inventar::anzahl(&leben, "gutschein"), 1);
    }

    #[test]
    fn giving_up_takes_the_handed_items_back() {
        let mut leben = Leben::neu(0);
        annehmen(&mut leben, "pakete_kalle", 0).unwrap();
        inventar::abgeben(
            &mut leben,
            &[Posten {
                id: "paket".into(),
                anzahl: 1,
            }],
        )
        .unwrap();
        abbrechen(&mut leben).unwrap();
        assert!(leben.inventar.is_empty());
        assert_eq!(abbrechen(&mut leben), Err(Fehler::KeinAuftrag));
        assert_eq!(abgeben(&mut leben), Err(Fehler::KeinAuftrag));
    }

    #[test]
    fn a_stored_order_round_trips() {
        let mut leben = Leben::neu(0);
        annehmen(&mut leben, "leine_paulsen", 77).unwrap();
        let raw = serde_json::to_value(&leben).unwrap();
        assert_eq!(lesen(&raw), leben.npc_auftrag);
        assert_eq!(
            lesen(&serde_json::json!({"npc_auftrag": {"id": "weg"}})),
            None
        );
    }
}
