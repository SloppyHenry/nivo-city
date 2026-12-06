//! Input → target: code (`NIVO-XXXX-XXXX`), link (`nivo://join/…`) or full ID.
//! Asks the coordinator (`GET /v1/aufloesen/<code|id>`) for ID, addresses and relay.
use super::melden::id_lesen;
use iroh::{EndpointAddr, PublicKey, RelayUrl, TransportAddr};
use serde_json::Value;

/// Characters of the codes (as in the coordinator): without 0/O/1/I/L.
const ALPHABET: &str = "23456789ABCDEFGHJKMNPQRSTUVWXYZ";

/// Was eingegeben wurde.
#[derive(Debug, Clone, PartialEq)]
pub enum Ziel {
    Code(String),
    Id(PublicKey),
}

/// Code in normal form, link without prefix, or full ID; `None` for anything else.
pub fn lesen(eingabe: &str) -> Option<Ziel> {
    let t = eingabe.trim();
    let t = t
        .strip_prefix("nivo://join/")
        .or_else(|| t.strip_prefix("NIVO://JOIN/"))
        .unwrap_or(t);
    let t = t.split('#').next().unwrap_or(t).trim_end_matches('/');
    if let Some(k) = id_lesen(t) {
        return Some(Ziel::Id(k));
    }
    let gross = t.to_ascii_uppercase();
    let rest = gross.strip_prefix("NIVO").unwrap_or(&gross);
    let z: String = rest.chars().filter(|c| *c != '-' && *c != ' ').collect();
    (z.len() == 8 && z.chars().all(|c| ALPHABET.contains(c)))
        .then(|| Ziel::Code(format!("NIVO-{}-{}", &z[..4], &z[4..])))
}

/// Coordinator answer → address for iroh. Without a relay entry, `relay` applies.
pub fn adresse(id: PublicKey, info: &Value, relay: &str, nur_relay: bool) -> EndpointAddr {
    let mut a: Vec<TransportAddr> = Vec::new();
    let r = info["relay"]
        .as_str()
        .filter(|r| !r.is_empty())
        .unwrap_or(relay);
    if let Ok(u) = r.parse::<RelayUrl>() {
        a.push(TransportAddr::Relay(u));
    }
    if !nur_relay {
        for s in info["adressen"]
            .as_array()
            .into_iter()
            .flatten()
            .filter_map(|x| x.as_str())
        {
            if let Ok(ip) = s.parse() {
                a.push(TransportAddr::Ip(ip));
            }
        }
    }
    EndpointAddr::from_parts(id, a)
}

/// Asks the coordinator; with a full ID an error does not abort (home network, offline).
pub async fn fragen(koordinator: &str, ziel: &Ziel) -> Result<(PublicKey, Value), String> {
    let schluessel = match ziel {
        Ziel::Code(c) => c.clone(),
        Ziel::Id(k) => super::melden::id_text(k),
    };
    let url = format!(
        "{}/v1/aufloesen/{schluessel}",
        koordinator.trim_end_matches('/')
    );
    // Home network without a coordinator: the full ID is enough, mDNS supplies the addresses.
    if let (Ziel::Id(k), "" | "aus") = (ziel, koordinator) {
        return Ok((*k, Value::Null));
    }
    let antwort = async {
        let c = reqwest::Client::builder()
            .timeout(std::time::Duration::from_secs(8))
            .build()
            .map_err(|e| e.to_string())?;
        let r = c
            .get(&url)
            .send()
            .await
            .map_err(|e| format!("Koordinator nicht erreicht: {e}"))?;
        let status = r.status();
        let v: Value = r.json().await.unwrap_or_default();
        match status.as_u16() {
            200 => Ok(v),
            404 => Err(
                "Diesen Server kennt der Koordinator nicht (Code falsch oder Server gesperrt)."
                    .to_string(),
            ),
            429 => Err("Zu viele Anfragen, bitte kurz warten.".to_string()),
            _ => Err(v["text"]
                .as_str()
                .map(String::from)
                .unwrap_or_else(|| format!("Koordinator: {status}"))),
        }
    }
    .await;
    match (ziel, antwort) {
        (_, Ok(v)) => {
            let id = v["id"]
                .as_str()
                .and_then(id_lesen)
                .ok_or("Koordinator: ID fehlt")?;
            if matches!(ziel, Ziel::Id(k) if *k != id) {
                return Err("Koordinator nennt eine andere ID".into());
            }
            Ok((id, v))
        }
        (Ziel::Id(k), Err(_)) => Ok((*k, Value::Null)),
        (Ziel::Code(_), Err(e)) => Err(e),
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;

    #[test]
    fn eingaben() {
        let k = iroh::SecretKey::from_bytes(&[5u8; 32]).public();
        let id = super::super::melden::id_text(&k);
        assert_eq!(
            lesen("nivo-7k3q-m9xa"),
            Some(Ziel::Code("NIVO-7K3Q-M9XA".into()))
        );
        assert_eq!(
            lesen("nivo://join/NIVO-7K3Q-M9XA#token"),
            Some(Ziel::Code("NIVO-7K3Q-M9XA".into()))
        );
        assert_eq!(lesen(&format!("nivo://join/{id}")), Some(Ziel::Id(k)));
        assert_eq!(lesen(&id.to_uppercase()), Some(Ziel::Id(k)));
        assert_eq!(lesen("192.168.1.5:24560"), None);
        assert_eq!(lesen("nivo-city.de"), None);
        assert_eq!(lesen("NIVO-0000-1111"), None);
    }

    #[test]
    fn adresse_aus_info() {
        let k = iroh::SecretKey::from_bytes(&[5u8; 32]).public();
        let info = json!({"adressen": ["1.2.3.4:5", "kaputt"], "relay": ""});
        let a = adresse(k, &info, "https://relay.example.org", false);
        assert_eq!(a.ip_addrs().count(), 1);
        assert_eq!(a.relay_urls().count(), 1);
        assert_eq!(
            adresse(k, &info, "https://relay.example.org", true)
                .ip_addrs()
                .count(),
            0
        );
    }
}
