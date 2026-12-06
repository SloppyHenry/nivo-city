//! End-to-end in one process: listen server (`Gastgeber`) and guest (`Leitung::waehlen`) via
//! a fake coordinator, without relay (directly over 127.0.0.1).
use super::gastgeber::Gastgeber;
use super::leitung::{Leitung, Phase, Wahl};
use iroh::SecretKey;
use serde_json::{Value, json};
use std::sync::{Arc, Mutex};
use std::time::Duration;
use tokio::io::{AsyncReadExt, AsyncWriteExt};

/// Mini HTTP: answers every request with the JSON from `antwort(pfad)`.
async fn koordinator(info: Arc<Mutex<Value>>) -> String {
    let l = tokio::net::TcpListener::bind("127.0.0.1:0").await.unwrap();
    let a = l.local_addr().unwrap();
    tokio::spawn(async move {
        while let Ok((mut t, _)) = l.accept().await {
            let info = info.clone();
            tokio::spawn(async move {
                let mut b = vec![0u8; 16384];
                let n = t.read(&mut b).await.unwrap_or(0);
                let anfrage = String::from_utf8_lossy(&b[..n]).to_string();
                let pfad = anfrage.split(' ').nth(1).unwrap_or("").to_string();
                let body = match pfad.as_str() {
                    "/v1/server/herausforderung" => json!({"nonce": "n"}),
                    p if p.starts_with("/v1/server/") => {
                        // Registration: remember the addresses so resolving returns them.
                        let j: Value = anfrage
                            .split("\r\n\r\n")
                            .nth(1)
                            .and_then(|s| serde_json::from_str(s).ok())
                            .unwrap_or_default();
                        let mut i = info.lock().unwrap();
                        i["adressen"] = j["adressen"].clone();
                        i["id"] = j["id"].clone();
                        json!({"code": "NIVO-2345-6789"})
                    }
                    _ => info.lock().unwrap().clone(),
                }
                .to_string();
                let r = format!(
                    "HTTP/1.1 200 OK\r\ncontent-type: application/json\r\ncontent-length: {}\r\nconnection: close\r\n\r\n{body}",
                    body.len()
                );
                let _ = t.write_all(r.as_bytes()).await;
            });
        }
    });
    format!("http://{a}")
}

async fn warten(l: &Leitung, phase: Phase) {
    for _ in 0..200 {
        if l.phase() == phase {
            return;
        }
        tokio::time::sleep(Duration::from_millis(50)).await;
    }
    panic!(
        "Phase {phase:?} nicht erreicht: {:?}",
        l.zustand.lock().unwrap()
    );
}

#[test]
fn gast_und_gastgeber() {
    super::laufzeit().block_on(async {
        let info = Arc::new(Mutex::new(json!({"online": true, "relay": ""})));
        let url = koordinator(info.clone()).await;
        let mut z = super::zugang::Zugang::neu(Default::default());
        z.test = true;
        z.setzen("geheim");
        let g = Gastgeber::starten(
            SecretKey::generate(),
            z.daten.clone(),
            url.clone(),
            String::new(),
            json!({"name": "Test"}),
        )
        .await
        .unwrap();
        // Until the registration with addresses is through.
        for _ in 0..100 {
            if info.lock().unwrap()["adressen"]
                .as_array()
                .is_some_and(|a| !a.is_empty())
            {
                break;
            }
            tokio::time::sleep(Duration::from_millis(50)).await;
        }
        assert_eq!(*g.code.lock().unwrap(), "NIVO-2345-6789");
        let wahl = |pw: &str| Wahl {
            eingabe: "NIVO-2345-6789".into(),
            koordinator: url.clone(),
            passwort: pw.into(),
            ..Default::default()
        };
        let falsch = Leitung::waehlen(wahl("x"));
        warten(&falsch, Phase::Zu).await;
        assert_eq!(falsch.zustand.lock().unwrap().zugang["grund"], "falsch");
        let gast = Leitung::waehlen(wahl("geheim"));
        warten(&gast, Phase::Offen).await;
        assert!(
            gast.zustand.lock().unwrap().zugang["token"]
                .as_str()
                .is_some_and(|t| t.len() > 20)
        );
        let mut host = None;
        for _ in 0..100 {
            if let Some(l) = g.neue.lock().unwrap().pop() {
                host = Some(l);
                break;
            }
            tokio::time::sleep(Duration::from_millis(50)).await;
        }
        let host = host.expect("Host sieht den Gast");
        assert!(gast.senden("{\"typ\":\"hallo\"}".into()));
        assert!(host.senden("{\"typ\":\"willkommen\"}".into()));
        let (mut a, mut b) = (Vec::new(), Vec::new());
        for _ in 0..100 {
            a.extend(host.abholen(10));
            b.extend(gast.abholen(10));
            if !a.is_empty() && !b.is_empty() {
                break;
            }
            tokio::time::sleep(Duration::from_millis(50)).await;
        }
        assert_eq!(
            (a[0].as_str(), b[0].as_str()),
            ("{\"typ\":\"hallo\"}", "{\"typ\":\"willkommen\"}")
        );
        tokio::time::sleep(Duration::from_millis(1200)).await;
        assert_eq!(g.zaehlen(), (1, 0), "direkt");
        gast.schliessen("tschüss");
        warten(&host, Phase::Zu).await;
        g.beenden().await;
    });
}

