//! Furnishing with the player's storage (`moebel_lager.rs`): placing a stored piece costs
//! nothing, `einlagern` takes pieces (with what stands on them) back into storage, and the
//! storage-only actions buy into it (`kaufen`) or sell out of it (`lager_verkaufen`).

use serde_json::Value;

use super::einrichtung::{WohnungStand, act_setzen};
use super::einrichtung_auf as auf;
use super::moebel_angebot as angebot;
use super::moebel_katalog::RaumSpec;
use super::moebel_lager::{self as lager, Lager};

fn text<'a>(a: &'a Value, key: &str) -> &'a str {
    a.get(key).and_then(Value::as_str).unwrap_or("")
}

fn menge(a: &Value) -> i64 {
    super::einrichtung::as_i64(a.get("menge")).unwrap_or(1)
}

fn farbe(a: &Value) -> String {
    super::einrichtung::clean_farbe(a.get("farbe").and_then(Value::as_str))
}

/// Actions that only touch the storage; `None` for every other action.
pub fn nur_lager(
    art: &str,
    a: &Value,
    bar: i64,
    l: &mut Lager,
) -> Option<Result<(i64, i64), &'static str>> {
    let teil = text(a, "teil");
    match art {
        "kaufen" => {
            Some(angebot::kaufen(l, teil, &farbe(a), menge(a), text(a, "weg"), bar).map(|k| (k, 0)))
        }
        "lager_verkaufen" => Some(angebot::verkaufen(l, teil, &farbe(a), menge(a)).map(|e| (0, e))),
        _ => None,
    }
}

/// `setzen`: a stored piece of that part is placed for free (the wished colour is kept,
/// painting costs nothing), otherwise the piece is bought at its price as before.
pub fn setzen(
    stand: &mut WohnungStand,
    spec: RaumSpec,
    a: &Value,
    bar: i64,
    l: &mut Lager,
    aus_lager: &mut bool,
) -> Result<(i64, i64), &'static str> {
    let teil = text(a, "teil");
    if lager::bestand(l, teil) == 0 {
        return act_setzen(stand, spec, a, bar);
    }
    act_setzen(stand, spec, a, i64::MAX)?;
    lager::nehmen(l, teil, &farbe(a));
    *aus_lager = true;
    Ok((0, 0))
}

/// `einlagern`: the piece and everything standing on it go back into storage.
pub fn einlagern(
    stand: &mut WohnungStand,
    a: &Value,
    l: &mut Lager,
) -> Result<(i64, i64), &'static str> {
    let uid = text(a, "uid");
    if !stand.moebel.iter().any(|m| m.uid == uid) {
        return Err("Möbelstück nicht gefunden");
    }
    let riders = auf::reiter(&stand.moebel, uid);
    let mut neu = l.clone();
    for m in stand
        .moebel
        .iter()
        .filter(|m| m.uid == uid || riders.contains(&m.uid))
    {
        if !lager::legen(&mut neu, &m.teil, &m.farbe, 1) {
            return Err("Dein Möbellager ist voll");
        }
    }
    stand
        .moebel
        .retain(|m| m.uid != uid && !riders.contains(&m.uid));
    *l = neu;
    Ok((0, 0))
}

#[cfg(test)]
#[path = "einrichtung_lager_tests.rs"]
mod tests;
