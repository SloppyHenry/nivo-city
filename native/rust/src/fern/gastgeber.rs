//! Accepting side of the listen server (docs/multiplayer/REMOTE_ACCESS.md): iroh endpoint with the
//! world's key, access with a server password, registration with the coordinator while hosted.
//! Every admitted connection with a game stream becomes a [`Leitung`] in [`Gastgeber::neue`].
use super::leitung::Leitung;
use super::melden::{ERNEUERN, adressen, aufruf, id_text};
use super::rahmen::{ALPN, json_lesen, json_schreiben};
use super::zugang::{Ergebnis, Gespeichert, Zugang};
use iroh::endpoint::{Connection, presets};
use iroh::{Endpoint, SecretKey};
use serde_json::{Value, json};
use std::sync::{Arc, Mutex};
use std::time::Duration;

/// Maximum number of simultaneous remote connections of a listen server.
const MAX_VERBINDUNGEN: usize = 64;

pub struct Gastgeber {
    pub endpoint: Endpoint,
    pub schluessel: SecretKey,
    pub id: String,
    pub zugang: Mutex<Zugang>,
    pub neue: Mutex<Vec<Leitung>>,
    pub code: Mutex<String>,
    pub status: Mutex<String>,
    /// Fields of the report (name, max, players, public …), set by Godot.
    pub angaben: Mutex<Value>,
    /// Open lines (phase, direct?) for counting and reporting.
    pub laufend: Mutex<Vec<Arc<Mutex<super::leitung::Zustand>>>>,
    pub koordinator: String,
    pub relay: String,
    /// Phone pairing (`super::handy`); None = phones are refused.
    pub handy: Mutex<Option<super::handy::Kopplung>>,
    /// Admitted phone lines since the last collection.
    pub handys: Mutex<Vec<Leitung>>,
    /// Phone app with the Nivo account (`super::konto`): the coordinator key and the account
    /// that is logged in here; None = only the key pairing works.
    pub konto: Mutex<super::konto::Zugelassen>,
    /// Endpoint for phones only (single player): no game streams, no mDNS, no coordinator.
    pub nur_handy: bool,
}

pub type GastgeberRef = Arc<Gastgeber>;

/// Load or create the world's key (32 raw bytes).
pub fn schluessel(datei: &std::path::Path) -> Result<SecretKey, String> {
    if let Ok(b) = std::fs::read(datei) {
        let roh: [u8; 32] = b
            .try_into()
            .map_err(|_| format!("{}: beschädigt", datei.display()))?;
        return Ok(SecretKey::from_bytes(&roh));
    }
    let k = SecretKey::generate();
    if let Some(o) = datei.parent() {
        std::fs::create_dir_all(o).map_err(|e| e.to_string())?;
    }
    std::fs::write(datei, k.to_bytes()).map_err(|e| e.to_string())?;
    Ok(k)
}

pub(super) fn sperre<T>(m: &Mutex<T>) -> std::sync::MutexGuard<'_, T> {
    m.lock().unwrap_or_else(|e| e.into_inner())
}

impl Gastgeber {
    pub async fn starten(
        schluessel: SecretKey,
        zugang: Gespeichert,
        koordinator: String,
        relay: String,
        angaben: Value,
    ) -> Result<GastgeberRef, String> {
        let endpoint = Endpoint::builder(presets::Minimal)
            .secret_key(schluessel.clone())
            .alpns(vec![ALPN.to_vec()])
            .relay_mode(super::relay_modus(&relay))
            .address_lookup(super::lan::ankuendigen())
            .bind()
            .await
            .map_err(|e| format!("Netz: {e}"))?;
        let g = Self::bauen(
            endpoint,
            schluessel,
            zugang,
            koordinator,
            relay,
            angaben,
            false,
        );
        g.ankuendigen();
        tokio::spawn(annahme(g.clone()));
        tokio::spawn(anmelden(g.clone()));
        Ok(g)
    }

    /// Endpoint for the phone app only (`super::handy`): reachable via relay and direct
    /// addresses, but not announced on the home network and not registered anywhere.
    pub async fn nur_handy(schluessel: SecretKey, relay: String) -> Result<GastgeberRef, String> {
        let endpoint = Endpoint::builder(presets::Minimal)
            .secret_key(schluessel.clone())
            .alpns(vec![ALPN.to_vec()])
            .relay_mode(super::relay_modus(&relay))
            .bind()
            .await
            .map_err(|e| format!("Netz: {e}"))?;
        let g = Self::bauen(
            endpoint,
            schluessel,
            Gespeichert::default(),
            String::new(),
            relay,
            json!({}),
            true,
        );
        *sperre(&g.status) = "nur Handy".into();
        tokio::spawn(annahme(g.clone()));
        Ok(g)
    }

    fn bauen(
        endpoint: Endpoint,
        schluessel: SecretKey,
        zugang: Gespeichert,
        koordinator: String,
        relay: String,
        angaben: Value,
        nur_handy: bool,
    ) -> GastgeberRef {
        Arc::new(Gastgeber {
            id: id_text(&schluessel.public()),
            endpoint,
            schluessel,
            zugang: Mutex::new(Zugang::neu(zugang)),
            neue: Mutex::new(Vec::new()),
            code: Mutex::new(String::new()),
            status: Mutex::new("melde an …".into()),
            angaben: Mutex::new(angaben),
            laufend: Mutex::new(Vec::new()),
            koordinator,
            relay,
            handy: Mutex::new(None),
            handys: Mutex::new(Vec::new()),
            konto: Mutex::new(super::konto::Zugelassen::default()),
            nur_handy,
        })
    }

