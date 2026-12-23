//! Template actions of the furnishing (`wohnung_aendern`): `vorlage_speichern` `{name}`,
//! `vorlage_loeschen` `{name}`, `vorlage_teilen` `{name, an}` (the server checks the contact),
//! `vorlage_anwenden` `{name | paket, kaufen, probe}` and `paket_kaufen` `{paket}`.

use serde_json::{Value, json};

use super::einrichtung::{self as e, Ergebnis, WohnungStand, Wohnungen};
use super::einrichtung_pakete as pakete;
use super::einrichtung_vorlage::{self as vorlage, Vorlage};
use super::moebel_katalog::RaumSpec;
use super::moebel_lager::Lager;

fn text<'a>(a: &'a Value, k: &str) -> &'a str {
    a.get(k).and_then(Value::as_str).unwrap_or("")
}

/// Saving, deleting and sharing: they change the template list only. None for other arts.
pub fn verwalten(
    w: &mut Wohnungen,
    spieler: &str,
    besitzer: &str,
    typ: &str,
    art: &str,
    a: &Value,
) -> Option<Result<Ergebnis, &'static str>> {
    let stand = e::sicherstellen(w, besitzer, typ).clone();
    let name = text(a, "name");
    let res = match art {
        "vorlage_speichern" => vorlage::aus(&stand, name, "").and_then(|v| ablegen(w, spieler, v)),
        "vorlage_loeschen" => {
            let liste = w.vorlagen.entry(spieler.to_string()).or_default();
            let n = liste.len();
            liste.retain(|v| v.name != name);
            if liste.len() == n {
                Err("Diese Vorlage gibt es nicht")
            } else {
                Ok(())
            }
        }
        "vorlage_teilen" => teilen(w, spieler, name, text(a, "an")),
        _ => return None,
    };
    w.vorlagen.retain(|_, l| !l.is_empty());
    Some(res.map(|()| Ergebnis {
        stand,
        kosten: 0,
        erstattung: 0,
        lager: w.lager.get(spieler).cloned().unwrap_or_default(),
        ziele: Vec::new(),
        bericht: json!({"vorlagen": w.vorlagen.get(spieler).cloned().unwrap_or_default()}),
    }))
}

fn ablegen(w: &mut Wohnungen, spieler: &str, v: Vorlage) -> Result<(), &'static str> {
    vorlage::ablegen(w.vorlagen.entry(spieler.to_string()).or_default(), v)
}

fn teilen(w: &mut Wohnungen, spieler: &str, name: &str, an: &str) -> Result<(), &'static str> {
    if an.is_empty() || an == spieler || an.len() > 40 {
        return Err("An wen?");
    }
    let mut v = w
        .vorlagen
        .get(spieler)
        .and_then(|l| l.iter().find(|v| v.name == name))
        .cloned()
        .ok_or("Diese Vorlage gibt es nicht")?;
    v.von = spieler.to_string();
    // The model names the address of the home.
    v.typ.clear();
    ablegen(w, an, v)
}

/// `vorlage_anwenden` gets the template itself (own by name, or a style package `paket`).
pub fn mit_vorlage(
    w: &Wohnungen,
    spieler: &str,
    art: &str,
    a: &Value,
) -> Result<Value, &'static str> {
    if art != "vorlage_anwenden" {
        return Ok(a.clone());
    }
    let v = match text(a, "paket") {
        "" => w
            .vorlagen
            .get(spieler)
            .and_then(|l| l.iter().find(|v| v.name == text(a, "name")))
            .cloned(),
        id => pakete::vorlage(id),
    }
    .ok_or("Diese Vorlage gibt es nicht")?;
    let mut out = a.clone();
    out["vorlage"] = json!(v);
    Ok(out)
}

/// Applies the template carried in `a` (see [`mit_vorlage`]).
pub fn anwenden(
    stand: &mut WohnungStand,
    spec: RaumSpec,
    a: &Value,
    bar: i64,
    l: &mut Lager,
) -> Result<(i64, Value), &'static str> {
    let v = a
        .get("vorlage")
        .and_then(vorlage::lesen_eine)
        .ok_or("Diese Vorlage gibt es nicht")?;
    let flag = |k: &str| a.get(k).and_then(Value::as_bool).unwrap_or(false);
    vorlage::anwenden(stand, spec, &v, bar, l, flag("kaufen"), flag("probe"))
}
