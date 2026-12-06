//! A connection as a mailbox: Godot only sends and collects ([`Leitung::senden`],
//! [`Leitung::abholen`]); the work runs on the Tokio runtime. Guest side:
//! [`Leitung::waehlen`] resolves, connects, sends the access request and opens the game stream.
//! Accepting side: [`Leitung::angenommen`] (from `gastgeber`).
use super::aufloesen::{adresse, fragen, lesen as ziel_lesen};
use super::rahmen::{ALPN, json_lesen, json_schreiben, lesen, schreiben};
use iroh::Endpoint;
use iroh::endpoint::{Connection, RecvStream, SendStream, presets};
use serde_json::{Value, json};
use std::collections::VecDeque;
use std::sync::{Arc, Mutex};
use std::time::Duration;
use tokio::sync::mpsc;

/// Maximum number of waiting incoming messages (then the connection is closed).
const MAX_EIN: usize = 4096;

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Phase {
    Aufloesen = 0,
    Verbinden = 1,
    Zugang = 2,
    Offen = 3,
    Zu = 4,
}

#[derive(Debug)]
pub struct Zustand {
    pub phase: Phase,
    pub ein: VecDeque<String>,
    pub grund: String,
    /// Answer of the access stream (`ok`, `grund`, `token`, `text`).
    pub zugang: Value,
    /// Answer of the coordinator (name, version, password required …).
    pub info: Value,
    pub server_id: String,
    pub direkt: bool,
    pub rtt_ms: u64,
    /// Node ID of the peer (short form, accepting side).
    pub gegenstelle: String,
}

/// Settings for a guest's connection setup.
#[derive(Debug, Clone, Default)]
pub struct Wahl {
    pub eingabe: String,
    pub koordinator: String,
    pub relay: String,
    pub passwort: String,
    pub token: String,
    pub nur_relay: bool,
}

pub struct Leitung {
    pub zustand: Arc<Mutex<Zustand>>,
    aus: mpsc::UnboundedSender<Option<String>>,
}

type Geteilt = Arc<Mutex<Zustand>>;

fn neu_zustand(phase: Phase) -> Geteilt {
    Arc::new(Mutex::new(Zustand {
        phase,
        ein: VecDeque::new(),
        grund: String::new(),
        zugang: Value::Null,
        info: Value::Null,
        server_id: String::new(),
        direkt: false,
        rtt_ms: 0,
        gegenstelle: String::new(),
    }))
}

fn setzen(z: &Geteilt, f: impl FnOnce(&mut Zustand)) {
    f(&mut z.lock().unwrap_or_else(|e| e.into_inner()));
}

fn schluss(z: &Geteilt, grund: &str) {
    setzen(z, |z| {
        if z.phase != Phase::Zu {
            z.phase = Phase::Zu;
            if z.grund.is_empty() {
                z.grund = grund.to_string();
            }
        }
    });
}

impl Leitung {
    /// Guest: connects in the background; the state shows the progress.
    pub fn waehlen(w: Wahl) -> Leitung {
        let zustand = neu_zustand(Phase::Aufloesen);
        let (aus, rx) = mpsc::unbounded_channel();
        let z = zustand.clone();
        super::laufzeit().spawn(async move {
            if let Err(e) = gast(&z, w, rx).await {
                schluss(&z, &e);
            }
        });
        Leitung { zustand, aus }
    }

    /// Accepting side: game stream of an already admitted connection.
    pub fn angenommen(
        conn: Connection,
        s: SendStream,
        r: RecvStream,
        endpoint: Endpoint,
    ) -> Leitung {
        let zustand = neu_zustand(Phase::Offen);
        setzen(&zustand, |z| {
            z.gegenstelle = super::melden::id_text(&conn.remote_id())[..8].to_string()
        });
        let (aus, rx) = mpsc::unbounded_channel();
        let z = zustand.clone();
        super::laufzeit().spawn(async move {
            let e = pumpe(&z, &conn, s, r, rx).await.err().unwrap_or_default();
            conn.close(0u32.into(), b"ende");
            schluss(
                &z,
                if e.is_empty() {
                    "Verbindung verloren"
                } else {
                    &e
                },
            );
            drop(endpoint);
        });
        Leitung { zustand, aus }
    }

    /// Send a message; false if the connection is closed.
    pub fn senden(&self, text: String) -> bool {
        self.phase() != Phase::Zu && self.aus.send(Some(text)).is_ok()
    }

    pub fn abholen(&self, max: usize) -> Vec<String> {
        let mut z = self.zustand.lock().unwrap_or_else(|e| e.into_inner());
        let n = z.ein.len().min(max);
        z.ein.drain(..n).collect()
    }

