//! Bought apartments (`interior/wohnung.rs`). Every apartment belongs to an NPC until a
//! player buys it. A tenant stays and pays rent to the new owner; with own use
//! (Eigenbedarf) the tenant moves out after a notice period, then the owner can move
//! in. Later the owner can rent it out again or sell it.

use serde::Serialize;
use serde_json::Value;

use super::{Fehler, Leben};
use crate::interior::nutzung;
use crate::interior::wohnung::{self, Adresse};

/// Most bought apartments per player.
pub const MAX: usize = 16;
/// Notice period for own use (s).
pub const FRIST: i64 = 1800;
/// Share of the current price paid out on a sale (percent).
pub const VERKAUF_PROZENT: i64 = 90;

pub const VERMIETET: &str = "vermietet";
pub const KUENDIGUNG: &str = "kuendigung";
pub const SELBST: &str = "selbst";
pub const LEER: &str = "leer";

#[derive(Clone, Debug, PartialEq, Serialize)]
pub struct Eigentum {
    pub adresse: String,
    pub preis: i64,
    pub seit: i64,
    /// `vermietet`, `kuendigung` (tenant leaves at `bis`), `selbst` or `leer`.
    pub stand: String,
    pub mieter: String,
    /// CR per hour while rented.
    pub miete: i64,
    /// Rent is paid up to here.
    pub abgerechnet: i64,
    pub bis: i64,
    /// Counts tenants, so a new one gets a new name.
    pub runde: u64,
    /// Address whose price and rent apply after the apartment moved to another house
    /// (`umzug.rs`); "" = its own.
    #[serde(skip_serializing_if = "String::is_empty")]
    pub wert: String,
}

impl Eigentum {
    /// The address that sets price and rent.
    fn wert_adresse(&self, eigene: &Adresse) -> Adresse {
        wohnung::adresse(&self.wert).unwrap_or_else(|| eigene.clone())
    }
}

/// The apartment `alt` has the address `neu` from now on; tenant, price and rent stay.
pub fn umschreiben(leben: &mut Leben, alt: &str, neu: &str) {
    if let Some(e) = leben.eigentum.iter_mut().find(|e| e.adresse == alt) {
        if e.wert.is_empty() {
            e.wert = alt.to_string();
        }
        e.adresse = neu.to_string();
        if e.wert == e.adresse {
            e.wert.clear();
        }
    }
}

fn finden<'a>(leben: &'a mut Leben, adresse: &str) -> Result<&'a mut Eigentum, Fehler> {
    leben
        .eigentum
        .iter_mut()
        .find(|e| e.adresse == adresse)
        .ok_or(Fehler::BesitzFehlt)
}

fn lesbar(text: &str) -> Result<Adresse, Fehler> {
    wohnung::adresse(text).ok_or(Fehler::WohnungUnbekannt)
}

/// Buys apartment `text` for its price; returns the price to book. `cash`: what may be paid.
pub fn kaufen(leben: &mut Leben, text: &str, cash: i64, jetzt: i64) -> Result<i64, Fehler> {
    let a = lesbar(text)?;
    if !nutzung::hat_wohnungen(&a.haus) {
        return Err(Fehler::WohnungNichtZuVerkaufen);
    }
    let text = a.text();
    if leben.eigentum.iter().any(|e| e.adresse == text) {
        return Err(Fehler::BesitzDoppelt);
    }
    if leben.eigentum.len() >= MAX {
        return Err(Fehler::BesitzVoll);
    }
    let preis = wohnung::preis(&a);
    if preis > cash {
        return Err(Fehler::ZuWenigGeld);
    }
    let e = wohnung::eigner(&a);
    if !e.zu_verkaufen() {
        return Err(Fehler::WohnungNichtZuVerkaufen);
    }
    leben.eigentum.push(Eigentum {
        adresse: text,
        preis,
        seit: jetzt,
        stand: e.stand.into(),
        mieter: e.mieter,
        miete: wohnung::miete(&a),
        abgerechnet: jetzt,
        bis: 0,
        runde: 0,
        wert: String::new(),
    });
    Ok(preis)
}

/// Rent earned since the last settling (CR); tenants whose notice ran out leave.
pub fn abrechnen(leben: &mut Leben, jetzt: i64) -> i64 {
    let mut summe = 0;
    for e in &mut leben.eigentum {
        let rented = e.stand == VERMIETET || e.stand == KUENDIGUNG;
        let ende = if e.stand == KUENDIGUNG {
            jetzt.min(e.bis)
        } else {
            jetzt
        };
        if rented && ende > e.abgerechnet {
            let stunden = (ende - e.abgerechnet) / 3600;
            summe += stunden * e.miete;
            e.abgerechnet += stunden * 3600;
        }
        if e.stand == KUENDIGUNG && jetzt >= e.bis {
            e.stand = SELBST.into();
            e.mieter.clear();
            e.abgerechnet = jetzt;
        }
    }
    summe
}

