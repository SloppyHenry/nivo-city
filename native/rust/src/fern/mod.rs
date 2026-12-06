//! Fernzugang ohne Portfreigabe (`docs/server/RELAY.md`): reiner Rust-Teil, ohne Godot.
//! [`leitung`] ist eine Verbindung (Gast oder angenommen), [`gastgeber`] die Annahmeseite
//! des Listen-Servers. Die Godot-Klassen liegen in `iroh_link.rs` und `iroh_server.rs`.
pub mod aufloesen;
pub mod gastgeber;
pub mod lan;
pub mod leitung;
pub mod melden;
pub mod rahmen;
pub mod zugang;

use iroh::{RelayMap, RelayMode, RelayUrl};
use std::sync::OnceLock;
use tokio::runtime::Runtime;

/// Standard-Koordinator und -Relay (RELAY.md §8).
pub const KOORDINATOR: &str = "https://nivo-game.de";
pub const RELAY: &str = "https://relay.nivo-game.de";

/// Koordinator bzw. Relay: Umgebungsvariable `NIVO_KOORDINATOR` / `NIVO_RELAY`, sonst
/// nivo-game.de (für lokale Läufe, z. B. `NIVO_KOORDINATOR=http://127.0.0.1:24570`).
pub fn koordinator() -> String {
    std::env::var("NIVO_KOORDINATOR").unwrap_or_else(|_| KOORDINATOR.into())
}

pub fn relay() -> String {
    std::env::var("NIVO_RELAY").unwrap_or_else(|_| RELAY.into())
}

/// Eine Laufzeit für alle Verbindungen (zwei Arbeiter reichen für ein Spiel).
pub fn laufzeit() -> &'static Runtime {
    static RT: OnceLock<Runtime> = OnceLock::new();
    RT.get_or_init(|| {
        tokio::runtime::Builder::new_multi_thread()
            .worker_threads(2)
            .thread_name("nivo-fern")
            .enable_all()
            .build()
            .expect("Tokio-Laufzeit")
    })
}

/// Relay-Einstellung aus einer URL; leer oder `aus` schaltet das Relay ab.
pub fn relay_modus(url: &str) -> RelayMode {
    match url.parse::<RelayUrl>() {
        Ok(u) if !url.is_empty() && url != "aus" => RelayMode::Custom(RelayMap::from(u)),
        _ => RelayMode::Disabled,
    }
}

/// Jetzt in Sekunden seit 1970.
pub fn jetzt() -> i64 {
    std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .map_or(0, |d| d.as_secs() as i64)
}

#[cfg(test)]
mod tests;