    /// Re-announce the name and password requirement on the home network (mDNS).
    pub fn ankuendigen(&self) {
        let passwort = sperre(&self.zugang).noetig();
        let text = super::lan::ankuendigung(&sperre(&self.angaben), passwort);
        self.endpoint.set_user_data_for_address_lookup(text);
    }

    /// (direct, via relay) of the open lines.
    pub fn zaehlen(&self) -> (usize, usize) {
        let mut l = sperre(&self.laufend);
        l.retain(|z| sperre(z).phase != super::leitung::Phase::Zu);
        let d = l.iter().filter(|z| sperre(z).direkt).count();
        (d, l.len() - d)
    }

    fn meldung(&self) -> Value {
        let (d, r) = self.zaehlen();
        let mut v = sperre(&self.angaben).clone();
        v["adressen"] = json!(adressen(&self.endpoint.addr()));
        v["relay"] = json!(self.relay);
        v["passwort"] = json!(sperre(&self.zugang).noetig());
        v["direkt"] = json!(d);
        v["ueber_relay"] = json!(r);
        v
    }

    pub async fn code_neu(&self) -> Result<String, String> {
        let c = reqwest::Client::new();
        let v = aufruf(
            &c,
            &self.koordinator,
            &self.schluessel,
            "code_neu",
            json!({}),
        )
        .await?;
        let code = v["code"].as_str().unwrap_or("").to_string();
        *sperre(&self.code) = code.clone();
        Ok(code)
    }

    /// Unregister and close.
    pub async fn beenden(&self) {
        if !self.koordinator.is_empty() {
            let c = reqwest::Client::builder()
                .timeout(Duration::from_secs(3))
                .build();
            if let Ok(c) = c {
                let _ = aufruf(
                    &c,
                    &self.koordinator,
                    &self.schluessel,
                    "abmelden",
                    json!({}),
                )
                .await;
            }
        }
        self.endpoint.close().await;
    }
}

async fn anmelden(g: GastgeberRef) {
    if g.koordinator.is_empty() {
        *sperre(&g.status) = "ohne Koordinator".into();
        return;
    }
    let c = reqwest::Client::builder()
        .timeout(Duration::from_secs(10))
        .build()
        .expect("HTTP-Client");
    let _ = tokio::time::timeout(Duration::from_secs(5), g.endpoint.online()).await;
    while !g.endpoint.is_closed() {
        sperre(&g.zugang).aufraeumen(super::jetzt());
        match aufruf(&c, &g.koordinator, &g.schluessel, "anmelden", g.meldung()).await {
            Ok(v) => {
                *sperre(&g.code) = v["code"].as_str().unwrap_or("").to_string();
                *sperre(&g.status) = "angemeldet".into();
            }
            Err(e) => *sperre(&g.status) = e,
        }
        tokio::time::sleep(Duration::from_secs(ERNEUERN)).await;
    }
}

async fn annahme(g: GastgeberRef) {
    while let Some(ein) = g.endpoint.accept().await {
        if sperre(&g.laufend).len() >= MAX_VERBINDUNGEN {
            ein.refuse();
            continue;
        }
        let g = g.clone();
        tokio::spawn(async move {
            if let Ok(Ok(conn)) =
                tokio::time::timeout(Duration::from_secs(15), async { ein.await }).await
            {
                conn.set_max_concurrent_bi_streams(4u32.into());
                let _ = verbindung(&g, conn).await;
            }
        });
    }
}

async fn verbindung(g: &GastgeberRef, conn: Connection) -> std::io::Result<()> {
    let wer = id_text(&conn.remote_id());
    let (mut s, mut r) = conn.accept_bi().await.map_err(std::io::Error::other)?;
    let anfrage = json_lesen(&mut r, 10).await?;
    if anfrage["typ"] == "handy" {
        return super::handy::annehmen(g, conn, s, r, &anfrage).await;
    }
    let ergebnis = if anfrage["typ"] == "zugang" && !g.nur_handy {
        sperre(&g.zugang).pruefen(&wer, &anfrage, super::jetzt())
    } else {
        Ergebnis::Falsch
    };
    json_schreiben(&mut s, &ergebnis.antwort()).await?;
    let _ = s.finish();
    if !matches!(ergebnis, Ergebnis::Ok(_)) {
        tokio::time::sleep(Duration::from_millis(300)).await;
        conn.close(1u32.into(), b"kein Zugang");
        return Ok(());
    }
    // The first further stream must be the game stream; there are no account streams here.
    let (mut s, mut r) = conn.accept_bi().await.map_err(std::io::Error::other)?;
    let kopf = json_lesen(&mut r, 10).await?;
    if kopf["typ"] != "spiel" {
        json_schreiben(
            &mut s,
            &json!({"status": 404, "body": {"text": "Listen-Server ohne Konto-API"}}),
        )
        .await?;
        conn.close(1u32.into(), b"nur spiel");
        return Ok(());
    }
    let l = Leitung::angenommen(conn, s, r, g.endpoint.clone());
    sperre(&g.laufend).push(l.zustand.clone());
    sperre(&g.neue).push(l);
    Ok(())
}