/// Own use: a tenant gets notice, an empty apartment is the owner's at once.
pub fn eigenbedarf(leben: &mut Leben, text: &str, jetzt: i64) -> Result<(), Fehler> {
    let e = finden(leben, &lesbar(text)?.text())?;
    match e.stand.as_str() {
        VERMIETET => {
            e.stand = KUENDIGUNG.into();
            e.bis = jetzt + FRIST;
        }
        LEER => e.stand = SELBST.into(),
        _ => return Err(Fehler::WohnungSchonFrei),
    }
    Ok(())
}

/// Rents the apartment out: a new NPC moves in (or a notice is taken back).
/// `aufschlag`: percent more rent for a furnished apartment (`einrichtung_wert::aufschlag`).
pub fn vermieten(leben: &mut Leben, text: &str, jetzt: i64, aufschlag: i64) -> Result<(), Fehler> {
    let a = lesbar(text)?;
    let adresse = a.text();
    let e = finden(leben, &adresse)?;
    e.miete = wohnung::miete(&e.wert_adresse(&a)) * (100 + aufschlag.clamp(0, 50)) / 100;
    match e.stand.as_str() {
        VERMIETET => return Err(Fehler::WohnungVermietet),
        KUENDIGUNG => e.stand = VERMIETET.into(),
        _ => {
            e.runde += 1;
            e.mieter = wohnung::npc_name(&adresse, e.runde);
            e.stand = VERMIETET.into();
            e.abgerechnet = jetzt;
        }
    }
    e.bis = 0;
    Ok(())
}

/// Sells the apartment back to the market; returns the proceeds, `aufschlag` percent more
/// for a furnished one.
pub fn verkaufen(leben: &mut Leben, text: &str, aufschlag: i64) -> Result<i64, Fehler> {
    let a = lesbar(text)?;
    let i = leben
        .eigentum
        .iter()
        .position(|e| e.adresse == a.text())
        .ok_or(Fehler::BesitzFehlt)?;
    let e = leben.eigentum.remove(i);
    Ok(wohnung::preis(&e.wert_adresse(&a)) * (VERKAUF_PROZENT + aufschlag.clamp(0, 50)) / 100)
}

