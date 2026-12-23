//! Spot from a plain floor point, for the phone's floor plan (`"ort": "auto"` in a
//! `setzen`/`bewegen` action): wall pieces go to the nearest wall (side, turn, gap, height
//! like the editor's wall snap), small pieces tapped onto a carrier stand on it (`auf`).
//! Everything else stays as given. The normal checks of `einrichtung.rs` follow.

use serde_json::{Value, json};

use super::einrichtung::{Stueck, WohnungStand, half_size};
use super::moebel_katalog::{self as kat, MoebelDef, RaumSpec};

/// Gap between a wall piece and the wall (m), as in the editor.
const WAND_ABSTAND: f64 = 0.015;
/// Middle of a wall piece above the floor when the phone does not say (m).
const WAND_MITTE: f64 = 1.45;
const WAND_MIN_Y: f64 = 0.3;

/// Returns `aktion` with spot fields filled in when it asks for `"ort": "auto"`.
pub fn ausfuellen(stand: &WohnungStand, aktion: &Value) -> Value {
    if aktion.get("ort").and_then(Value::as_str) != Some("auto") {
        return aktion.clone();
    }
    let teil = teil_von(stand, aktion);
    let Some(def) = kat::moebel_by_id(&teil) else {
        return aktion.clone();
    };
    let x = aktion.get("x").and_then(Value::as_f64).unwrap_or(0.0);
    let z = aktion.get("z").and_then(Value::as_f64).unwrap_or(0.0);
    let mut out = aktion.clone();
    if def.montage == "wand" {
        let spec = kat::raum(&stand.typ);
        for (k, v) in an_wand(def, spec, x, z) {
            out[k] = v;
        }
    } else if def.aufstellbar {
        let uid = aktion.get("uid").and_then(Value::as_str).unwrap_or("");
        out["auf"] = json!(traeger_unter(&stand.moebel, x, z, uid).unwrap_or_default());
    }
    out
}

fn teil_von(stand: &WohnungStand, aktion: &Value) -> String {
    if let Some(t) = aktion.get("teil").and_then(Value::as_str) {
        return t.to_string();
    }
    let uid = aktion.get("uid").and_then(Value::as_str).unwrap_or("");
    stand
        .moebel
        .iter()
        .find(|m| m.uid == uid)
        .map(|m| m.teil.clone())
        .unwrap_or_default()
}

/// A wall piece from another room (template, package) moved onto the wall it names.
pub fn an_seine_wand(spec: RaumSpec, mut a: Value) -> Value {
    let teil = a["teil"].as_str().unwrap_or("");
    let Some(def) = kat::moebel_by_id(teil).filter(|d| d.montage == "wand") else {
        return a;
    };
    let wert = |k: &str| a[k].as_f64().unwrap_or(0.0);
    let wand = a["wand"].as_str().unwrap_or("");
    let (x, z) = an_der_wand(def, spec, wand, wert("x"), wert("z"));
    a["x"] = json!(x);
    a["z"] = json!(z);
    a
}

/// (`x`, `z`) moved onto `wand` of the room, for the wall piece `def`.
pub fn an_der_wand(def: &MoebelDef, spec: RaumSpec, wand: &str, x: f64, z: f64) -> (f64, f64) {
    let abstand = (def.tiefe * 0.5 + WAND_ABSTAND).max(0.03);
    let (rx, rz) = (spec.breite * 0.5 - abstand, spec.tiefe * 0.5 - abstand);
    match wand {
        "-x" => (-rx, z),
        "+x" => (rx, z),
        "-z" => (x, -rz),
        "+z" => (x, rz),
        _ => (x, z),
    }
}

