//! Godot binding (`LifeNative`): JSON text in, JSON text out, no rules of its own.
//!
//! Changing calls return `{"leben": …, "abrechnung": … | null, "fehler": ""}`. The section is
//! read, settled and then changed, so a finished shift is never lost (`end_shift` settles itself).

use godot::prelude::*;
use serde_json::{Value, json};

use super::jobs::{self, Abrechnung};
use super::lesen::lesen;
use super::praesenz::Praesenz;
use super::{Fehler, Leben, handy, inventar, kontakte, minispiel, npc_auftrag, wohnen};
use super::{eauto, eigentum, geraet};

fn value(raw: &GString) -> Value {
    serde_json::from_str(&raw.to_string()).unwrap_or(Value::Null)
}

fn parse(raw: &GString, now: i64) -> Leben {
    lesen(&value(raw), now)
}

fn encode(value: &Value) -> GString {
    GString::from(&value.to_string())
}

fn change(
    raw: &GString,
    now: i64,
    op: impl FnOnce(&mut Leben) -> Result<Option<Abrechnung>, Fehler>,
) -> GString {
    change_with(raw, now, |leben, _| op(leben))
}

/// Like [`change`]; the operation may also charge `kosten` (CR to book from cash now) or give
/// back an `erstattung` of a finished charge (`eauto.rs`).
pub(super) fn change_with(
    raw: &GString,
    now: i64,
    op: impl FnOnce(&mut Leben, &mut Extra) -> Result<Option<Abrechnung>, Fehler>,
) -> GString {
    let mut leben = parse(raw, now);
    let settled = jobs::abrechnen(&mut leben, now);
    let rent = eigentum::abrechnen(&mut leben, now);
    let mut extra = Extra {
        erstattung: eauto::abrechnen(&mut leben, now, false),
        kosten: 0,
        erloes: 0,
    };
    let before = leben.clone();
    let (done, error) = match op(&mut leben, &mut extra) {
        Ok(done) => (done, ""),
        Err(error) => {
            // A refused request changes nothing (the settling above stays).
            leben = before;
            extra.kosten = 0;
            extra.erloes = 0;
            (None, error.text())
        }
    };
    // A shift that ends at the same moment is paid together with the request's pay.
    let paid = match (settled, done) {
        (Some(shift), Some(mut own)) => {
            own.lohn += shift.lohn;
            Some(own)
        }
        (shift, own) => own.or(shift),
    };
    encode(&json!({
        "leben": leben,
        "abrechnung": paid,
        "fehler": error,
        "kosten": extra.kosten,
        "erstattung": extra.erstattung,
        "miete": rent,
        "erloes": extra.erloes,
    }))
}

pub(super) struct Extra {
    erstattung: Option<eauto::Erstattung>,
    pub(super) kosten: i64,
    /// CR from a sale, paid out.
    erloes: i64,
}

/// Several refunds in one call (settled and stopped) add up.
fn erstatten(extra: &mut Extra, neu: Option<eauto::Erstattung>) {
    extra.erstattung = match (extra.erstattung.take(), neu) {
        (Some(mut a), Some(b)) => {
            a.betrag += b.betrag;
            a.wh += b.wh;
            a.kosten += b.kosten;
            Some(a)
        }
        (a, b) => a.or(b),
    };
}

#[derive(GodotClass)]
#[class(no_init, base = RefCounted)]
pub struct LifeNative;

#[godot_api]
impl LifeNative {
    /// The validated section; "" gives the life of a new player.
    #[func]
    fn sanitize(raw: GString, now: i64) -> GString {
        encode(&json!(parse(&raw, now)))
    }

    /// The section with `name` (and `rolle` for NPCs) added to the contacts.
    /// `names` maps player ids to display names.
    #[func]
    fn view(raw: GString, names: GString, now: i64) -> GString {
        let names = value(&names);
        let mut out = json!(parse(&raw, now));
        kontakte::beschriften(&mut out, &names);
        inventar::beschriften(&mut out, "inventar");
        let mut offer = json!(npc_auftrag::angebot(&parse(&raw, now)));
        for def in offer.as_array_mut().into_iter().flatten() {
            for key in ["mitgeben", "braucht", "belohnung"] {
                inventar::beschriften(def, key);
            }
        }
        out["npc_angebot"] = offer;
        if let Some(f) = eauto::auto(&parse(&raw, now))
            && let Some(list) = out["fahrzeuge"].as_array_mut()
        {
            for entry in list.iter_mut().filter(|e| e["typ"] == eauto::TYP) {
                entry["reichweite_m"] = json!(eauto::reichweite(f));
            }
        }
        if let Some(result) = out.pointer_mut("/minispiel/ergebnis") {
            inventar::beschriften(result, "gegenstaende");
        }
        encode(&out)
    }

