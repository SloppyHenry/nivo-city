//! Heimnetz ohne Internet: Der Listen-Server kündigt sich per mDNS an, Gäste lauschen
//! ([`Suche`]) und wählen ihn über die ID an, ohne Koordinator. Die Ankündigung trägt
//! nur den Servernamen und ob ein Passwort nötig ist (`<0|1>|<Name>`), nie Geheimes.
use iroh::address_lookup::UserData;
use iroh::{EndpointId, SecretKey};
use iroh_mdns_address_lookup::{DiscoveryEvent, MdnsAddressLookup, MdnsAddressLookupBuilder};
use n0_future::StreamExt;
use serde_json::{Value, json};
use std::collections::HashMap;
use std::sync::{Arc, Mutex};

/// mDNS-Dienstname: nur Nivo-City-Server, keine anderen iroh-Programme im Netz.
pub const DIENST: &str = "nivo-city";

/// Server im Heimnetz ankündigen (und Gäste dürfen ihn über mDNS finden).
pub fn ankuendigen() -> MdnsAddressLookupBuilder {
    MdnsAddressLookup::builder()
        .service_name(DIENST)
        .advertise(true)
}

/// Nur lauschen: für Gäste, damit eine ID im Heimnetz ohne Koordinator auflösbar ist.
pub fn lauschen() -> MdnsAddressLookupBuilder {
    MdnsAddressLookup::builder()
        .service_name(DIENST)
        .advertise(false)
}

/// Ankündigungstext aus den Angaben des Servers (Name gekürzt auf die mDNS-Grenze).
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

/// Ankündigungstext → (Passwort nötig, Name).
pub fn lesen(t: &str) -> (bool, String) {
    match t.split_once('|') {
        Some((p, n)) => (p == "1", n.to_string()),
        None => (false, t.to_string()),
    }
}

/// Gefundene Server, laufend aktualisiert, bis die Suche fallen gelassen wird.
pub struct Suche {
    gefunden: Arc<Mutex<HashMap<EndpointId, Value>>>,
    _dienst: MdnsAddressLookup,
    lauf: tokio::task::JoinHandle<()>,
}

impl Suche {
    /// Muss innerhalb der Tokio-Laufzeit gerufen werden.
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

    /// Alle derzeit bekannten Server (nach Name sortiert).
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
