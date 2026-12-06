//! Home network without internet: the listen server announces itself via mDNS, guests listen
//! ([`Suche`]) and dial it by ID without a coordinator. The announcement carries only the
//! server name and whether a password is required (`<0|1>|<name>`), never anything secret.
use iroh::address_lookup::UserData;
use iroh::{EndpointId, SecretKey};
use iroh_mdns_address_lookup::{DiscoveryEvent, MdnsAddressLookup, MdnsAddressLookupBuilder};
use n0_future::StreamExt;
use serde_json::{Value, json};
use std::collections::HashMap;
use std::sync::{Arc, Mutex};

/// mDNS service name: Nivo City servers only, no other iroh programs on the network.
pub const DIENST: &str = "nivo-city";

/// Announce the server on the home network (and let guests find it via mDNS).
pub fn ankuendigen() -> MdnsAddressLookupBuilder {
    MdnsAddressLookup::builder()
        .service_name(DIENST)
        .advertise(true)
}

/// Listen only: for guests, so that an ID can be resolved on the home network without a coordinator.
pub fn lauschen() -> MdnsAddressLookupBuilder {
    MdnsAddressLookup::builder()
        .service_name(DIENST)
        .advertise(false)
}

/// Announcement text from the server's details (name truncated to the mDNS limit).
pub fn ankuendigung(angaben: &Value, passwort: bool) -> Option<UserData> {
    let mut t = format!(
        "{}|{}",
        u8::from(passwort),
        angaben["name"].as_str().unwrap_or("")
    );
    while t.len() > UserData::MAX_LENGTH {
        t.pop();
    }
    t.parse().ok()
}

/// Announcement text → (password required, name).
pub fn lesen(t: &str) -> (bool, String) {
    match t.split_once('|') {
        Some((p, n)) => (p == "1", n.to_string()),
        None => (false, t.to_string()),
    }
}

/// Servers found, updated continuously until the search is dropped.
pub struct Suche {
    gefunden: Arc<Mutex<HashMap<EndpointId, Value>>>,
    _dienst: MdnsAddressLookup,
    lauf: tokio::task::JoinHandle<()>,
}

impl Suche {
    /// Must be called inside the Tokio runtime.
    pub async fn starten() -> Result<Suche, String> {
        let eigen = SecretKey::generate().public();
        let dienst = lauschen().build(eigen).map_err(|e| format!("mDNS: {e}"))?;
        let gefunden: Arc<Mutex<HashMap<EndpointId, Value>>> = Arc::default();
        let mut ereignisse = dienst.subscribe().await;
        let g = gefunden.clone();
        let lauf = tokio::spawn(async move {
            while let Some(e) = ereignisse.next().await {
                let mut m = g.lock().unwrap_or_else(|e| e.into_inner());
                match e {
                    DiscoveryEvent::Discovered { endpoint_info, .. } => {
                        let (passwort, name) =
                            lesen(endpoint_info.data.user_data().map_or("", |u| u.as_ref()));
                        let adressen: Vec<String> = endpoint_info
                            .data
                            .ip_addrs()
                            .map(|a| a.to_string())
                            .collect();
                        let id = endpoint_info.endpoint_id;
                        m.insert(
                            id,
                            json!({
                                "id": super::melden::id_text(&id), "name": name,
                                "passwort": passwort, "adressen": adressen,
                            }),
                        );
                    }
                    DiscoveryEvent::Expired { endpoint_id } => {
                        m.remove(&endpoint_id);
                    }
                    _ => {}
                }
            }
        });
        Ok(Suche {
            gefunden,
            _dienst: dienst,
            lauf,
        })
    }

    /// All currently known servers (sorted by name).
    pub fn liste(&self) -> Vec<Value> {
        let m = self.gefunden.lock().unwrap_or_else(|e| e.into_inner());
        let mut v: Vec<Value> = m.values().cloned().collect();
        v.sort_by(|a, b| a["name"].as_str().cmp(&b["name"].as_str()));
        v
    }
}

impl Drop for Suche {
    fn drop(&mut self) {
        self.lauf.abort();
    }
}