    /// The validated phone settings; "" gives the defaults.
    /// Gives the player a primary apartment if they have none (`wohnen.rs`).
    /// `houses`: `[{"id", "x", "z", "plaetze"}]`, `taken`: house ids of all other
    /// players' apartments. Returns `{"leben": …, "neu": bool}`.
    #[func]
    fn assign_home(
        raw: GString,
        houses: GString,
        taken: GString,
        near_x: f64,
        near_z: f64,
        now: i64,
    ) -> GString {
        let mut leben = parse(&raw, now);
        let haeuser = wohnen::haeuser(&value(&houses));
        let belegt: Vec<String> = value(&taken)
            .as_array()
            .map(|a| {
                a.iter()
                    .filter_map(|v| v.as_str().map(str::to_string))
                    .collect()
            })
            .unwrap_or_default();
        let neu = wohnen::zuteilen(&mut leben, &haeuser, &belegt, (near_x, near_z), now);
        encode(&json!({"leben": leben, "neu": neu}))
    }

    #[func]
    fn sanitize_phone(raw: GString) -> GString {
        encode(&json!(handy::lesen(&value(&raw))))
    }

    /// `{"handy": …, "fehler": ""}`; an invalid change leaves everything as it was.
    #[func]
    fn change_phone(raw: GString, change: GString) -> GString {
        let mut phone = handy::lesen(&value(&raw));
        let error = handy::aendern(&mut phone, &value(&change))
            .err()
            .unwrap_or("");
        encode(&json!({"handy": phone, "fehler": error}))
    }

    #[func]
    fn settle(raw: GString, now: i64) -> GString {
        change(&raw, now, |_| Ok(None))
    }

    #[func]
    fn start_shift(raw: GString, job: GString, now: i64) -> GString {
        change(&raw, now, |leben| {
            jobs::schicht_starten(leben, &job.to_string(), now).map(|()| None)
        })
    }

    #[func]
    fn end_shift(raw: GString, now: i64) -> GString {
        // Not through `change`: a shift that has just finished counts as ended, not as an error.
        let mut leben = parse(&raw, now);
        let (done, error) = match jobs::schicht_beenden(&mut leben, now) {
            Ok(done) => (Some(done), ""),
            Err(error) => (None, error.text()),
        };
        encode(&json!({"leben": leben, "abrechnung": done, "fehler": error}))
    }

    /// Makes the owned phone `device` the one in use.
    #[func]
    fn choose_device(raw: GString, device: GString, now: i64) -> GString {
        change(&raw, now, |leben| {
            geraet::waehlen(leben, &device.to_string()).map(|()| None)
        })
    }

    /// Puts an owned case on a phone; "" takes it off.
    #[func]
    fn set_case(raw: GString, device: GString, case: GString, now: i64) -> GString {
        change(&raw, now, |leben| {
            geraet::huelle_setzen(leben, &device.to_string(), &case.to_string()).map(|()| None)
        })
    }

    /// Raises (or lowers) the standing, e.g. for a confirmed order of the market.
    #[func]
    fn gain_standing(raw: GString, amount: i64, now: i64) -> GString {
        change(&raw, now, |leben| {
            leben.ruf.aendern(amount, 0);
            Ok(None)
        })
    }

    /// Changes standing and street cred at once (jobs in the street, the police).
    #[func]
    fn change_reputation(raw: GString, standing: i64, cred: i64, now: i64) -> GString {
        change(&raw, now, |leben| {
            leben.ruf.aendern(standing, cred);
            Ok(None)
        })
    }

    /// `action`: "annehmen" takes order `id`, "abgeben" hands the taken one in, anything else
    /// gives it up.
    #[func]
    fn npc_order(raw: GString, action: GString, id: GString, now: i64) -> GString {
        change(&raw, now, |leben| match action.to_string().as_str() {
            "annehmen" => npc_auftrag::annehmen(leben, &id.to_string(), now).map(|()| None),
            "abgeben" => npc_auftrag::abgeben(leben).map(Some),
            _ => npc_auftrag::abbrechen(leben).map(|()| None),
        })
    }

    /// `action` "starten" begins a round of `game`, anything else ends the running one with
    /// the served orders `answers` (JSON list of lists).
    #[func]
    fn minigame(
        raw: GString,
        action: GString,
        game: GString,
        answers: GString,
        now: i64,
    ) -> GString {
        change(&raw, now, |leben| {
            if action == "starten" {
                minispiel::starten(leben, &game.to_string(), now).map(|()| None)
            } else {
                minispiel::beenden(leben, &value(&answers), now).map(Some)
            }
        })
    }

    /// `action`: "wegwerfen" drops `count` pieces of `item`, "verkaufen" sells them for CR,
    /// "benutzen" eats, drinks, reads … one.
    #[func]
    fn item_action(raw: GString, action: GString, item: GString, count: i64, now: i64) -> GString {
        change(&raw, now, |leben| match action.to_string().as_str() {
            "wegwerfen" => inventar::wegwerfen(leben, &item.to_string(), count).map(|()| None),
            "verkaufen" => inventar::verkaufen(leben, &item.to_string(), count).map(Some),
            "benutzen" => inventar::benutzen(leben, &item.to_string(), now).map(|()| None),
            // From the own fridge (`einrichtung_nutzung`): the server decided it.
            "erhalten" => {
                let p = inventar::Posten {
                    id: item.to_string(),
                    anzahl: count,
                };
                inventar::erhalten(leben, &[p]).map(|()| None)
            }
            _ => Err(Fehler::GegenstandUnbekannt),
        })
    }

