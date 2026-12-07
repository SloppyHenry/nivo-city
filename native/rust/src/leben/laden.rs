//! The app store: apps as data (`apps.json`), installed apps on the phone, purchases kept on
//! the player. The caller books the returned price into the wallet and only then keeps the
//! changed sections.

use std::sync::LazyLock;

use serde::{Deserialize, Serialize};

use super::Leben;
use super::handy::Handy;

#[derive(Debug, Deserialize, Serialize)]
pub struct AppDef {
    pub id: String,
    pub name: String,
    /// Price in CR, 0 = free.
    #[serde(default)]
    pub preis: i64,
    /// Always installed.
    #[serde(default)]
    pub system: bool,
    /// Reputation needed to get it.
    #[serde(default)]
    pub min_ansehen: i64,
}

pub static APPS: LazyLock<Vec<AppDef>> = LazyLock::new(|| {
    serde_json::from_str(include_str!("apps.json")).expect("apps.json is checked by the tests")
});

pub fn app(id: &str) -> Option<&'static AppDef> {
    APPS.iter().find(|a| a.id == id)
}

/// Adds system apps that are missing, e.g. after an update brought new ones.
pub fn system_ergaenzen(installiert: &mut Vec<String>) {
    for a in APPS.iter().filter(|a| a.system) {
        if !installiert.contains(&a.id) {
            installiert.push(a.id.clone());
        }
    }
}

/// Installs an app, buying it first if it costs something and is not owned yet. `geld` is what
/// the player can pay; the result is the price to book now.
pub fn installieren(
    leben: &mut Leben,
    handy: &mut Handy,
    id: &str,
    geld: i64,
) -> Result<i64, &'static str> {
    let def = app(id).ok_or("Diese App gibt es nicht")?;
    if handy.installiert.iter().any(|a| a == id) {
        return Err("Die App ist schon installiert");
    }
    let gekauft = leben.apps_gekauft.iter().any(|a| a == id);
    let preis = if gekauft { 0 } else { def.preis };
    if !gekauft && leben.ruf.ansehen < def.min_ansehen {
        return Err("Dein Ansehen reicht dafür nicht");
    }
    if preis > geld {
        return Err("Dafür reicht dein Bargeld nicht");
    }
    if preis > 0 {
        leben.apps_gekauft.push(def.id.clone());
    }
    handy.installiert.push(def.id.clone());
    Ok(preis)
}

/// Removes an app; a bought one stays owned.
pub fn entfernen(handy: &mut Handy, id: &str) -> Result<(), &'static str> {
    if app(id).is_some_and(|a| a.system) {
        return Err("Diese App gehört zum System");
    }
    let at = handy.installiert.iter().position(|a| a == id);
    handy
        .installiert
        .remove(at.ok_or("Die App ist nicht installiert")?);
    handy.anordnung.retain(|a| a != id);
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_paid_app_is_paid_once() {
        let (mut leben, mut handy) = (Leben::neu(0), Handy::default());
        assert!(installieren(&mut leben, &mut handy, "wuerfel", 19).is_err());
        assert_eq!(leben.apps_gekauft.len(), 0);
        assert_eq!(installieren(&mut leben, &mut handy, "wuerfel", 20), Ok(20));
        assert!(installieren(&mut leben, &mut handy, "wuerfel", 20).is_err());
        entfernen(&mut handy, "wuerfel").unwrap();
        assert_eq!(installieren(&mut leben, &mut handy, "wuerfel", 0), Ok(0));
    }

    #[test]
    fn system_apps_stay_and_reputation_unlocks() {
        let (mut leben, mut handy) = (Leben::neu(0), Handy::default());
        assert!(entfernen(&mut handy, "store").is_err());
        assert!(installieren(&mut leben, &mut handy, "gibtsnicht", 100).is_err());
        leben.ruf.ansehen = 0;
        assert!(installieren(&mut leben, &mut handy, "neonlicht", 100).is_err());
        leben.ruf.ansehen = 10;
        assert_eq!(
            installieren(&mut leben, &mut handy, "neonlicht", 100),
            Ok(35)
        );
        let mut alt = vec!["status".to_string()];
        system_ergaenzen(&mut alt);
        assert!(alt.contains(&"nachrichten".to_string()));
    }
}
