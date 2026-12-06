//! `IrohServer`: Annahmeseite des Listen-Servers (RELAY.md §4a), Gegenstück zu `NetServer`.
//! Meldet jede eingelassene Verbindung als `IrohLink` ([method take_links]).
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
    /// Startet mit dem Schlüssel in [param key_path] (absoluter Pfad, wird angelegt).
    /// [param zugang_json]: gespeicherter Zugang aus `welt.json`; [param angaben_json]:
    /// Name, Max, öffentlich … für den Koordinator. "" = gestartet, sonst der Fehler.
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

    #[func]
    fn is_running(&self) -> bool {
        self.gastgeber.is_some()
    }

    /// Neue eingelassene Verbindungen seit dem letzten Aufruf.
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

    /// Angaben für die nächste Meldung (Spielerzahl, Name …).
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

    /// Passwort setzen (leer = aus); alle Token verfallen. Liefert den neuen Zugang (JSON).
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

    /// Zugang zum Speichern in `welt.json` (Hash und Token-Hashes, nie das Passwort).
    #[func]
    fn access_json(&self) -> GString {
        let Some(g) = &self.gastgeber else {
            return GString::new();
        };
        gs(serde_json::to_string(&sperre(&g.zugang).daten).unwrap_or_default())
    }

    /// Zugangstoken verwerfen („alle hinauswerfen“); die Verbindungen schließt GDScript.
    #[func]
    fn forget_tokens(&self) -> GString {
        let Some(g) = &self.gastgeber else {
            return GString::new();
        };
        let mut z = sperre(&g.zugang);
        z.token_verwerfen();
        gs(serde_json::to_string(&z.daten).unwrap_or_default())
    }

    /// Neuen Code würfeln (im Hintergrund; danach in [method info_json]).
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

    /// Abmelden und schließen.
    #[func]
    fn stop(&mut self) {
        if let Some(g) = self.gastgeber.take() {
            crate::fern::laufzeit().spawn(async move { g.beenden().await });
        }
    }
}