    pub fn phase(&self) -> Phase {
        self.zustand.lock().unwrap_or_else(|e| e.into_inner()).phase
    }

    /// Close; `grund` stays available locally.
    pub fn schliessen(&self, grund: &str) {
        let _ = self.aus.send(None);
        schluss(&self.zustand, grund);
    }
}

impl Drop for Leitung {
    fn drop(&mut self) {
        let _ = self.aus.send(None);
    }
}

async fn gast(
    z: &Geteilt,
    w: Wahl,
    rx: mpsc::UnboundedReceiver<Option<String>>,
) -> Result<(), String> {
    let ziel = ziel_lesen(&w.eingabe).ok_or("Weder Code noch Server-ID")?;
    let (id, info) = fragen(&w.koordinator, &ziel).await?;
    setzen(z, |z| {
        z.phase = Phase::Verbinden;
        z.info = info.clone();
        z.server_id = super::melden::id_text(&id);
    });
    let relay = info["relay"]
        .as_str()
        .filter(|r| !r.is_empty())
        .unwrap_or(&w.relay)
        .to_string();
    let mut b = Endpoint::builder(presets::Minimal)
        .relay_mode(super::relay_modus(&relay))
        .address_lookup(super::lan::lauschen());
    if w.nur_relay {
        b = b.clear_ip_transports();
    }
    let ep = b.bind().await.map_err(|e| format!("Netz: {e}"))?;
    let ziel = adresse(id, &info, &w.relay, w.nur_relay);
    let conn = tokio::time::timeout(Duration::from_secs(20), ep.connect(ziel, ALPN))
        .await
        .map_err(|_| "Server antwortet nicht (offline?)".to_string())?
        .map_err(|e| format!("Server nicht erreicht: {e}"))?;
    setzen(z, |z| z.phase = Phase::Zugang);
    let (mut s, mut r) = conn.open_bi().await.map_err(|e| e.to_string())?;
    let anfrage = json!({"typ": "zugang", "passwort": w.passwort, "token": w.token});
    json_schreiben(&mut s, &anfrage)
        .await
        .map_err(|e| e.to_string())?;
    let antwort = json_lesen(&mut r, 15)
        .await
        .map_err(|e| format!("Zugang: {e}"))?;
    setzen(z, |z| z.zugang = antwort.clone());
    if antwort["ok"] != true {
        return Err(antwort["text"]
            .as_str()
            .unwrap_or("Kein Zugang")
            .to_string());
    }
    let (mut s, r) = conn.open_bi().await.map_err(|e| e.to_string())?;
    json_schreiben(&mut s, &json!({"typ": "spiel"}))
        .await
        .map_err(|e| e.to_string())?;
    setzen(z, |z| z.phase = Phase::Offen);
    let e = pumpe(z, &conn, s, r, rx).await;
    conn.close(0u32.into(), b"ende");
    ep.close().await;
    e.map(|_| schluss(z, "Verbindung verloren"))
}

/// Sends and receives until one side closes; measures the path along the way.
async fn pumpe(
    z: &Geteilt,
    conn: &Connection,
    mut s: SendStream,
    mut r: RecvStream,
    mut rx: mpsc::UnboundedReceiver<Option<String>>,
) -> Result<(), String> {
    let mut takt = tokio::time::interval(Duration::from_secs(1));
    loop {
        tokio::select! {
            m = rx.recv() => match m {
                Some(Some(t)) => schreiben(&mut s, t.as_bytes()).await.map_err(|e| e.to_string())?,
                _ => { let _ = s.finish(); return Ok(()); }
            },
            m = lesen(&mut r) => match m.map_err(|e| e.to_string())? {
                Some(b) => {
                    let t = String::from_utf8(b).map_err(|_| "kein UTF-8".to_string())?;
                    let mut g = z.lock().unwrap_or_else(|e| e.into_inner());
                    if g.ein.len() >= MAX_EIN { return Err("zu viele Nachrichten".into()); }
                    g.ein.push_back(t);
                }
                None => return Err("Gegenseite hat geschlossen".into()),
            },
            _ = takt.tick() => weg_messen(z, conn),
        }
    }
}

fn weg_messen(z: &Geteilt, conn: &Connection) {
    if let Some(p) = conn.paths().iter().find(|p| p.is_selected()) {
        let (direkt, rtt) = (p.is_ip(), p.rtt().as_millis() as u64);
        setzen(z, |z| (z.direkt, z.rtt_ms) = (direkt, rtt));
    }
}
