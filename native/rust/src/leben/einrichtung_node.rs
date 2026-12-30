//! Godot binding of apartment furnishing (`einrichtung.rs`): JSON text in, JSON text out.

use godot::prelude::*;
use serde_json::{Value, json};

use super::einpassen;
use super::einrichtung::{self, Wohnungen};
use super::moebel_katalog as kat;
use super::umzug;

fn value(raw: &GString) -> Value {
    serde_json::from_str(&raw.to_string()).unwrap_or(Value::Null)
}

fn parse(raw: &GString) -> Wohnungen {
    einrichtung::lesen(&value(raw))
}

fn encode(v: &Value) -> GString {
    GString::from(&v.to_string())
}

fn lesen_eine(stand: &GString) -> Option<einrichtung::WohnungStand> {
    einrichtung::lesen(&json!({"eintraege": {"x": value(stand)}}))
        .eintraege
        .remove("x")
}

#[derive(GodotClass)]
#[class(no_init, base = RefCounted)]
pub struct HomeNative;

#[godot_api]
impl HomeNative {
    /// Returns the validated `wohnungen` map (on loading: nobody sits or lies anywhere,
    /// fridges are full again).
    #[func]
    fn sanitize(raw: GString) -> GString {
        let mut w = parse(&raw);
        for st in w.eintraege.values_mut() {
            st.belegt.clear();
            st.pausen.clear();
        }
        encode(&json!(w))
    }

    /// Full furniture, surface and color catalog for the client UI.
    #[func]
    fn catalog() -> GString {
        encode(&json!({
            "moebel": kat::katalog(),
            "oberflaechen": kat::OBERFLAECHEN,
            "bilder": super::einrichtung_motiv::katalog(),
            "farben": kat::FARBEN,
        }))
    }

