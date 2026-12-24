//! One run of the window check over many model files, on all cores.

use std::collections::BTreeMap;
use std::path::Path;
use std::sync::Mutex;
use std::sync::atomic::{AtomicUsize, Ordering};
use std::time::Instant;

use serde_json::{Map, Value};
use sha2::{Digest, Sha256};

use super::einheiten::Art;
use super::haus::Haus;
use super::liste::{self, Zahlen};
use super::tabelle;

/// Goes into the checksums. Raise it when the measuring changes, then all houses are measured
/// again.
const MESSUNG: u8 = 1;
/// The same for the table and the houses in it.
const TABELLE: u8 = 3;
/// Field with the checksum in the list.
const STAND: &str = "stand";
/// Most threads; every one holds a whole model.
const FAEDEN: usize = 8;

/// What is on file: known defects and the table of facade windows.
pub struct Stand<'a> {
    pub bekannt: &'a str,
    pub tabelle: &'a str,
}

#[derive(Default)]
pub struct Ergebnis {
    pub fehler: Vec<String>,
    pub hinweise: Vec<String>,
    /// How many models were new or changed and therefore measured.
    pub gemessen: usize,
    /// The houses that took longest, with seconds.
    pub langsam: Vec<(String, f64)>,
    /// New text of both files.
    pub bekannt: String,
    pub tabelle: String,
}

/// State of one model.
struct Modell {
    stand: String,
    zahlen: Zahlen,
    zeile: Option<Value>,
    /// Seconds the measuring took; none = unchanged, taken from the files.
    dauer: Option<f64>,
}

/// Checks the houses `modelle` (`group/model`) in `ordner`; those in `wohnhaeuser` (with
/// their entry in `gebaeude.json`) also get a line in the table. Models whose file is the one in the list are not measured again.
pub fn pruefen(
    ordner: &Path,
    modelle: &[String],
    wohnhaeuser: &Map<String, Value>,
    stand: &Stand,
) -> Ergebnis {
    let alt = |text: &str| serde_json::from_str::<Value>(text).unwrap_or(Value::Null);
    let (liste_alt, tabelle_alt) = (alt(stand.bekannt), alt(stand.tabelle));
    let fertig = verteilen(modelle, |m| {
        let pfad = ordner.join(format!("{m}.glb"));
        modell(&pfad, &liste_alt[m], wohnhaeuser.get(m), tabelle_alt.get(m))
    });
    let mut fehler = Vec::new();
    let mut neu = BTreeMap::new();
    for (m, eins) in fertig {
        match eins {
            Ok(eins) => drop(neu.insert(m, eins)),
            Err(e) => fehler.push(format!("{m}: not readable ({e})")),
        }
    }
    let zahlen = neu.iter().map(|(m, e)| (m.clone(), e.zahlen.clone()));
    let (mehr, hinweise) = liste::vergleichen(&zahlen.collect(), &liste::lesen(&liste_alt));
    fehler.extend(mehr);
    let zeilen = neu.iter().filter_map(|(m, e)| Some((m, e.zeile.as_ref()?)));
    let tabelle = text(&zeilen.collect());
    if tabelle_alt != alt(&tabelle) {
        fehler.push("the table of facade windows is out of date".into());
    }
    let mut langsam: Vec<(String, f64)> = neu
        .iter()
        .filter_map(|(m, e)| Some((m.clone(), e.dauer?)))
        .collect();
    langsam.sort_by(|a, b| b.1.total_cmp(&a.1));
    let eintraege = neu.iter().map(|(m, e)| (m, eintrag(e))).collect();
    Ergebnis {
        fehler,
        hinweise,
        gemessen: langsam.len(),
        langsam: langsam.into_iter().take(5).collect(),
        bekannt: text(&eintraege),
        tabelle,
    }
}