/// Stored entries from `v`; broken or doubled ones are dropped.
pub fn lesen(v: &Value, leben: &mut Leben) {
    let Some(list) = v.get("eigentum").and_then(Value::as_array) else {
        return;
    };
    for item in list {
        let ganz = |k: &str| {
            item.get(k)
                .and_then(Value::as_f64)
                .filter(|f| f.is_finite())
                .map(|f| f as i64)
        };
        let text = |k: &str| {
            item.get(k)
                .and_then(Value::as_str)
                .unwrap_or("")
                .chars()
                .take(64)
                .collect::<String>()
        };
        let Some(a) = item
            .get("adresse")
            .and_then(Value::as_str)
            .and_then(wohnung::adresse)
        else {
            continue;
        };
        let stand = text("stand");
        if ![VERMIETET, KUENDIGUNG, SELBST, LEER].contains(&stand.as_str())
            || leben.eigentum.len() >= MAX
            || leben.eigentum.iter().any(|e| e.adresse == a.text())
        {
            continue;
        }
        let wert = item
            .get("wert")
            .and_then(Value::as_str)
            .and_then(wohnung::adresse);
        let w = wert.as_ref().unwrap_or(&a);
        leben.eigentum.push(Eigentum {
            preis: ganz("preis").unwrap_or_else(|| wohnung::preis(w)).max(0),
            seit: ganz("seit").unwrap_or(0),
            mieter: text("mieter"),
            miete: wohnung::miete(w),
            abgerechnet: ganz("abgerechnet").unwrap_or(0),
            bis: ganz("bis").unwrap_or(0),
            runde: ganz("runde").unwrap_or(0).max(0) as u64,
            stand,
            wert: wert.as_ref().map(Adresse::text).unwrap_or_default(),
            adresse: a.text(),
        });
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    /// The first apartment of a test house its NPC owner sells.
    static A_TEXT: std::sync::LazyLock<String> = std::sync::LazyLock::new(|| {
        (1..99)
            .map(|nr| format!("hochhaeuser/mt_wohn@10,20#4.{nr}"))
            .find(|t| wohnung::eigner(&wohnung::adresse(t).unwrap()).zu_verkaufen())
            .unwrap()
    });

    fn gekauft() -> (Leben, i64) {
        let mut l = Leben::neu(0);
        let preis = kaufen(&mut l, A_TEXT.as_str(), 1_000_000, 100).unwrap();
        l.eigentum[0].stand = VERMIETET.into();
        (l, preis)
    }

    #[test]
    fn buying_needs_money_and_happens_once() {
        let mut l = Leben::neu(0);
        assert_eq!(
            kaufen(&mut l, A_TEXT.as_str(), 1, 0),
            Err(Fehler::ZuWenigGeld)
        );
        assert_eq!(
            kaufen(&mut l, "kaputt", 1_000_000, 0),
            Err(Fehler::WohnungUnbekannt)
        );
        assert!(kaufen(&mut l, A_TEXT.as_str(), 1_000_000, 0).is_ok());
        assert_eq!(
            kaufen(&mut l, A_TEXT.as_str(), 1_000_000, 0),
            Err(Fehler::BesitzDoppelt)
        );
    }

    #[test]
    fn a_hotel_room_is_not_for_sale_but_an_old_one_can_be_sold() {
        let mut l = Leben::neu(0);
        for nr in 1..=5 {
            let text = format!("hochhaeuser/hotel_neon@10,20#4.{nr}");
            assert_eq!(
                kaufen(&mut l, &text, 1_000_000, 0),
                Err(Fehler::WohnungNichtZuVerkaufen)
            );
        }
        let (mut alt, preis) = gekauft();
        umschreiben(&mut alt, &A_TEXT, "hochhaeuser/hotel_neon@10,20#4.1");
        let erloes = verkaufen(&mut alt, "hochhaeuser/hotel_neon@10,20#4.1", 0);
        assert_eq!(erloes, Ok(preis * VERKAUF_PROZENT / 100));
    }

    #[test]
    fn rent_comes_per_full_hour() {
        let (mut l, _) = gekauft();
        let m = l.eigentum[0].miete;
        assert_eq!(abrechnen(&mut l, 100 + 3599), 0);
        assert_eq!(abrechnen(&mut l, 100 + 7300), 2 * m);
        assert_eq!(abrechnen(&mut l, 100 + 7300), 0);
    }

    #[test]
    fn own_use_ends_the_rent_after_the_notice() {
        let (mut l, _) = gekauft();
        eigenbedarf(&mut l, A_TEXT.as_str(), 100).unwrap();
        assert_eq!(l.eigentum[0].stand, KUENDIGUNG);
        let paid = abrechnen(&mut l, 100 + FRIST + 50_000);
        assert_eq!(paid, 0, "notice shorter than an hour");
        assert_eq!(l.eigentum[0].stand, SELBST);
        assert!(l.eigentum[0].mieter.is_empty());
        assert_eq!(
            eigenbedarf(&mut l, A_TEXT.as_str(), 0),
            Err(Fehler::WohnungSchonFrei)
        );
    }

    #[test]
    fn renting_again_brings_a_new_tenant_and_selling_pays() {
        let (mut l, preis) = gekauft();
        let first = l.eigentum[0].mieter.clone();
        l.eigentum[0].stand = SELBST.into();
        vermieten(&mut l, A_TEXT.as_str(), 500, 0).unwrap();
        assert_eq!(l.eigentum[0].stand, VERMIETET);
        assert_ne!(l.eigentum[0].mieter, first);
        assert_eq!(
            verkaufen(&mut l, A_TEXT.as_str(), 0),
            Ok(preis * VERKAUF_PROZENT / 100)
        );
        assert!(l.eigentum.is_empty());
    }

    #[test]
    fn a_furnished_flat_earns_more_rent_and_sells_higher() {
        let (mut l, preis) = gekauft();
        let plain = l.eigentum[0].miete;
        l.eigentum[0].stand = SELBST.into();
        vermieten(&mut l, A_TEXT.as_str(), 500, 20).unwrap();
        assert_eq!(l.eigentum[0].miete, plain * 120 / 100);
        assert_eq!(
            verkaufen(&mut l, A_TEXT.as_str(), 20),
            Ok(preis * (VERKAUF_PROZENT + 20) / 100)
        );
    }

    #[test]
    fn reads_back_what_it_writes() {
        let (l, _) = gekauft();
        let v = serde_json::json!({"eigentum": l.eigentum});
        let mut out = Leben::neu(0);
        lesen(&v, &mut out);
        assert_eq!(out.eigentum, l.eigentum);
    }
}