/// End-to-end against a real coordinator and a real relay, only via the relay (no
/// direct path). Only runs with `NIVO_E2E_KOORDINATOR` and `NIVO_E2E_RELAY`, e.g.
/// `iroh-relay --dev` (http://127.0.0.1:3340) and `npv-liste` with `NPL_RELAY_URL`.
#[test]
#[ignore = "braucht laufenden Koordinator und Relay"]
fn echt_ueber_relay() {
    let (Ok(url), Ok(relay)) = (
        std::env::var("NIVO_E2E_KOORDINATOR"),
        std::env::var("NIVO_E2E_RELAY"),
    ) else {
        panic!("NIVO_E2E_KOORDINATOR und NIVO_E2E_RELAY setzen");
    };
    super::laufzeit().block_on(async {
        let mut z = super::zugang::Zugang::neu(Default::default());
        z.test = true;
        z.setzen("geheim");
        let g = Gastgeber::starten(
            SecretKey::generate(),
            z.daten.clone(),
            url.clone(),
            relay.clone(),
            json!({"name": "E2E", "max": 8}),
        )
        .await
        .unwrap();
        let mut code = String::new();
        for _ in 0..200 {
            code = g.code.lock().unwrap().clone();
            if !code.is_empty() {
                break;
            }
            tokio::time::sleep(Duration::from_millis(50)).await;
        }
        assert!(code.starts_with("NIVO-"), "Code vom Koordinator: {code:?}");
        let wahl = |pw: &str| Wahl {
            eingabe: code.clone(),
            koordinator: url.clone(),
            relay: relay.clone(),
            passwort: pw.into(),
            nur_relay: true,
            ..Default::default()
        };
        let falsch = Leitung::waehlen(wahl("x"));
        warten(&falsch, Phase::Zu).await;
        assert_eq!(falsch.zustand.lock().unwrap().zugang["grund"], "falsch");
        let gast = Leitung::waehlen(wahl("geheim"));
        warten(&gast, Phase::Offen).await;
        let mut host = None;
        for _ in 0..200 {
            if let Some(l) = g.neue.lock().unwrap().pop() {
                host = Some(l);
                break;
            }
            tokio::time::sleep(Duration::from_millis(50)).await;
        }
        let host = host.expect("Host sieht den Gast");
        assert!(gast.senden("{\"typ\":\"hallo\"}".into()));
        assert!(host.senden("{\"typ\":\"willkommen\"}".into()));
        let (mut a, mut b) = (Vec::new(), Vec::new());
        for _ in 0..200 {
            a.extend(host.abholen(10));
            b.extend(gast.abholen(10));
            if !a.is_empty() && !b.is_empty() {
                break;
            }
            tokio::time::sleep(Duration::from_millis(50)).await;
        }
        assert_eq!(
            (a[0].as_str(), b[0].as_str()),
            ("{\"typ\":\"hallo\"}", "{\"typ\":\"willkommen\"}")
        );
        tokio::time::sleep(Duration::from_millis(1500)).await;
        assert_eq!(g.zaehlen(), (0, 1), "über das Relay");
        gast.schliessen("tschüss");
        warten(&host, Phase::Zu).await;
        g.beenden().await;
    });
}