/// Runs `arbeit` for every model on a few threads.
fn verteilen<T: Send>(
    modelle: &[String],
    arbeit: impl Fn(&String) -> T + Sync,
) -> BTreeMap<String, T> {
    let naechstes = AtomicUsize::new(0);
    let fertig = Mutex::new(BTreeMap::new());
    let faeden = std::thread::available_parallelism().map_or(1, |n| n.get().min(FAEDEN));
    std::thread::scope(|s| {
        for _ in 0..faeden {
            s.spawn(|| {
                while let Some(m) = modelle.get(naechstes.fetch_add(1, Ordering::Relaxed)) {
                    let eins = arbeit(m);
                    let mut f = fertig.lock().expect("no panic while measuring");
                    f.insert(m.clone(), eins);
                }
            });
        }
    });
    fertig.into_inner().expect("no panic while measuring")
}

/// `alt`: the model in the list; `haus`: its entry in `gebaeude.json` if it needs a line in
/// the table; `zeile`: the line that is there.
fn modell(
    pfad: &Path,
    alt: &Value,
    haus: Option<&Value>,
    zeile: Option<&Value>,
) -> Result<Modell, String> {
    let bytes = std::fs::read(pfad).map_err(|e| e.to_string())?;
    let stand = pruefsumme(&bytes, haus);
    if haus.is_some() == zeile.is_some() && alt[STAND].as_str() == Some(&stand) {
        return Ok(Modell {
            stand,
            zahlen: liste::zahlen(alt),
            zeile: zeile.cloned(),
            dauer: None,
        });
    }
    let start = Instant::now();
    let art = haus.map(Art::lesen);
    let haus = Haus::aus_datei(&bytes)?;
    let (fenster, zahlen) = liste::messen(&haus);
    Ok(Modell {
        stand,
        zahlen,
        zeile: art.map(|a| tabelle::zeile(&haus, &a, &fenster)),
        dauer: Some(start.elapsed().as_secs_f64()),
    })
}

/// Checksum of a model file and its entry together with [`MESSUNG`] and [`TABELLE`].
fn pruefsumme(bytes: &[u8], haus: Option<&Value>) -> String {
    let mut summe = Sha256::new().chain_update([MESSUNG]).chain_update(bytes);
    if let Some(h) = haus {
        summe = summe.chain_update([TABELLE]).chain_update(h.to_string());
    }
    let summe = summe.finalize();
    summe.iter().take(8).map(|b| format!("{b:02x}")).collect()
}

/// Line of a model in the list: checksum and defects.
fn eintrag(e: &Modell) -> Value {
    let mut out: Map<String, Value> = e
        .zahlen
        .iter()
        .map(|(k, n)| (k.clone(), Value::from(*n)))
        .collect();
    out.insert(STAND.into(), Value::from(e.stand.as_str()));
    Value::Object(out)
}

/// JSON object with one line per model, so changes stay readable.
fn text<K: serde::Serialize, V: serde::Serialize>(zeilen: &BTreeMap<K, V>) -> String {
    let json = |v: &dyn Fn() -> serde_json::Result<String>| v().unwrap_or_default();
    let zeilen: Vec<String> = zeilen
        .iter()
        .map(|(k, v)| {
            let k = json(&|| serde_json::to_string(k));
            format!("\t{k}: {}", json(&|| serde_json::to_string(v)))
        })
        .collect();
    format!("{{\n{}\n}}\n", zeilen.join(",\n"))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn an_unchanged_model_is_not_measured_again() {
        let ordner = std::env::temp_dir().join(format!("fassade_{}", std::process::id()));
        std::fs::create_dir_all(ordner.join("a")).unwrap();
        // No readable model: measuring it would be an error.
        std::fs::write(ordner.join("a/b.glb"), b"kein Modell").unwrap();
        let modelle = ["a/b".to_string()];
        let bekannt = format!(
            r#"{{"a/b": {{"stand": "{}", "zu": 2}}}}"#,
            pruefsumme(b"kein Modell", None)
        );
        let lauf = |bekannt: &str| {
            let stand = Stand {
                bekannt,
                tabelle: "{}",
            };
            pruefen(&ordner, &modelle, &Map::new(), &stand)
        };
        let gleich = lauf(&bekannt);
        assert_eq!((gleich.fehler.len(), gleich.gemessen), (0, 0));
        assert_eq!(lauf(&gleich.bekannt).bekannt, gleich.bekannt);
        assert_eq!(lauf("{}").fehler.len(), 1, "a changed file is read");
        std::fs::remove_dir_all(&ordner).unwrap();
    }
}
