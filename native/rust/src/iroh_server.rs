//! `IrohServer`: accepting side of the listen server, counterpart to `NetServer`.
//! Reports every admitted connection as an `IrohLink` ([method take_links]).
use crate::fern::gastgeber::{Gastgeber, GastgeberRef, schluessel};
use crate::fern::zugang::Gespeichert;
use crate::iroh_link::{IrohLink, gs};
use godot::prelude::*;
use serde_json::{Value, json};

#[derive(GodotClass)]
#[class(init, base = RefCounted)]
pub struct IrohServer {
    gastgeber: Option<GastgeberRef>,
}

fn sperre<T>(m: &std::sync::Mutex<T>) -> std::sync::MutexGuard<'_, T> {
    m.lock().unwrap_or_else(|e| e.into_inner())
}

#[godot_api]
impl IrohServer {
    /// Starts with the key in [param key_path] (absolute path, created if missing).
    /// [param zugang_json]: stored access data of the world (`zugang.json`); [param angaben_json]:
    /// name, max, public … for the coordinator. "" = started, otherwise the error.
    #[func]
    fn start(
        &mut self,
        key_path: GString,
        zugang_json: GString,
        koordinator: GString,
        relay: GString,
        angaben_json: GString,
    ) -> GString {
        let k = match schluessel(std::path::Path::new(&key_path.to_string())) {
            Ok(k) => k,
            Err(e) => return gs(e),
        };
        let zugang: Gespeichert =
            serde_json::from_str(&zugang_json.to_string()).unwrap_or_default();
        let angaben: Value = serde_json::from_str(&angaben_json.to_string()).unwrap_or(json!({}));
        let oder = |g: GString, s: &str| {
            if g.is_empty() {
                s.to_string()
            } else {
                g.to_string()
            }
        };
        let (ko, re) = (
            oder(koordinator, &crate::fern::koordinator()),
            oder(relay, &crate::fern::relay()),
        );
        let (ko, re) = (if ko == "aus" { String::new() } else { ko }, re);
        match crate::fern::laufzeit().block_on(Gastgeber::starten(k, zugang, ko, re, angaben)) {
            Ok(g) => {
                self.gastgeber = Some(g);
                GString::new()
            }
            Err(e) => gs(e),
        }
    }

    /// Starts an endpoint for the phone app only (single player and hosting alike):
    /// key in [param key_path], [param relay] "" = default. "" = started, otherwise the error.
    #[func]
    fn start_phone(&mut self, key_path: GString, relay: GString) -> GString {
        let k = match schluessel(std::path::Path::new(&key_path.to_string())) {
            Ok(k) => k,
            Err(e) => return gs(e),
        };
        let re = if relay.is_empty() {
            crate::fern::relay()
        } else {
            relay.to_string()
        };
        match crate::fern::laufzeit().block_on(Gastgeber::nur_handy(k, re)) {
            Ok(g) => {
                self.gastgeber = Some(g);
                GString::new()
            }
            Err(e) => gs(e),
        }
    }

    /// A new random pairing key.
    #[func]
    fn new_pairing_key() -> GString {
        gs(crate::fern::handy::neuer_schluessel())
    }

    /// Lets phones with [param key] in as account [param konto]; "" key = nobody.
    #[func]
    fn set_pairing(&self, key: GString, konto: GString, nick: GString, name: GString) {
        let Some(g) = &self.gastgeber else {
            return;
        };
        *sperre(&g.handy) = (!key.is_empty()).then(|| crate::fern::handy::Kopplung {
            schluessel: key.to_string(),
            konto: konto.to_string(),
            nick: nick.to_string(),
            name: name.to_string(),
        });
    }

    /// Lets the phone app of Nivo account [param konto] (`k<number>`) in with a token for
    /// this endpoint; "" = nobody (the key pairing keeps working).
    #[func]
    fn set_account(&self, konto: GString, nick: GString, name: GString) {
        let Some(g) = &self.gastgeber else {
            return;
        };
        let mut z = sperre(&g.konto);
        z.konto = konto.to_string();
        z.nick = nick.to_string();
        z.name = name.to_string();
    }

