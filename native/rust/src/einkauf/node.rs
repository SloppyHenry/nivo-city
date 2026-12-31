//! Godot binding of the shops one walks through: plans for everyone, the live state for the
//! server (one object per server, `new()`).

use std::collections::HashMap;

use godot::prelude::*;
use serde_json::{Value, json};

use super::absage::Wer;
use super::kunde::{self, Bon};
use super::laden::Laden;
use super::{auslage, masse, plan, raeume};
use crate::leben::geschaeft::art;
use crate::leben::geschaeft_kasse::{Kasse, PROZENT_NORMAL};
use crate::leben::lesen::lesen;

fn value(raw: &GString) -> Value {
    serde_json::from_str(&raw.to_string()).unwrap_or(Value::Null)
}

fn text(v: &Value) -> GString {
    GString::from(&v.to_string())
}

#[derive(GodotClass)]
#[class(init, base = RefCounted)]
pub struct EinkaufNative {
    laeden: HashMap<String, Laden>,
}

#[godot_api]
impl EinkaufNative {
    /// Houses with a sales room: `{model: {"raum", "boden", "tuer", "ganz", "eigen"}}`, `eigen`:
    /// the kinds of shop the house itself is furnished as.
    #[func]
    fn rooms() -> GString {
        let out: serde_json::Map<String, Value> = raeume()
            .map(|(k, r)| {
                let eigen: Vec<&str> = r.plaene.iter().map(|p| p.art.as_str()).collect();
                let v = json!({"raum": r.raum, "boden": r.boden, "tuer": r.tuer, "ganz": r.ganz,
                    "eigen": eigen, "neu": r.neu,
                    "weitere": r.weitere.iter().map(|n| n.raum).collect::<Vec<_>>()});
                (k.clone(), v)
            })
            .collect();
        text(&Value::Object(out))
    }

    /// The plan of a shop of kind `kind` in the house `model` as JSON, with the sizes of its
    /// goods in `masse`; "" if one cannot walk through it.
    #[func]
    fn plan(model: GString, kind: GString) -> GString {
        let Some(p) = finden(&model, &kind) else {
            return GString::new();
        };
        let groessen: serde_json::Map<String, Value> = p
            .faecher
            .iter()
            .map(|f| (f.ware.clone(), json!(masse(&f.ware))))
            .collect();
        let mut out = json!(p);
        out["masse"] = Value::Object(groessen);
        text(&out)
    }

    /// Where all pieces stand: x, y, z, degrees each, compartment after compartment; the last
    /// piece of a compartment is the first to go.
    #[func]
    fn pieces(model: GString, kind: GString) -> PackedFloat32Array {
        let p = finden(&model, &kind);
        let faecher = p.map(|p| p.faecher).unwrap_or_default();
        let lagen = faecher.iter().flat_map(auslage::lagen);
        lagen
            .flat_map(|l| [l.x as f32, l.y as f32, l.z as f32, l.grad as f32])
            .collect()
    }

    /// Size and shape of one ware as JSON; "" if the shops do not know it.
    #[func]
    fn size(ware: GString) -> GString {
        let id = ware.to_string();
        if super::WAREN.contains_key(&id) {
            text(&json!(masse(&id)))
        } else {
            GString::new()
        }
    }

    /// How the figure `avatar` looks in the clothes `wares` of a shop of kind `kind` (fitting
    /// room, nothing is bought); "" if they cannot be put on.
    #[func]
    fn try_on(kind: GString, avatar: GString, wares: PackedStringArray) -> GString {
        let Some(a) = art(&kind.to_string()) else {
            return GString::new();
        };
        let figur = value(&avatar);
        let ids = wares.as_slice().iter().map(ToString::to_string);
        kunde::anprobe(a, &figur, ids).map_or_else(GString::new, |v| text(&v))
    }

    /// Whether the shop `id` is known; opens it if the house has a sales room for `kind`.
    #[func]
    fn open(&mut self, id: GString, model: GString, kind: GString) -> bool {
        let id = id.to_string();
        if self.laeden.contains_key(&id) {
            return true;
        }
        let Some(art) = art(&kind.to_string()) else {
            return false;
        };
        let Some(plan) = plan::plan(&model.to_string(), art) else {
            return false;
        };
        if plan.faecher.is_empty() {
            return false; // served at the counter
        }
        self.laeden.insert(id, Laden::neu(plan, art));
        true
    }