    /// Furniture in trade for way `weg` (`geschaeft`, `online`, `""` = all):
    /// `{"angebote": […], "max_menge": n, "farben": […]}` (`moebel_angebot.rs`).
    #[func]
    fn offers(weg: GString) -> GString {
        encode(&json!({
            "angebote": super::moebel_angebot::angebote(&weg.to_string()),
            "pakete": super::einrichtung_pakete::liste(),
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
    /// view `life`; `wish`: the game's model with size): `{"typ", "schluessel", "fehler"}`;
    /// `address` `""` = the home they live in
    /// (`typ` then stays `""`, the game knows the model) (`wohnung_raum.rs`).
    #[func]
    fn flat_room(life: GString, owner: GString, address: GString, wish: GString) -> GString {
        let (owner, address) = (owner.to_string(), address.to_string());
        let key = super::wohnung_raum::schluessel(&owner, &address);
        if address.is_empty() {
            return encode(&json!({"typ": "", "schluessel": key, "fehler": ""}));
        }
        match super::wohnung_raum::einrichtbar(&value(&life), &address) {
            Ok(typ) => {
                // The game sends the model with its real size (`typ_mit_masse`).
                let wish = wish.to_string();
                let ok =
                    wish.starts_with(&format!("{typ}~")) && super::wohnung_raum::ist_wohnung(&wish);
                let typ = if ok { wish } else { typ };
                encode(&json!({"typ": typ, "schluessel": key, "fehler": ""}))
            }
            Err(e) => encode(&json!({"typ": "", "schluessel": "", "fehler": e})),
        }
    }

    /// Ensures `owner` has a furnished apartment (starter Spilunke if new).
    /// Returns `{"wohnungen", "stand", "lager", "eingelagert", "erstattung", "neue_raeume"}`
    /// (`lager`: the owner's storage; the next two: pieces put there and money back because the
    /// apartment was rebuilt, `einpassen.rs`; `neue_raeume`: `{"moebel", "geld"}` the first
    /// time after the house got new rooms, `hausraeume.rs`, else null).
    #[func]
    fn ensure(raw: GString, owner: GString, typ: GString) -> GString {
        let mut w = parse(&raw);
        let (owner, typ) = (owner.to_string(), typ.to_string());
        let umbau = einpassen::beim_betreten(&mut w, &owner, &typ);
        let stand = einrichtung::sicherstellen(&mut w, &owner, &typ).clone();
        let spieler = super::wohnung_raum::spieler_von(&owner);
        let lager = w.lager.get(spieler).cloned().unwrap_or_default();
        let (weg, geld) = umbau.unwrap_or_default();
        let neu = w.umstellung.remove(super::hausraeume::haus_von(&owner));
        encode(&json!({
            "wohnungen": w, "stand": stand, "lager": lager,
            "eingelagert": weg, "erstattung": geld, "neue_raeume": neu,
        }))
    }

    /// Models of the houses whose own rooms are open (`hausraeume.rs`), as JSON list.
    #[func]
    fn open_houses() -> GString {
        encode(&json!(super::hausraeume::FREIGEGEBEN))
    }

    /// Storeys of house `address` that brings its own rooms (`hausraeume.rs`), from the ground
    /// floor up: `[{"adresse", "name", "typ", "ort": [x, y, z], "breite", "tiefe", "hoehe"}]`;
    /// empty for every other home. `ort`: middle of its rooms in the house model.
    #[func]
    fn house_storeys(address: GString) -> GString {
        use super::hausraeume as haus;
        let eine = |(adresse, name): (String, String)| {
            let typ = haus::typ_von(&adresse)?;
            let r = haus::raum(&typ)?;
            Some(json!({
                "adresse": adresse, "name": name, "typ": typ, "ort": haus::ort(&typ),
                "breite": r.breite, "tiefe": r.tiefe, "hoehe": r.hoehe,
            }))
        };
        let alle = haus::ebenen(&address.to_string());
        encode(&json!(
            alle.into_iter().filter_map(eine).collect::<Vec<_>>()
        ))
    }

    /// Moves the homes of all players to the buildings of today (`umzug.rs`). `data`:
    /// `{"spieler": {id: {"leben", "ort"}}, "wohnungen", "haeuser": [{"id", "x", "z",
    /// "plaetze", "raum"}], "gebaeude": [{"haus", "x", "z", "zaehlung"}]}`. Returns
    /// `{"spieler": {id: {"leben", "heim", "verschoben", "gekauft", "ort", "erstattung"}},
    /// "wohnungen", "log": [text]}` with only the players something happened to.
    #[func]
    fn relocate(data: GString, now: i64) -> GString {
        encode(&umzug::aus_json(&value(&data), now))
    }

    /// Current apartment state of `owner` (starter Spilunke if absent, without mutating).
    #[func]
    fn view(raw: GString, owner: GString, typ: GString) -> GString {
        let mut w = parse(&raw);
        let (owner, typ) = (owner.to_string(), typ.to_string());
        einpassen::beim_betreten(&mut w, &owner, &typ);
        let stand = einrichtung::sicherstellen(&mut w, &owner, &typ).clone();
        encode(&json!(stand))
    }

    /// Dry run of one action or an array of actions on `stand` with the player's storage
    /// `store` (editor preview). Returns `{"fehler", "kosten", "erstattung", "flaechen"}`;
    /// `fehler` is `""` when all would pass, `flaechen` the surfaces then.
    #[func]
    fn check(stand: GString, actions: GString, cash: i64, store: GString) -> GString {
        let p = super::einrichtung_probe::probieren(
            &value(&stand),
            &value(&actions),
            cash,
            &value(&store),
        );
        encode(&json!({
            "fehler": p.fehler, "kosten": p.kosten, "erstattung": p.erstattung,
            "flaechen": p.flaechen,
        }))
    }

    /// Rooms and walls of the home `stand` that take a surface of their own
    /// (`einrichtung_bereiche.rs`): `{"raeume", "waende", "etage"}`.
    #[func]
    fn surface_areas(stand: GString) -> GString {
        encode(&lesen_eine(&stand).map_or(Value::Null, |s| {
            json!(super::einrichtung_bereiche::bereiche(&s))
        }))
    }

    /// Sheets for the areas of kind `kind` (`wand`, `boden`, `decke`) with a surface of their
    /// own, cut from the triangles `corners` with `normals` in room coordinates, floor at
    /// y = 0: surface id -> `[corners, normals]`.
    #[func]
    fn surface_sheets(
        stand: GString,
        kind: GString,
        corners: PackedVector3Array,
        normals: PackedVector3Array,
    ) -> VarDictionary {
        use super::einrichtung_zuschnitt::{Blatt, blaetter};
        let ein = |a: &PackedVector3Array| {
            a.as_slice()
                .iter()
                .map(|v| [v.x, v.y, v.z].map(f64::from))
                .collect()
        };
        let aus = |a: &[[f64; 3]]| -> PackedVector3Array {
            a.iter()
                .map(|p| Vector3::new(p[0] as f32, p[1] as f32, p[2] as f32))
                .collect()
        };
        let netz = Blatt {
            ecken: ein(&corners),
            normalen: ein(&normals),
        };
        let mut out = VarDictionary::new();
        if let Some(s) = lesen_eine(&stand) {
            for (id, b) in blaetter(&s, &kind.to_string(), &netz) {
                let paar = varray![&aus(&b.ecken), &aus(&b.normalen)];
                out.set(&GString::from(&id), &paar);
            }
        }
        out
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
                "ziele": res.ziele,
                "bericht": res.bericht,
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

    /// Uses piece `uid` in home `key` for `player` at play second `now`
    /// (`einrichtung_nutzung.rs`). Returns `{"wohnungen", "stand", "wirkung", "snack", "fehler"}`.
    #[func]
    fn use_piece(raw: GString, key: GString, uid: GString, player: GString, now: i64) -> GString {
        let mut w = parse(&raw);
        let Some(st) = w.eintraege.get_mut(&key.to_string()) else {
            return encode(&json!({"fehler": "Diese Wohnung gibt es nicht"}));
        };
        match super::einrichtung_nutzung::nutzen(st, &uid.to_string(), &player.to_string(), now) {
            Ok(wirkung) => {
                let snack = match &wirkung {
                    super::einrichtung_nutzung::Wirkung::Snack(s) => s.clone(),
                    _ => String::new(),
                };
                let stand = st.clone();
                encode(&json!({
                    "wohnungen": w, "stand": stand, "wirkung": wirkung.name(),
                    "snack": snack, "fehler": "",
                }))
            }
            Err(e) => encode(&json!({"fehler": e})),
        }
    }

    /// Presses control `part` of piece `uid` in home `key` (`einrichtung_teile.rs`): a door, tap,
    /// hob plate, light switch. Returns `{"wohnungen", "stand", "wirkung", "fehler"}`.
    #[func]
    fn use_part(raw: GString, key: GString, uid: GString, part: GString) -> GString {
        let mut w = parse(&raw);
        let Some(st) = w.eintraege.get_mut(&key.to_string()) else {
            return encode(&json!({"fehler": "Diese Wohnung gibt es nicht"}));
        };
        match super::einrichtung_teile::bedienen(st, &uid.to_string(), &part.to_string()) {
            Ok(wirkung) => {
                let stand = st.clone();
                encode(&json!({
                    "wohnungen": w, "stand": stand, "wirkung": wirkung, "fehler": "",
                }))
            }
            Err(e) => encode(&json!({"fehler": e})),
        }
    }

    /// The controls of every piece as JSON `{teil: [control]}` (`moebel_teile.json`).
    #[func]
    fn parts_table() -> GString {
        GString::from(super::einrichtung_teile::TABELLE)
    }

    /// `player` leaves every seat and bed: `{"wohnungen", "geaendert": [home keys]}`.
    #[func]
    fn leave_seats(raw: GString, player: GString) -> GString {
        let mut w = parse(&raw);
        let p = player.to_string();
        let geaendert: Vec<String> = w
            .eintraege
            .iter_mut()
            .filter_map(|(k, st)| super::einrichtung_nutzung::verlassen(st, &p).then(|| k.clone()))
            .collect();
        encode(&json!({"wohnungen": w, "geaendert": geaendert}))
    }

    /// Whether the night passes now: `{"springen", "sekunden"}` (`einrichtung_schlaf.rs`);
    /// `online`: JSON list of the ids of the players online.
    #[func]
    fn night(raw: GString, online: GString, seconds: f64) -> GString {
        let w = parse(&raw);
        let schlaefer = super::einrichtung_nutzung::schlaefer(w.eintraege.values());
        let online: Vec<String> = serde_json::from_value(value(&online)).unwrap_or_default();
        let springen = super::einrichtung_schlaf::springen(&online, &schlaefer, seconds);
        let ziel = super::einrichtung_schlaf::morgen(seconds);
        encode(&json!({"springen": springen, "sekunden": ziel, "schlaefer": schlaefer}))
    }

    /// Chooses the station of the radios in home `key`: `{"wohnungen", "stand", "fehler"}`.
    #[func]
    fn set_station(raw: GString, key: GString, station: GString) -> GString {
        let mut w = parse(&raw);
        let Some(st) = w.eintraege.get_mut(&key.to_string()) else {
            return encode(&json!({"fehler": "Diese Wohnung gibt es nicht"}));
        };
        match super::einrichtung_nutzung::sender_waehlen(st, &station.to_string()) {
            Ok(()) => {
                let stand = st.clone();
                encode(&json!({"wohnungen": w, "stand": stand, "fehler": ""}))
            }
            Err(e) => encode(&json!({"fehler": e})),
        }
    }

    /// Switches light scene `name` in home `key`: `{"wohnungen", "stand", "fehler"}`.
    #[func]
    fn scene(raw: GString, key: GString, name: GString) -> GString {
        let mut w = parse(&raw);
        let Some(st) = w.eintraege.get_mut(&key.to_string()) else {
            return encode(&json!({"fehler": "Diese Wohnung gibt es nicht"}));
        };
        match super::einrichtung_licht::szene(st, &name.to_string()) {
            Ok(()) => {
                let stand = st.clone();
                encode(&json!({"wohnungen": w, "stand": stand, "fehler": ""}))
            }
            Err(e) => encode(&json!({"fehler": e})),
        }
    }

    /// Station the radios of home `key` play now, `""` while none is on.
    #[func]
    fn station(raw: GString, key: GString) -> GString {
        let w = parse(&raw);
        let s = w
            .eintraege
            .get(&key.to_string())
            .and_then(super::einrichtung_nutzung::laeuft)
            .unwrap_or("");
        GString::from(s)
    }

    /// Home value of home `key` (`einrichtung_wert::mit_besuch`) with the goals of `player`:
    /// `{gesamt, stufe, teile, bereiche, tipps, sterne, bewertungen, ziele}`; `{}` without home.
    #[func]
    fn home_value(raw: GString, key: GString, player: GString, pets: GString) -> GString {
        let w = parse(&raw);
        let Some(st) = w.eintraege.get(&key.to_string()) else {
            return encode(&json!({}));
        };
        let mut v = super::einrichtung_wert::mit_besuch(st);
        super::einrichtung_haustier::mit_tieren(&mut v, &value(&pets));
        let schon = w
            .ziele
            .get(&player.to_string())
            .cloned()
            .unwrap_or_default();
        v["ziele"] = super::einrichtung_ziele::uebersicht(&schon);
        encode(&v)
    }

    /// Spots for up to `n` pets at home in the room of `stand`: `[[x, z], ...]`.
    #[func]
    fn pet_spots(stand: GString, n: i64) -> GString {
        let w = einrichtung::lesen(&json!({"eintraege": {"x": value(&stand)}}));
        let spots = w
            .eintraege
            .get("x")
            .map(|s| super::einrichtung_haustier::plaetze(s, n.clamp(0, 6) as usize))
            .unwrap_or_default();
        encode(&json!(spots))
    }

    /// Daily offer, collection overview and trophies of `player` on day `day`
    /// (`einrichtung_sammeln.rs`): `{tagesangebot, stile, besessen, gesamt, trophaeen}`.
    #[func]
    fn collection(raw: GString, player: GString, day: i64) -> GString {
        let w = parse(&raw);
        encode(&super::einrichtung_sammeln::uebersicht(
            &w,
            &player.to_string(),
            day,
        ))
    }

    /// Visit action on home `key` of `owner` (`einrichtung_besuch.rs`): `klingeln` (by
    /// `visitor`, `contact`: in the owner's contacts), `einlassen` (owner lets `visitor` in),
    /// `recht` (`value`: `nur_ich`/`kontakte`/`alle`), `bewerten` (`value`: stars), `darf`
    /// (only asks). Returns `{"wohnungen", "stand", "herein", "erste", "fehler"}`.
    #[func]
    #[allow(clippy::too_many_arguments)]
    fn visit(
        raw: GString,
        key: GString,
        action: GString,
        owner: GString,
        visitor: GString,
        contact: bool,
        value: GString,
        now: i64,
    ) -> GString {
        use super::einrichtung_besuch as b;
        let mut w = parse(&raw);
        let (o, v) = (owner.to_string(), visitor.to_string());
        let st = einrichtung::sicherstellen(&mut w, &key.to_string(), "");
        let mut erste = false;
        let res: Result<bool, &str> = match action.to_string().as_str() {
            "klingeln" => Ok(b::klingeln(st, &o, &v, contact, now) == b::Klingel::Herein),
            "darf" => Ok(b::darf_rein(st, &o, &v, contact, now)),
            "einlassen" => b::einlassen(st, &v, now).map(|()| true),
            "recht" => b::recht_setzen(st, &value.to_string()).map(|()| true),
            "bewerten" => {
                let sterne = value.to_string().parse::<i64>().unwrap_or(0);
                b::bewerten(st, &o, &v, sterne).map(|neu| {
                    erste = neu;
                    true
                })
            }
            _ => Err("Unbekannte Besuchs-Aktion"),
        };
        let stand = st.clone();
        match res {
            Ok(herein) => encode(&json!({
                "wohnungen": w, "stand": stand, "herein": herein, "erste": erste, "fehler": "",
            })),
            Err(e) => encode(&json!({"fehler": e})),
        }
    }

    /// Underside of the ceiling in room model `typ` (`einrichtung_decke.rs`).
    #[func]
    fn ceiling_y(typ: GString) -> f64 {
        kat::raum(&typ.to_string()).decke
    }

    /// `{teil: nutzung}` of every usable catalog piece.
    #[func]
    fn usage_table() -> GString {
        encode(&super::einrichtung_nutzung::tabelle())
    }
}
