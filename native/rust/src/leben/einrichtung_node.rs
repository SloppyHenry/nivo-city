//! Godot binding of apartment furnishing (`einrichtung.rs`): JSON text in, JSON text out.

use godot::prelude::*;
use serde_json::{Value, json};

use super::einrichtung::{self, Wohnungen};
use super::moebel_katalog as kat;

fn value(raw: &GString) -> Value {
    serde_json::from_str(&raw.to_string()).unwrap_or(Value::Null)
}

fn parse(raw: &GString) -> Wohnungen {
    einrichtung::lesen(&value(raw))
}

fn encode(v: &Value) -> GString {
    GString::from(&v.to_string())
}

#[derive(GodotClass)]
#[class(no_init, base = RefCounted)]
pub struct HomeNative;

#[godot_api]
impl HomeNative {
    /// Returns the validated `wohnungen` map.
    #[func]
    fn sanitize(raw: GString) -> GString {
        encode(&json!(parse(&raw)))
    }

    /// Full furniture, surface and color catalog for the client UI.
    #[func]
    fn catalog() -> GString {
        encode(&json!({
            "moebel": kat::katalog(),
            "oberflaechen": kat::OBERFLAECHEN,
            "farben": kat::FARBEN,
        }))
    }

    /// Furniture in trade for way `weg` (`geschaeft`, `online`, `""` = all):
    /// `{"angebote": […], "max_menge": n, "farben": […]}` (`moebel_angebot.rs`).
    #[func]
    fn offers(weg: GString) -> GString {
        encode(&json!({
            "angebote": super::moebel_angebot::angebote(&weg.to_string()),
            "max_menge": super::moebel_angebot::max_menge(),
            "farben": kat::FARBEN,
        }))
    }

    /// `stand` with names, sizes, room and surfaces for the phone app (`wohnung_handy.rs`).
    #[func]
    fn for_phone(stand: GString) -> GString {
        encode(&super::wohnung_handy::fuer_handy(&value(&stand)))
    }

    /// Catalog of the shop app with the own storage `store` (`wohnung_handy::katalog`).
    #[func]
    fn phone_catalog(store: GString) -> GString {
        encode(&super::wohnung_handy::katalog(&value(&store)))
    }

    /// Apartments of `life` (the owner's view of `leben`) for the furnishing app; `typ` is
    /// the room model of the home (`wohnung_handy::wohnungen`).
    #[func]
    fn phone_flats(life: GString, typ: GString) -> GString {
        encode(&super::wohnung_handy::wohnungen(
            &value(&life),
            &typ.to_string(),
        ))
    }

    /// Room model and storage key of home `address` of the player `owner` (their `leben`
    /// view `life`): `{"typ", "schluessel", "fehler"}`; `address` `""` = the home they live in
    /// (`typ` then stays `""`, the game knows the model) (`wohnung_raum.rs`).
    #[func]
    fn flat_room(life: GString, owner: GString, address: GString) -> GString {
        let (owner, address) = (owner.to_string(), address.to_string());
        let key = super::wohnung_raum::schluessel(&owner, &address);
        if address.is_empty() {
            return encode(&json!({"typ": "", "schluessel": key, "fehler": ""}));
        }
        match super::wohnung_raum::einrichtbar(&value(&life), &address) {
            Ok(typ) => encode(&json!({"typ": typ, "schluessel": key, "fehler": ""})),
            Err(e) => encode(&json!({"typ": "", "schluessel": "", "fehler": e})),
        }
    }

    /// Ensures `owner` has a furnished apartment (starter Spilunke if new).
    /// Returns `{"wohnungen": …, "stand": …, "lager": …}` (`lager`: the owner's storage).
    #[func]
    fn ensure(raw: GString, owner: GString, typ: GString) -> GString {
        let mut w = parse(&raw);
        let owner = owner.to_string();
        let stand = einrichtung::sicherstellen(&mut w, &owner, &typ.to_string()).clone();
        let lager = w.lager.get(&owner).cloned().unwrap_or_default();
        encode(&json!({"wohnungen": w, "stand": stand, "lager": lager}))
    }

    /// Current apartment state of `owner` (starter Spilunke if absent, without mutating).
    #[func]
    fn view(raw: GString, owner: GString, typ: GString) -> GString {
        let mut w = parse(&raw);
        let stand =
            einrichtung::sicherstellen(&mut w, &owner.to_string(), &typ.to_string()).clone();
        encode(&json!(stand))
    }

    /// Dry run of one action or an array of actions on `stand` with the player's storage
    /// `store` (editor preview). Returns `{"fehler", "kosten", "erstattung"}`; `fehler` is
    /// `""` when all would pass.
    #[func]
    fn check(stand: GString, actions: GString, cash: i64, store: GString) -> GString {
        let p = super::einrichtung_probe::probieren(
            &value(&stand),
            &value(&actions),
            cash,
            &value(&store),
        );
        encode(&json!({"fehler": p.fehler, "kosten": p.kosten, "erstattung": p.erstattung}))
    }

    /// Applies an editor action (`setzen`, `bewegen`, `entfernen`, `oberflaeche`).
    /// Returns `{"wohnungen", "stand", "kosten", "erstattung", "lager", "fehler"}`.
    #[func]
    fn apply(raw: GString, owner: GString, typ: GString, action: GString, cash: i64) -> GString {
        let mut w = parse(&raw);
        match einrichtung::anwenden(
            &mut w,
            &owner.to_string(),
            &typ.to_string(),
            &value(&action),
            cash,
        ) {
            Ok(res) => encode(&json!({
                "wohnungen": w,
                "stand": res.stand,
                "kosten": res.kosten,
                "erstattung": res.erstattung,
                "lager": res.lager,
                "fehler": "",
            })),
            Err(err) => encode(&json!({
                "wohnungen": w,
                "stand": null,
                "kosten": 0,
                "erstattung": 0,
                "fehler": err,
            })),
        }
    }
}
