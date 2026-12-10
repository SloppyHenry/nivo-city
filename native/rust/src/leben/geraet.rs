//! Phones as things a player owns: model and colour of a device, cases with colour and
//! pattern. Looks only; models and cases change nothing about what a phone can do. Models and
//! patterns come from `handys.json`; shops that hand out devices and cases follow later.

use std::sync::LazyLock;

use serde::{Deserialize, Serialize};

use super::{Fehler, Leben};

/// Most devices, and most cases lying around.
pub const MAX_GERAETE: usize = 16;

#[derive(Debug, Deserialize)]
pub struct Modell {
    pub id: String,
    #[allow(dead_code)]
    pub name: String,
}

#[derive(Debug, Deserialize)]
pub struct Katalog {
    pub modelle: Vec<Modell>,
    pub muster: Vec<String>,
    pub start: Geraet,
}

pub static KATALOG: LazyLock<Katalog> = LazyLock::new(|| {
    serde_json::from_str(include_str!("handys.json")).expect("handys.json is checked by the tests")
});

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct Huelle {
    pub id: String,
    pub farbe: String,
    pub muster: String,
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct Geraet {
    pub id: String,
    pub modell: String,
    pub farbe: String,
    /// The case on the device; it moves between here and the player's loose cases.
    #[serde(default)]
    pub huelle: Option<Huelle>,
}

fn farbe_ok(f: &str) -> bool {
    f.len() == 7 && f.starts_with('#') && f[1..].bytes().all(|b| b.is_ascii_hexdigit())
}

impl Huelle {
    pub fn gueltig(&self) -> bool {
        farbe_ok(&self.farbe) && KATALOG.muster.contains(&self.muster)
    }
}

impl Geraet {
    /// Model and colour are known; a broken case is judged on its own.
    pub fn gueltig(&self) -> bool {
        farbe_ok(&self.farbe) && KATALOG.modelle.iter().any(|m| m.id == self.modell)
    }
}

fn belegt(leben: &Leben, huelle: &str) -> bool {
    leben.huellen.iter().any(|h| h.id == huelle)
        || leben
            .handys
            .iter()
            .any(|g| g.huelle.as_ref().is_some_and(|h| h.id == huelle))
}

/// Adds a device (without a case; hand that out with [`huelle_erhalten`]).
pub fn erhalten(leben: &mut Leben, mut geraet: Geraet) -> Result<(), Fehler> {
    if leben.handys.iter().any(|g| g.id == geraet.id) {
        return Err(Fehler::BesitzDoppelt);
    }
    if leben.handys.len() >= MAX_GERAETE {
        return Err(Fehler::BesitzVoll);
    }
    geraet.huelle = None;
    leben.handys.push(geraet);
    Ok(())
}

pub fn huelle_erhalten(leben: &mut Leben, huelle: Huelle) -> Result<(), Fehler> {
    if belegt(leben, &huelle.id) {
        return Err(Fehler::BesitzDoppelt);
    }
    if leben.huellen.len() >= MAX_GERAETE {
        return Err(Fehler::BesitzVoll);
    }
    leben.huellen.push(huelle);
    Ok(())
}

/// Makes an owned device the one in use.
pub fn waehlen(leben: &mut Leben, geraet: &str) -> Result<(), Fehler> {
    if !leben.handys.iter().any(|g| g.id == geraet) {
        return Err(Fehler::BesitzFehlt);
    }
    leben.aktives_handy = geraet.to_string();
    Ok(())
}

/// Puts the loose case `huelle` on a device, or takes its case off with "".
pub fn huelle_setzen(leben: &mut Leben, geraet: &str, huelle: &str) -> Result<(), Fehler> {
    let at = leben.handys.iter().position(|g| g.id == geraet);
    let at = at.ok_or(Fehler::BesitzFehlt)?;
    if leben.handys[at].huelle.as_ref().map_or("", |h| &h.id) == huelle {
        return Ok(());
    }
    let neu = if huelle.is_empty() {
        None
    } else {
        let lose = leben.huellen.iter().position(|h| h.id == huelle);
        Some(leben.huellen.remove(lose.ok_or(Fehler::BesitzFehlt)?))
    };
    if let Some(alt) = std::mem::replace(&mut leben.handys[at].huelle, neu) {
        leben.huellen.push(alt);
    }
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    fn huelle(id: &str) -> Huelle {
        Huelle {
            id: id.into(),
            farbe: "#ff0000".into(),
            muster: "karo".into(),
        }
    }

    #[test]
    fn a_new_player_has_the_key_phone_in_use() {
        let leben = Leben::neu(0);
        assert_eq!(leben.handys, vec![KATALOG.start.clone()]);
        assert_eq!(leben.handys[0].modell, "tasten");
        assert_eq!(leben.aktives_handy, leben.handys[0].id);
        assert!(KATALOG.start.gueltig());
    }

    #[test]
    fn only_owned_things_can_be_used() {
        let mut leben = Leben::neu(0);
        assert_eq!(waehlen(&mut leben, "falt-1"), Err(Fehler::BesitzFehlt));
        assert_eq!(
            huelle_setzen(&mut leben, "start", "h1"),
            Err(Fehler::BesitzFehlt)
        );
        let falt = Geraet {
            id: "falt-1".into(),
            modell: "falt".into(),
            farbe: "#00ff00".into(),
            huelle: None,
        };
        erhalten(&mut leben, falt).unwrap();
        waehlen(&mut leben, "falt-1").unwrap();
        assert_eq!(leben.aktives_handy, "falt-1");
    }

    #[test]
    fn a_case_is_on_one_device_or_loose() {
        let mut leben = Leben::neu(0);
        huelle_erhalten(&mut leben, huelle("h1")).unwrap();
        huelle_erhalten(&mut leben, huelle("h2")).unwrap();
        huelle_setzen(&mut leben, "start", "h1").unwrap();
        huelle_setzen(&mut leben, "start", "h1").unwrap();
        assert_eq!(
            huelle_erhalten(&mut leben, huelle("h1")),
            Err(Fehler::BesitzDoppelt)
        );
        huelle_setzen(&mut leben, "start", "h2").unwrap();
        assert_eq!(leben.huellen, vec![huelle("h1")]);
        huelle_setzen(&mut leben, "start", "").unwrap();
        assert!(leben.handys[0].huelle.is_none());
        assert_eq!(leben.huellen.len(), 2);
    }
}