    /// Fetches the coordinator key for account tokens in the background ([param cache_path]:
    /// absolute file, keeps it for offline starts; [param koordinator] "" = default).
    #[func]
    fn load_account_key(&self, koordinator: GString, cache_path: GString) {
        let Some(g) = self.gastgeber.clone() else {
            return;
        };
        let ko = if koordinator.is_empty() {
            crate::fern::koordinator()
        } else {
            koordinator.to_string()
        };
        let cache = std::path::PathBuf::from(cache_path.to_string());
        crate::fern::laufzeit().spawn(async move {
            if let Some(k) = crate::fern::konto::schluessel_laden(&ko, &cache).await {
                sperre(&g.konto).schluessel = Some(k);
            }
        });
    }

    /// JSON for the coordinator's "where am I" report: {ziel, adressen, relay}.
    #[func]
    fn phone_target_json(&self) -> GString {
        let Some(g) = &self.gastgeber else {
            return "{}".into();
        };
        let adressen = crate::fern::melden::adressen(&g.endpoint.addr());
        let v = json!({"ziel": format!("{}{}", crate::fern::konto::ZIEL, g.id), "adressen": adressen, "relay": g.relay});
        v.to_string().as_str().into()
    }

    /// Text of the pairing QR code; "" without pairing.
    #[func]
    fn pairing_link(&self) -> GString {
        self.gastgeber
            .as_ref()
            .map_or_else(GString::new, |g| gs(crate::fern::handy::link_von(g)))
    }

    /// New phone connections since the last call.
    #[func]
    fn take_phones(&self) -> Array<Gd<IrohLink>> {
        let Some(g) = &self.gastgeber else {
            return Array::new();
        };
        sperre(&g.handys).drain(..).map(IrohLink::aus).collect()
    }

    #[func]
    fn is_running(&self) -> bool {
        self.gastgeber.is_some()
    }

    /// New admitted connections since the last call.
    #[func]
    fn take_links(&self) -> Array<Gd<IrohLink>> {
        let Some(g) = &self.gastgeber else {
            return Array::new();
        };
        sperre(&g.neue).drain(..).map(IrohLink::aus).collect()
    }

    /// JSON: id, code, status, passwort, direkt, relay.
    #[func]
    fn info_json(&self) -> GString {
        let Some(g) = &self.gastgeber else {
            return "{}".into();
        };
        let (d, r) = g.zaehlen();
        json!({
            "id": g.id, "code": *sperre(&g.code), "status": *sperre(&g.status),
            "passwort": sperre(&g.zugang).noetig(), "direkt": d, "relay": r,
        })
        .to_string()
        .as_str()
        .into()
    }

    /// Details for the next report (player count, name …).
    #[func]
    fn set_info(&self, angaben_json: GString) {
        if let (Some(g), Ok(v)) = (
            &self.gastgeber,
            serde_json::from_str::<Value>(&angaben_json.to_string()),
        ) {
            *sperre(&g.angaben) = v;
            g.ankuendigen();
        }
    }

    /// Set the password (empty = off); all tokens expire. Returns the new access data (JSON).
    #[func]
    fn set_password(&self, passwort: GString) -> GString {
        let Some(g) = &self.gastgeber else {
            return GString::new();
        };
        let daten = {
            let mut z = sperre(&g.zugang);
            z.setzen(&passwort.to_string());
            serde_json::to_string(&z.daten).unwrap_or_default()
        };
        g.ankuendigen();
        gs(daten)
    }

    /// Access data to store in the world's `zugang.json` (hash and token hashes, never the password).
    #[func]
    fn access_json(&self) -> GString {
        let Some(g) = &self.gastgeber else {
            return GString::new();
        };
        gs(serde_json::to_string(&sperre(&g.zugang).daten).unwrap_or_default())
    }

    /// Discard access tokens ("kick everyone"); GDScript closes the connections.
    #[func]
    fn forget_tokens(&self) -> GString {
        let Some(g) = &self.gastgeber else {
            return GString::new();
        };
        let mut z = sperre(&g.zugang);
        z.token_verwerfen();
        gs(serde_json::to_string(&z.daten).unwrap_or_default())
    }

    /// Roll a new code (in the background; afterwards in [method info_json]).
    #[func]
    fn reroll_code(&self) {
        if let Some(g) = self.gastgeber.clone() {
            crate::fern::laufzeit().spawn(async move {
                if let Err(e) = g.code_neu().await {
                    *sperre(&g.status) = e;
                }
            });
        }
    }

    /// Sign off and close.
    #[func]
    fn stop(&mut self) {
        if let Some(g) = self.gastgeber.take() {
            crate::fern::laufzeit().spawn(async move { g.beenden().await });
        }
    }
}
