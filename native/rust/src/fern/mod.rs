//! Remote access without port forwarding (`docs/multiplayer/REMOTE_ACCESS.md`): pure Rust part, without Godot.
//! [`leitung`] is one connection (guest or accepted), [`gastgeber`] the accepting side
//! of the listen server. The Godot classes are in `iroh_link.rs` and `iroh_server.rs`.
pub mod aufloesen;
pub mod gastgeber;
pub mod handy;
pub mod konto;
pub mod lan;
pub mod leitung;
pub mod melden;
pub mod rahmen;
pub mod zugang;

use iroh::{RelayMap, RelayMode, RelayUrl};
use std::sync::OnceLock;
use tokio::runtime::Runtime;

/// Default coordinator and relay.
pub const KOORDINATOR: &str = "https://nivo-game.de";
pub const RELAY: &str = "https://relay.nivo-game.de";

/// Coordinator and relay: environment variables `NIVO_KOORDINATOR` / `NIVO_RELAY`, otherwise
/// nivo-game.de (for local runs, e.g. `NIVO_KOORDINATOR=http://127.0.0.1:24570`).
pub fn koordinator() -> String {
    std::env::var("NIVO_KOORDINATOR").unwrap_or_else(|_| KOORDINATOR.into())
}

pub fn relay() -> String {
    std::env::var("NIVO_RELAY").unwrap_or_else(|_| RELAY.into())
}

/// One runtime for all connections (two workers are enough for a game).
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

/// Relay setting from a URL; empty or `aus` turns the relay off.
pub fn relay_modus(url: &str) -> RelayMode {
    match url.parse::<RelayUrl>() {
        Ok(u) if !url.is_empty() && url != "aus" => RelayMode::Custom(RelayMap::from(u)),
        _ => RelayMode::Disabled,
    }
}

/// Now in seconds since 1970.
pub fn jetzt() -> i64 {
    std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .map_or(0, |d| d.as_secs() as i64)
}

#[cfg(test)]
mod handy_tests;
#[cfg(test)]
mod tests;