    /// One action of a customer. `who`: `{"id", "x", "z" (model frame), "leben", "avatar",
    /// "bar", "stunde", "prozent", "zeit", "jetzt"}`. Returns `{"fehler"}` and what the action
    /// gives: `rest` (still to scan) or a bill `{"leben", "kosten", "avatar", "lieferung"}`.
    #[func]
    fn act(
        &mut self,
        shop: GString,
        action: GString,
        target: i64,
        ware: GString,
        who: GString,
    ) -> GString {
        let Some(laden) = self.laeden.get_mut(&shop.to_string()) else {
            return text(&json!({"fehler": "Diesen Laden gibt es nicht"}));
        };
        let v = value(&who);
        let zahl = |k: &str| v[k].as_f64().unwrap_or(0.0);
        let leben = lesen(&v["leben"], zahl("jetzt") as i64);
        let wer = Wer {
            id: v["id"].as_str().unwrap_or(""),
            x: zahl("x"),
            z: zahl("z"),
            leben: &leben,
            avatar: &v["avatar"],
            kasse: Kasse {
                bargeld: zahl("bar") as i64,
                stunde: zahl("stunde"),
                prozent: v["prozent"].as_f64().map_or(PROZENT_NORMAL, |p| p as i64),
            },
            zeit: zahl("zeit"),
        };
        let ziel = usize::try_from(target).unwrap_or(usize::MAX);
        let ok = |()| json!({"fehler": ""});
        let out = match action.to_string().as_str() {
            "korb" => laden.korb(&wer).map(ok),
            "nehmen" => laden.nehmen(&wer, ziel).map(ok),
            "zurueck" => laden.zurueck(&wer, &ware.to_string()).map(ok),
            "auflegen" => laden.auflegen(&wer, ziel).map(ok),
            "scannen" => laden
                .scannen(&wer)
                .map(|rest| json!({"fehler": "", "rest": rest})),
            "einpacken" => {
                laden.einpacken(&wer);
                Ok(ok(()))
            }
            "bezahlen" => laden.bezahlen(&wer).map(|b| rechnung(&b)),
            "kabine" => laden.kabine(&wer, ziel).map(ok),
            "anziehen" => laden.anziehen(&wer, ziel).map(|b| rechnung(&b)),
            _ => Ok(json!({"fehler": "Das geht hier nicht"})),
        };
        text(&out.unwrap_or_else(|a| json!({"fehler": a.text()})))
    }

    /// The money for the basket of `player` is booked.
    #[func]
    fn paid(&mut self, shop: GString, player: GString, time: f64) {
        if let Some(l) = self.laeden.get_mut(&shop.to_string()) {
            l.bezahlt(&player.to_string(), time);
        }
    }

    /// `player` stands at (x, z) in the model's frame; true if they left with unpaid goods.
    #[func]
    fn moved(&mut self, shop: GString, player: GString, x: f64, z: f64) -> bool {
        self.laeden
            .get_mut(&shop.to_string())
            .is_some_and(|l| l.bewegt(&player.to_string(), x, z))
    }

    /// `player` left the server: goods and baskets of theirs go back everywhere.
    #[func]
    fn gone(&mut self, player: GString) {
        let id = player.to_string();
        for l in self.laeden.values_mut() {
            l.gegangen(&id);
        }
    }

    /// Lets time pass; returns the shops that look different since the last call.
    #[func]
    fn tick(&mut self, time: f64) -> PackedStringArray {
        let mut out = PackedStringArray::new();
        for (id, l) in &mut self.laeden {
            l.tick(time);
            if l.nimm_geaendert() {
                out.push(id.as_str());
            }
        }
        self.laeden.retain(|_, l| !l.ruht());
        out
    }

    /// The shops with customers or gaps on the shelves.
    #[func]
    fn shops(&self) -> PackedStringArray {
        self.laeden.keys().map(GString::from).collect()
    }

    /// The players who carry something or a basket in `shop`.
    #[func]
    fn customers(&self, shop: GString) -> PackedStringArray {
        let l = self.laeden.get(&shop.to_string());
        l.into_iter()
            .flat_map(Laden::kunden_ids)
            .map(GString::from)
            .collect()
    }

    /// What clients see of `shop`: `{"fehlt": [[compartment, missing]], "kunden": {id:
    /// {"korb", "stuecke": [[compartment, scanned]], "kasse", "kabine"}}}`.
    #[func]
    fn view(&self, shop: GString) -> GString {
        let l = self.laeden.get(&shop.to_string());
        text(&l.map_or(json!({"fehlt": [], "kunden": {}}), Laden::ansicht))
    }
}

/// The plan for a kind of shop, or for the business in the name of the house without one.
fn finden(model: &GString, kind: &GString) -> Option<plan::Plan> {
    let modell = model.to_string();
    match art(&kind.to_string()) {
        Some(a) => plan::plan(&modell, a),
        None => plan::nach_wahl(&modell, None),
    }
}

fn rechnung(b: &Bon) -> Value {
    let lieferung: Vec<Value> = b
        .lieferung
        .iter()
        .map(|(teil, menge, weg, preis)| json!({"teil": teil, "menge": menge, "weg": weg, "preis": preis}))
        .collect();
    json!({
        "fehler": "", "leben": b.leben, "kosten": b.kosten, "avatar": b.avatar,
        "lieferung": lieferung,
    })
}
