//! Phone pairing end to end in one process: phone-only endpoint and a phone by hand.
use super::gastgeber::Gastgeber;
use iroh::SecretKey;
use serde_json::{Value, json};
use std::time::Duration;

/// Phone side by hand: one stream `{"typ": "handy"}` straight to the address of the QR code.
async fn handy_oeffnen(
    id: iroh::PublicKey,
    adressen: &[String],
    schluessel: &str,
) -> (
    iroh::Endpoint,
    Value,
    Option<(iroh::endpoint::SendStream, iroh::endpoint::RecvStream)>,
) {
    use super::rahmen::{ALPN, json_lesen, json_schreiben};
    let ep = iroh::Endpoint::builder(iroh::endpoint::presets::Minimal)
        .relay_mode(iroh::RelayMode::Disabled)
        .bind()
        .await
        .unwrap();
    let ips = adressen
        .iter()
        .filter_map(|a| a.parse().ok())
        .map(iroh::TransportAddr::Ip);
    let conn = ep
        .connect(iroh::EndpointAddr::from_parts(id, ips), ALPN)
        .await
        .unwrap();
    let (mut s, mut r) = conn.open_bi().await.unwrap();
    json_schreiben(&mut s, &json!({"typ": "handy", "schluessel": schluessel}))
        .await
        .unwrap();
    let antwort = json_lesen(&mut r, 5).await.unwrap();
    let offen = (antwort["ok"] == true).then_some((s, r));
    (ep, antwort, offen)
}

#[test]
fn handy_kopplung() {
    use super::handy::{Kopplung, neuer_schluessel};
    use super::rahmen::{json_lesen, json_schreiben};
    super::laufzeit().block_on(async {
        let k = SecretKey::generate();
        let id = k.public();
        let g = Gastgeber::nur_handy(k, String::new()).await.unwrap();
        let adr = super::melden::adressen(&g.endpoint.addr());
        let adr: Vec<String> = adr
            .into_iter()
            .filter(|a| a.starts_with("127.") || a.starts_with("192.") || a.starts_with("10."))
            .collect();
        // Without a pairing nobody gets in.
        let (_e, a, _) = handy_oeffnen(id, &adr, "egal").await;
        assert_eq!(a["ok"], false);
        let schluessel = neuer_schluessel();
        *g.handy.lock().unwrap() = Some(Kopplung {
            schluessel: schluessel.clone(),
            konto: "lokal".into(),
            nick: "Henri".into(),
            name: "Neontal".into(),
        });
        assert!(super::handy::link_von(&g).starts_with("nivo://handy/"));
        let (_e, a, _) = handy_oeffnen(id, &adr, "falsch").await;
        assert_eq!(a["ok"], false);
        let (_e, a, offen) = handy_oeffnen(id, &adr, &schluessel).await;
        assert_eq!(
            (a["konto"].as_str(), a["name"].as_str()),
            (Some("lokal"), Some("Neontal"))
        );
        let (mut s, mut r) = offen.unwrap();
        json_schreiben(&mut s, &json!({"typ": "ping", "anfrage_id": 1}))
            .await
            .unwrap();
        let mut spiel = None;
        for _ in 0..100 {
            if let Some(l) = g.handys.lock().unwrap().pop() {
                spiel = Some(l);
                break;
            }
            tokio::time::sleep(Duration::from_millis(50)).await;
        }
        let spiel = spiel.expect("Spiel sieht das Handy");
        let mut ein = Vec::new();
        for _ in 0..100 {
            ein.extend(spiel.abholen(10));
            if !ein.is_empty() {
                break;
            }
            tokio::time::sleep(Duration::from_millis(50)).await;
        }
        assert!(ein[0].contains("ping"));
        assert!(spiel.senden("{\"typ\":\"pong\"}".into()));
        assert_eq!(json_lesen(&mut r, 5).await.unwrap()["typ"], "pong");
        // A game stream is refused on a phone-only endpoint.
        assert!(g.neue.lock().unwrap().is_empty());
    });
}