    /// Battery and charging numbers for the apps.
    #[func]
    fn car_rates() -> GString {
        encode(&json!({
            "preis_zehntel_kwh": eauto::PREIS_ZEHNTEL_KWH,
            "leistung_wh_s": eauto::LEISTUNG_WH_S,
            "verbrauch_wh_m": eauto::VERBRAUCH_WH_M,
            "akku_wh": eauto::AKKU_WH,
            "lade_abstand_m": eauto::LADE_ABSTAND,
        }))
    }

    /// The car drove `meters` and is now at (x, z).
    #[func]
    fn drive(raw: GString, meters: f64, x: f64, z: f64, now: i64) -> GString {
        change_with(&raw, now, |leben, extra| {
            erstatten(extra, eauto::fahren(leben, meters, x, z, now));
            Ok(None)
        })
    }

    /// The player got out: the car stays at (x, z).
    #[func]
    fn park(raw: GString, x: f64, z: f64, now: i64) -> GString {
        change(&raw, now, |leben| {
            eauto::abstellen(leben, x, z);
            Ok(None)
        })
    }

    /// Starts charging at station `id` at (x, z), "" = unknown station; `cash` is what may be
    /// paid. `kosten` in the answer is the price to book now.
    #[func]
    fn start_charge(raw: GString, id: GString, x: f64, z: f64, cash: i64, now: i64) -> GString {
        change_with(&raw, now, |leben, extra| {
            if id.is_empty() {
                return Err(Fehler::SaeuleUnbekannt);
            }
            let id = id.to_string();
            let ort = eauto::Ort { id: &id, x, z };
            extra.kosten = eauto::laden_starten(leben, &ort, cash, now)?;
            Ok(None)
        })
    }

    /// Apartment actions: `kaufen` (cash may be paid), `eigenbedarf`, `vermieten`,
    /// `verkaufen`. `kosten` / `erloes` in the answer are booked by the caller. `premium`:
    /// percent more on rent and sale for its furnishing (`einrichtung_wert::aufschlag`).
    #[func]
    fn flat_action(
        raw: GString,
        action: GString,
        address: GString,
        cash: i64,
        now: i64,
        premium: i64,
    ) -> GString {
        change_with(&raw, now, |leben, extra| {
            let a = address.to_string();
            match action.to_string().as_str() {
                "kaufen" => extra.kosten = eigentum::kaufen(leben, &a, cash, now)?,
                "eigenbedarf" => eigentum::eigenbedarf(leben, &a, now)?,
                "vermieten" => eigentum::vermieten(leben, &a, now, premium)?,
                "verkaufen" => extra.erloes = eigentum::verkaufen(leben, &a, premium)?,
                _ => return Err(Fehler::WohnungUnbekannt),
            }
            Ok(None)
        })
    }

    /// Rest after sleeping at home: `percent` more pay for `seconds` (`jobs::ausruhen`).
    #[func]
    fn rest(raw: GString, percent: i64, seconds: i64, now: i64) -> GString {
        change(&raw, now, |leben| {
            jobs::ausruhen(leben, percent, seconds, now);
            Ok(None)
        })
    }

    #[func]
    fn end_charge(raw: GString, now: i64) -> GString {
        change_with(&raw, now, |leben, extra| {
            let back = eauto::laden_beenden(leben, now)?;
            erstatten(extra, Some(back));
            Ok(None)
        })
    }

    #[func]
    fn change_contact(raw: GString, id: GString, add: bool, known: bool, now: i64) -> GString {
        change(&raw, now, |leben| {
            kontakte::aendern(leben, &id.to_string(), add, known, now).map(|()| None)
        })
    }
}

/// Godot binding of [`Praesenz`]: who has the phone app open.
#[derive(GodotClass)]
#[class(init, base = RefCounted)]
pub struct PhonePresenceNative {
    inner: Praesenz,
}

#[godot_api]
impl PhonePresenceNative {
    /// True if the account's state changed.
    #[func]
    fn report(&mut self, account: GString, connection: i64, open: bool, now_ms: i64) -> bool {
        self.inner
            .melden(&account.to_string(), connection, open, now_ms)
    }

    /// Accounts whose apps have gone quiet since the last call.
    #[func]
    fn expire(&mut self, now_ms: i64) -> PackedStringArray {
        let gone = self.inner.verfallen(now_ms);
        gone.iter().map(GString::from).collect()
    }

    #[func]
    fn close_all(&mut self, account: GString) -> bool {
        self.inner.alle_zu(&account.to_string())
    }

    #[func]
    fn is_open(&self, account: GString) -> bool {
        self.inner.ist_offen(&account.to_string())
    }
}