/// Home network without internet: a server without coordinator and relay announces itself via mDNS,
/// the search finds it, the guest dials the full ID and only gets in with the password.
#[test]
fn heimnetz_ueber_mdns() {
    super::laufzeit().block_on(async {
        let mut z = super::zugang::Zugang::neu(Default::default());
        z.test = true;
        z.setzen("geheim");
        let g = Gastgeber::starten(
            SecretKey::generate(),
            z.daten.clone(),
            String::new(),
            "aus".into(),
            json!({"name": "Wohnzimmer"}),
        )
        .await
        .unwrap();
        let suche = super::lan::Suche::starten().await.unwrap();
        let mut eintrag = None;
        for _ in 0..200 {
            eintrag = suche.liste().into_iter().find(|s| s["id"] == g.id.as_str());
            if eintrag.is_some() {
                break;
            }
            tokio::time::sleep(Duration::from_millis(50)).await;
        }
        let e = eintrag.expect("mDNS findet den Server");
        assert_eq!(
            (e["name"].as_str(), e["passwort"].as_bool()),
            (Some("Wohnzimmer"), Some(true))
        );
        let wahl = |pw: &str| Wahl {
            eingabe: g.id.clone(),
            koordinator: "aus".into(),
            relay: "aus".into(),
            passwort: pw.into(),
            ..Default::default()
        };
        let falsch = Leitung::waehlen(wahl("x"));
        warten(&falsch, Phase::Zu).await;
        assert_eq!(falsch.zustand.lock().unwrap().zugang["grund"], "falsch");
        let gast = Leitung::waehlen(wahl("geheim"));
        warten(&gast, Phase::Offen).await;
        assert!(
            gast.zustand.lock().unwrap().info.is_null(),
            "kein Koordinator gefragt"
        );
        gast.schliessen("tschüss");
        g.beenden().await;
    });
}

/// Two-machine probe, host side: announces "LanProbe" with password "geheim" on the home network
/// (without coordinator and relay) and answers every guest. `NIVO_PROBE_SEKUNDEN`.
#[test]
#[ignore = "Handprobe zwischen zwei Rechnern"]
fn lan_probe_host() {
    let sek: u64 = std::env::var("NIVO_PROBE_SEKUNDEN")
        .ok()
        .and_then(|s| s.parse().ok())
        .unwrap_or(60);
    super::laufzeit().block_on(async {
        let mut z = super::zugang::Zugang::neu(Default::default());
        z.setzen("geheim");
        let g = Gastgeber::starten(
            SecretKey::generate(),
            z.daten.clone(),
            String::new(),
            "aus".into(),
            json!({"name": "LanProbe"}),
        )
        .await
        .unwrap();
        println!("HOST id={}", g.id);
        let mut gaeste = Vec::new();
        for _ in 0..sek * 10 {
            for l in g.neue.lock().unwrap().drain(..) {
                println!("HOST gast verbunden");
                l.senden("{\"typ\":\"willkommen\"}".into());
                gaeste.push(l);
            }
            for l in &gaeste {
                for m in l.abholen(10) {
                    println!("HOST empfangen {m}");
                }
            }
            tokio::time::sleep(Duration::from_millis(100)).await;
        }
        g.beenden().await;
    });
}

/// Two-machine probe, guest side: looks for "LanProbe" via mDNS, tries a wrong and the
/// right password and exchanges a message.
#[test]
#[ignore = "Handprobe zwischen zwei Rechnern"]
fn lan_probe_gast() {
    super::laufzeit().block_on(async {
        let t0 = std::time::Instant::now();
        let suche = super::lan::Suche::starten().await.unwrap();
        let mut e = None;
        for _ in 0..600 {
            e = suche.liste().into_iter().find(|s| s["name"] == "LanProbe");
            if e.is_some() {
                break;
            }
            tokio::time::sleep(Duration::from_millis(100)).await;
        }
        let e = e.expect("LanProbe im Heimnetz gefunden");
        println!("GAST gefunden nach {:?}: {e}", t0.elapsed());
        let wahl = |pw: &str| Wahl {
            eingabe: e["id"].as_str().unwrap().into(),
            koordinator: "aus".into(),
            relay: "aus".into(),
            passwort: pw.into(),
            ..Default::default()
        };
        let falsch = Leitung::waehlen(wahl("falsch"));
        warten(&falsch, Phase::Zu).await;
        println!("GAST falsch: {}", falsch.zustand.lock().unwrap().zugang);
        assert_eq!(falsch.zustand.lock().unwrap().zugang["grund"], "falsch");
        let gast = Leitung::waehlen(wahl("geheim"));
        warten(&gast, Phase::Offen).await;
        println!("GAST offen nach {:?}", t0.elapsed());
        gast.senden("{\"typ\":\"hallo\"}".into());
        let mut b = Vec::new();
        for _ in 0..100 {
            b.extend(gast.abholen(10));
            if !b.is_empty() {
                break;
            }
            tokio::time::sleep(Duration::from_millis(100)).await;
        }
        tokio::time::sleep(Duration::from_millis(1500)).await;
        let (direkt, rtt, gegen) = {
            let z = gast.zustand.lock().unwrap();
            (z.direkt, z.rtt_ms, z.gegenstelle.clone())
        };
        println!("GAST empfangen {b:?} direkt={direkt} rtt={rtt}ms gegenstelle={gegen}");
        assert_eq!(
            b.first().map(String::as_str),
            Some("{\"typ\":\"willkommen\"}")
        );
        gast.schliessen("fertig");
    });
}