/// Side, turn and spot on the wall nearest to (`x`, `z`).
fn an_wand(def: &MoebelDef, spec: RaumSpec, x: f64, z: f64) -> Vec<(&'static str, Value)> {
    let (rx, rz) = (spec.breite * 0.5, spec.tiefe * 0.5);
    let abstand = (def.tiefe * 0.5 + WAND_ABSTAND).max(0.03);
    let halb = def.breite * 0.5;
    let entlang = |v: f64, r: f64| v.clamp(-r + halb, r - halb);
    let seiten = [
        ("-x", (x + rx).abs(), 3),
        ("+x", (rx - x).abs(), 1),
        ("-z", (z + rz).abs(), 2),
        ("+z", (rz - z).abs(), 0),
    ];
    let (wand, _, rot) = seiten
        .into_iter()
        .min_by(|a, b| a.1.total_cmp(&b.1))
        .expect("four walls");
    let (px, pz) = match wand {
        "-x" => (-rx + abstand, entlang(z, rz)),
        "+x" => (rx - abstand, entlang(z, rz)),
        "-z" => (entlang(x, rx), -rz + abstand),
        _ => (entlang(x, rx), rz - abstand),
    };
    let y = (WAND_MITTE - def.hoehe * 0.5)
        .clamp(WAND_MIN_Y, (spec.hoehe - def.hoehe - 0.05).max(WAND_MIN_Y));
    vec![
        ("wand", json!(wand)),
        ("rot", json!(rot)),
        ("x", json!(px)),
        ("z", json!(pz)),
        ("y", json!((y * 100.0).round() / 100.0)),
    ]
}

/// The carrier (a piece with a top, itself on the floor) under (`x`, `z`), not `ohne`.
pub fn traeger_unter(alle: &[Stueck], x: f64, z: f64, ohne: &str) -> Option<String> {
    alle.iter()
        .filter(|o| o.uid != ohne && o.auf.is_empty())
        .find(|o| {
            let Some(d) = kat::moebel_by_id(&o.teil) else {
                return false;
            };
            let (hx, hz) = half_size(d, o.rot);
            d.ablage > 0.0 && (x - o.x).abs() <= hx && (z - o.z).abs() <= hz
        })
        .map(|o| o.uid.clone())
}

#[cfg(test)]
mod tests {
    use super::super::einrichtung::{self, Wohnungen};
    use super::*;

    const TYP: &str = "innen/wohnen/loft";

    fn leer() -> Wohnungen {
        let mut w = Wohnungen::default();
        let st = einrichtung::sicherstellen(&mut w, "a", TYP);
        st.moebel.clear();
        st.waende.clear();
        w
    }

    fn erstes(pred: impl Fn(&MoebelDef) -> bool) -> String {
        kat::katalog()
            .iter()
            .find(|d| pred(d))
            .expect("piece")
            .id
            .clone()
    }

    #[test]
    fn wall_piece_goes_to_the_nearest_wall_and_passes_the_check() {
        let bild = erstes(|d| d.montage == "wand" && d.hoehe < 1.0);
        let mut w = leer();
        let a = json!({"art": "setzen", "teil": bild, "x": 2.3, "z": 0.4, "ort": "auto"});
        let st = einrichtung::sicherstellen(&mut w, "a", TYP).clone();
        let f = ausfuellen(&st, &a);
        assert_eq!(f["wand"], "+x");
        assert_eq!(f["rot"], 1);
        let res = einrichtung::anwenden(&mut w, "a", TYP, &a, 100_000);
        let res = res.expect("wall piece placed");
        let neu = res.stand.moebel.last().expect("piece");
        assert_eq!(neu.wand, "+x");
        assert!(neu.y >= WAND_MIN_Y);
    }

    #[test]
    fn small_piece_tapped_onto_a_table_stands_on_it() {
        let (tisch, deko) = ("esstisch_rund", "tischlampe_rund");
        let mut w = leer();
        let setz = json!({"art": "setzen", "teil": tisch, "x": 0.0, "z": 1.0});
        let st = einrichtung::anwenden(&mut w, "a", TYP, &setz, 100_000)
            .expect("table")
            .stand;
        let uid = st.moebel.last().expect("table").uid.clone();
        let a = json!({"art": "setzen", "teil": deko, "x": 0.1, "z": 1.1, "ort": "auto"});
        let res = einrichtung::anwenden(&mut w, "a", TYP, &a, 100_000).expect("deco on table");
        assert_eq!(res.stand.moebel.last().expect("deco").auf, uid);
    }
}
