//! Contacts: other players and NPCs (`kontakte.json`).

use std::sync::LazyLock;

use serde::{Deserialize, Serialize};

use super::{Fehler, Leben};

pub const MAX_KONTAKTE: usize = 100;

#[derive(Debug, Deserialize)]
pub struct NpcDef {
    pub id: String,
    pub name: String,
    /// `haendler`, `tierarzt` or `auftraggeber`.
    pub rolle: String,
    /// New players know this one already.
    #[serde(default)]
    pub start: bool,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize)]
#[serde(rename_all = "lowercase")]
pub enum Art {
    Npc,
    Spieler,
}

#[derive(Clone, Debug, PartialEq, Serialize)]
pub struct Kontakt {
    pub id: String,
    pub art: Art,
    pub seit: i64,
}

pub static NPCS: LazyLock<Vec<NpcDef>> = LazyLock::new(|| {
    serde_json::from_str(include_str!("kontakte.json"))
        .expect("kontakte.json is checked by the tests")
});

pub fn npc(id: &str) -> Option<&'static NpcDef> {
    NPCS.iter().find(|n| n.id == id)
}

pub fn start_kontakte(jetzt: i64) -> Vec<Kontakt> {
    NPCS.iter()
        .filter(|n| n.start)
        .map(|n| Kontakt {
            id: n.id.clone(),
            art: Art::Npc,
            seit: jetzt,
        })
        .collect()
}

/// Adds a contact. An NPC must exist in the data.
pub fn hinzufuegen(leben: &mut Leben, id: &str, art: Art, jetzt: i64) -> Result<(), Fehler> {
    if id.is_empty() || (art == Art::Npc && npc(id).is_none()) {
        return Err(Fehler::KontaktUnbekannt);
    }
    if leben.kontakte.iter().any(|k| k.id == id && k.art == art) {
        return Err(Fehler::KontaktDoppelt);
    }
    if leben.kontakte.len() >= MAX_KONTAKTE {
        return Err(Fehler::KontakteVoll);
    }
    leben.kontakte.push(Kontakt {
        id: id.to_string(),
        art,
        seit: jetzt,
    });
    Ok(())
}

pub fn entfernen(leben: &mut Leben, id: &str) -> Result<(), Fehler> {
    let at = leben.kontakte.iter().position(|k| k.id == id);
    leben.kontakte.remove(at.ok_or(Fehler::KontaktUnbekannt)?);
    Ok(())
}

/// Adds `name` (and `rolle` for NPCs) to every contact of an outgoing section; `namen` maps
/// player ids to display names.
pub fn beschriften(leben: &mut serde_json::Value, namen: &serde_json::Value) {
    let Some(list) = leben.get_mut("kontakte").and_then(|k| k.as_array_mut()) else {
        return;
    };
    for entry in list {
        let id = entry["id"].as_str().unwrap_or_default().to_string();
        if let Some(def) = npc(&id).filter(|_| entry["art"] == "npc") {
            entry["name"] = def.name.clone().into();
            entry["rolle"] = def.rolle.clone().into();
        } else {
            let other = &namen[&id];
            entry["name"] = other
                .as_str()
                .or_else(|| other["name"].as_str())
                .unwrap_or(&id)
                .into();
            // Only what that player's privacy settings let others see.
            for key in ["online", "ansehen"] {
                if let Some(shown) = other.get(key) {
                    entry[key] = shown.clone();
                }
            }
        }
    }
}

/// A player's own request: remember another player or forget any contact. `bekannt` says
/// whether `id` is a player who can be remembered right now.
pub fn aendern(
    leben: &mut Leben,
    id: &str,
    merken: bool,
    bekannt: bool,
    jetzt: i64,
) -> Result<(), Fehler> {
    if !merken {
        return entfernen(leben, id);
    }
    if npc(id).is_some() {
        return Err(Fehler::KontaktNurSpieler);
    }
    if !bekannt {
        return Err(Fehler::KontaktUnbekannt);
    }
    hinzufuegen(leben, id, Art::Spieler, jetzt)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn data_covers_the_roles() {
        for role in ["haendler", "tierarzt", "auftraggeber"] {
            assert!(NPCS.iter().any(|n| n.rolle == role), "{role}");
        }
        assert!(
            NPCS.iter()
                .all(|n| n.id.starts_with("npc:") && !n.name.is_empty())
        );
    }

    #[test]
    fn players_can_be_remembered_and_forgotten() {
        let mut leben = Leben::neu(0);
        assert_eq!(leben.kontakte.len(), 2);
        aendern(&mut leben, "ben", true, true, 5).unwrap();
        assert_eq!(
            aendern(&mut leben, "ben", true, true, 6),
            Err(Fehler::KontaktDoppelt)
        );
        aendern(&mut leben, "ben", false, false, 7).unwrap();
        aendern(&mut leben, "npc:tierarzt", false, false, 7).unwrap();
        assert_eq!(leben.kontakte.len(), 1);
    }

    #[test]
    fn outgoing_contacts_carry_names() {
        let mut leben = Leben::neu(0);
        aendern(&mut leben, "p1", true, true, 0).unwrap();
        let mut out = serde_json::json!(leben);
        beschriften(&mut out, &serde_json::json!({"p1": "Ben"}));
        assert_eq!(out["kontakte"][0]["rolle"], "haendler");
        assert_eq!(out["kontakte"][2]["name"], "Ben");
    }

    #[test]
    fn npcs_and_strangers_are_refused() {
        let mut leben = Leben::neu(0);
        assert_eq!(
            aendern(&mut leben, "npc:imbiss_chefin", true, true, 0),
            Err(Fehler::KontaktNurSpieler)
        );
        assert_eq!(
            aendern(&mut leben, "niemand", true, false, 0),
            Err(Fehler::KontaktUnbekannt)
        );
    }
}
