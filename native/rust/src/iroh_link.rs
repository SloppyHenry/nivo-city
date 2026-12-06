//! `IrohLink`: connection to a server via its server ID (docs/multiplayer/REMOTE_ACCESS.md).
//! Same role as `NetLink`, but as a mailbox: GDScript (`iroh_game_link.gd`) sends text,
//! collects text and asks for the state. States: 0 resolving, 1 connecting, 2 access,
//! 3 open, 4 closed.
use crate::fern::leitung::{Leitung, Wahl};
use godot::prelude::*;
use serde_json::json;

#[derive(GodotClass)]
#[class(no_init, base = RefCounted)]
pub struct IrohLink {
    leitung: Leitung,
}

/// Rust-Text → Godot-Text.
pub fn gs(t: String) -> GString {
    GString::from(t.as_str())
}

impl IrohLink {
    pub fn aus(leitung: Leitung) -> Gd<IrohLink> {
        Gd::from_object(IrohLink { leitung })
    }
}

#[godot_api]
impl IrohLink {
    /// true if [param eingabe] is a code, a link or a full ID.
    #[func]
    fn is_iroh_address(eingabe: GString) -> bool {
        crate::fern::aufloesen::lesen(&eingabe.to_string()).is_some()
    }

    /// Normal form: `NIVO-XXXX-XXXX` or full ID (Base32); "" otherwise.
    #[func]
    fn normalize(eingabe: GString) -> GString {
        match crate::fern::aufloesen::lesen(&eingabe.to_string()) {
            Some(crate::fern::aufloesen::Ziel::Code(c)) => gs(c),
            Some(crate::fern::aufloesen::Ziel::Id(k)) => gs(crate::fern::melden::id_text(&k)),
            None => GString::new(),
        }
    }

    /// Connects in the background. Empty coordinator/relay settings use nivo-game.de.
    #[func]
    fn dial(
        eingabe: GString,
        koordinator: GString,
        relay: GString,
        passwort: GString,
        token: GString,
        nur_relay: bool,
    ) -> Gd<IrohLink> {
        let oder = |g: GString, s: &str| {
            if g.is_empty() {
                s.to_string()
            } else {
                g.to_string()
            }
        };
        let w = Wahl {
            eingabe: eingabe.to_string(),
            koordinator: oder(koordinator, &crate::fern::koordinator()),
            relay: oder(relay, &crate::fern::relay()),
            passwort: passwort.to_string(),
            token: token.to_string(),
            nur_relay,
        };
        IrohLink::aus(Leitung::waehlen(w))
    }

    #[func]
    fn send_text(&self, text: GString) -> bool {
        self.leitung.senden(text.to_string())
    }

    /// At most [param max] received messages.
    #[func]
    fn take_messages(&self, max: i64) -> PackedStringArray {
        self.leitung
            .abholen(max.max(0) as usize)
            .iter()
            .map(GString::from)
            .collect()
    }

    #[func]
    fn state(&self) -> i64 {
        self.leitung.phase() as i64
    }

    /// State as JSON: grund, zugang, info, server_id, direkt, rtt_ms, gegenstelle.
    #[func]
    fn status_json(&self) -> GString {
        let z = self
            .leitung
            .zustand
            .lock()
            .unwrap_or_else(|e| e.into_inner());
        json!({
            "grund": z.grund, "zugang": z.zugang, "info": z.info, "server_id": z.server_id,
            "direkt": z.direkt, "rtt_ms": z.rtt_ms, "gegenstelle": z.gegenstelle,
        })
        .to_string()
        .as_str()
        .into()
    }

    #[func]
    fn close(&self, grund: GString) {
        self.leitung.schliessen(&grund.to_string());
    }
}
