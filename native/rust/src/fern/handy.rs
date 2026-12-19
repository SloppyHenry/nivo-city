//! Phone pairing with a game on this computer (docs/companion/PROTOCOL.md, "Local game"):
//! the game shows a QR code with its ID, direct addresses, relay and a secret pairing key.
//! The app opens one stream `{"typ": "handy", "schluessel"}`; with the right key it gets
//! `{"ok": true, "konto", "nick", "name"}` and the stream carries the companion messages
//! like the dedicated server's companion stream. No coordinator and no account are involved:
//! whoever holds the key acts as the local player.
use super::gastgeber::{GastgeberRef, sperre};
use super::leitung::Leitung;
use super::melden::adressen;
use super::rahmen::json_schreiben;
use iroh::endpoint::{Connection, RecvStream, SendStream};
use serde_json::{Value, json};
use std::time::Duration;

/// Link prefix of the pairing QR code.
pub const PRAEFIX: &str = "nivo://handy/";
/// At most this many direct addresses go into the QR code (it must stay scannable).
const MAX_ADRESSEN: usize = 3;
pub const FALSCH_TEXT: &str = "Kopplung ungültig: Code im Spiel neu scannen";

/// The pairing in force: key and the account the phone acts as.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Kopplung {
    pub schluessel: String,
    pub konto: String,
    pub nick: String,
    /// Shown in the app as the server name.
    pub name: String,
}

/// A new random pairing key (16 bytes, Base32 lowercase: 26 characters).
pub fn neuer_schluessel() -> String {
    let roh: [u8; 16] = rand::random();
    data_encoding::BASE32_NOPAD
        .encode(&roh)
        .to_ascii_lowercase()
}

/// Same length and same bytes, in constant time.
pub fn gleich(a: &str, b: &str) -> bool {
    a.len() == b.len()
        && !a.is_empty()
        && a.bytes().zip(b.bytes()).fold(0u8, |d, (x, y)| d | (x ^ y)) == 0
}

/// The text of the QR code.
pub fn link(id: &str, schluessel: &str, relay: &str, adressen: &[String]) -> String {
    // IPv4 only if there is any: shorter (a less dense code), and the usual way within a
    // home network; the relay covers everything else.
    let v4: Vec<&String> = adressen.iter().filter(|s| !s.starts_with('[')).collect();
    let mut a = if v4.is_empty() {
        adressen.iter().collect()
    } else {
        v4
    };
    a.truncate(MAX_ADRESSEN);
    let a: Vec<&str> = a.iter().map(|s| s.as_str()).collect();
    let mut t = format!("{PRAEFIX}{id}?k={schluessel}");
    if !relay.is_empty() && relay != "aus" {
        t.push_str(&format!("&r={relay}"));
    }
    if !a.is_empty() {
        t.push_str(&format!("&a={}", a.join(",")));
    }
    t
}

/// Link of the running endpoint; "" without a pairing.
pub fn link_von(g: &GastgeberRef) -> String {
    let Some(k) = sperre(&g.handy).clone() else {
        return String::new();
    };
    link(
        &g.id,
        &k.schluessel,
        &g.relay,
        &adressen(&g.endpoint.addr()),
    )
}

/// Answers the phone's first stream; with a valid account token or the right key the stream
/// becomes a [`Leitung`].
pub(super) async fn annehmen(
    g: &GastgeberRef,
    conn: Connection,
    s: SendStream,
    r: RecvStream,
    anfrage: &Value,
) -> std::io::Result<()> {
    // First choice: the Nivo account (token); the key pairing remains for offline use.
    if let Some(token) = anfrage["token"].as_str() {
        let z = sperre(&g.konto).clone();
        let hallo = match super::konto::pruefen(&z, token, &g.id, super::jetzt()) {
            Ok((konto, nick)) => json!({"ok": true, "konto": konto, "nick": nick, "name": z.name}),
            Err(text) => json!({"ok": false, "text": text}),
        };
        return zulassen(g, conn, s, r, hallo).await;
    }
    let gegeben = anfrage["schluessel"].as_str().unwrap_or("");
    let kopplung = sperre(&g.handy).clone();
    let hallo = match kopplung.filter(|k| gleich(gegeben, &k.schluessel)) {
        Some(k) => json!({"ok": true, "konto": k.konto, "nick": k.nick, "name": k.name}),
        None => json!({"ok": false, "text": FALSCH_TEXT}),
    };
    zulassen(g, conn, s, r, hallo).await
}

/// Sends [param hallo]; on `ok` the stream becomes a [`Leitung`], otherwise the connection ends.
async fn zulassen(
    g: &GastgeberRef,
    conn: Connection,
    mut s: SendStream,
    r: RecvStream,
    hallo: Value,
) -> std::io::Result<()> {
    if hallo["ok"] != json!(true) {
        json_schreiben(&mut s, &hallo).await?;
        let _ = s.finish();
        tokio::time::sleep(Duration::from_millis(300)).await;
        conn.close(1u32.into(), b"kein Zugang");
        return Ok(());
    }
    json_schreiben(&mut s, &hallo).await?;
    let l = Leitung::angenommen(conn, s, r, g.endpoint.clone());
    sperre(&g.handys).push(l);
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn schluessel_und_vergleich() {
        let a = neuer_schluessel();
        assert_eq!(a.len(), 26);
        assert_ne!(a, neuer_schluessel());
        assert!(gleich(&a, &a.clone()));
        assert!(!gleich(&a, &neuer_schluessel()));
        assert!(!gleich("", ""));
    }

    #[test]
    fn link_nur_ipv4_wenn_vorhanden() {
        let adr: Vec<String> = ["[fe80::1]:5", "192.168.1.2:7", "10.0.0.1:7"]
            .iter()
            .map(|s| s.to_string())
            .collect();
        assert_eq!(
            link("abc", "kk", "https://relay.example", &adr),
            "nivo://handy/abc?k=kk&r=https://relay.example&a=192.168.1.2:7,10.0.0.1:7"
        );
        assert_eq!(link("abc", "kk", "aus", &[]), "nivo://handy/abc?k=kk");
        let nur6 = vec!["[fe80::1]:5".to_string()];
        assert_eq!(
            link("abc", "kk", "aus", &nur6),
            "nivo://handy/abc?k=kk&a=[fe80::1]:5"
        );
    }
}
