//! `IrohLanScan`: finds listen servers on the home network via mDNS, without internet and
//! without a coordinator. GDScript polls [method servers_json] regularly and then dials the
//! full server ID via `IrohLink.dial` (coordinator "off").
use crate::fern::lan::Suche;
use crate::iroh_link::gs;
use godot::prelude::*;

#[derive(GodotClass)]
#[class(init, base = RefCounted)]
pub struct IrohLanScan {
    suche: Option<Suche>,
}

#[godot_api]
impl IrohLanScan {
    /// Starts listening. "" = running, otherwise the error (e.g. no network).
    #[func]
    fn start(&mut self) -> GString {
        if self.suche.is_some() {
            return GString::new();
        }
        match crate::fern::laufzeit().block_on(Suche::starten()) {
            Ok(s) => {
                self.suche = Some(s);
                GString::new()
            }
            Err(e) => gs(e),
        }
    }

    #[func]
    fn is_running(&self) -> bool {
        self.suche.is_some()
    }

    /// JSON-Liste: id, name, passwort, adressen.
    #[func]
    fn servers_json(&self) -> GString {
        let liste = self.suche.as_ref().map(Suche::liste).unwrap_or_default();
        gs(serde_json::to_string(&liste).unwrap_or_else(|_| "[]".into()))
    }

    #[func]
    fn stop(&mut self) {
        self.suche = None;
    }
}
