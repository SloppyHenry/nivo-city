//! Finds missing or unusable credits; `tests/unit/test_licenses.gd` runs it on the project.

use super::quellen::{Block, Zeile, bloecke, passt, tabelle};
use super::sammeln::{KATALOG, PAKETBAU, feld};
use super::{Quellen, lizenz};

/// Folders whose own files must be named without `*`, otherwise a downloaded file could hide
/// behind the pattern.
const EINZELN: [&str; 4] = ["audio/", "icons/", "logo/", "ui/radio/"];

/// Problems in German, empty if all is well. `dateien`: the sounds, fonts, logos, icons and
/// menu pictures as paths below `assets/`.
pub fn pruefen(q: &Quellen, dateien: &[String]) -> Vec<String> {
    let (zeilen, mut out) = tabelle(&q.credits_md);
    let (klaenge, fehler) = bloecke(&q.audio_toml);
    out.extend(fehler);
    fehlende_dateien(&zeilen, &klaenge, dateien, &mut out);
    for b in &klaenge {
        angaben(
            &format!("assets/audio/CREDITS.toml, {}", feld(b, "file")),
            [
                feld(b, "title"),
                feld(b, "author"),
                feld(b, "license"),
                feld(b, "license_url"),
                feld(b, "source_url"),
            ],
            &mut out,
        );
        let muster = format!("audio/{}", feld(b, "file"));
        if !dateien.iter().any(|d| passt(&muster, d)) {
            out.push(format!(
                "assets/audio/CREDITS.toml: zu „{muster}“ gibt es keine Datei"
            ));
        }
    }
    for z in zeilen
        .iter()
        .filter(|z| !z.eigen() && !z.dateien.iter().any(|d| d == KATALOG))
    {
        zeile(z, dateien, &mut out);
    }
    musik(q, &zeilen, &mut out);
    out
}

/// Every file needs an entry, our own ones in the folders of `EINZELN` by name.
fn fehlende_dateien(
    zeilen: &[Zeile],
    klaenge: &[Block],
    dateien: &[String],
    out: &mut Vec<String>,
) {
    for d in dateien.iter().filter(|d| !d.ends_with(".txt")) {
        let in_tabelle = zeilen.iter().any(|z| {
            z.dateien.iter().any(|m| {
                if z.eigen() && EINZELN.iter().any(|o| d.starts_with(o)) {
                    m == d
                } else {
                    passt(m, d)
                }
            })
        });
        let in_klaengen = klaenge
            .iter()
            .any(|b| passt(&format!("audio/{}", feld(b, "file")), d));
        if in_tabelle || in_klaengen {
            continue;
        }
        let wo = if d.starts_with("audio/") {
            "assets/audio/CREDITS.toml (selbst erzeugte Klänge: assets/CREDITS.md)"
        } else {
            "assets/CREDITS.md"
        };
        out.push(format!("assets/{d}: Eintrag fehlt in {wo}"));
    }
}

/// `felder`: title, author, license, link to the license, source.
fn angaben(wo: &str, felder: [&str; 5], out: &mut Vec<String>) {
    let [titel, urheber, name, url, quelle] = felder;
    let Some(bekannt) = lizenz(name) else {
        out.push(format!("{wo}: Lizenz „{name}“ ist nicht erlaubt"));
        return;
    };
    let namensnennung = bekannt.kurz.starts_with("CC-BY");
    let mut fehlt = Vec::new();
    if titel.is_empty() {
        fehlt.push("Titel");
    }
    if urheber.is_empty() {
        fehlt.push("Urheber");
    }
    if !quelle.starts_with("https://") {
        fehlt.push("Quelle (https)");
    }
    if (namensnennung && !url.starts_with(bekannt.url)) || !url.starts_with("https://") {
        fehlt.push("Lizenzlink");
    }
    if !fehlt.is_empty() {
        out.push(format!("{wo}: {} fehlt ({name})", fehlt.join(", ")));
    }
}

fn zeile(z: &Zeile, dateien: &[String], out: &mut Vec<String>) {
    let wo = format!("assets/CREDITS.md, {}", z.werk);
    if z.dateien.iter().any(|d| d.starts_with(PAKETBAU)) {
        // Software, not an asset: other licenses are allowed, but only with their text.
        if z.lizenz_datei.is_empty() || !z.quelle.starts_with("https://") {
            out.push(format!("{wo}: Lizenztext oder Quelle (https) fehlt"));
        }
        return;
    }
    let url = lizenz(&z.lizenz).map_or("", |l| l.url);
    angaben(&wo, [&z.werk, &z.urheber, &z.lizenz, url, &z.quelle], out);
    let schrift = z.dateien.iter().any(|d| d.starts_with("fonts/"));
    if schrift && !dateien.contains(&z.lizenz_datei) {
        out.push(format!("{wo}: Lizenztext der Schrift fehlt"));
    }
}

fn musik(q: &Quellen, zeilen: &[Zeile], out: &mut Vec<String>) {
    for t in &q.katalog.titel {
        let url = lizenz(&t.lizenz).map_or("", |l| l.url);
        angaben(
            &format!("{KATALOG}, {}", t.titel),
            [&t.titel, &t.kuenstler, &t.lizenz, url, &t.quelle],
            out,
        );
    }
    let zeile = zeilen
        .iter()
        .find(|z| z.dateien.iter().any(|d| d == KATALOG));
    if !q.katalog.titel.is_empty() && zeile.is_none_or(|z| z.aenderungen.is_empty()) {
        out.push(format!(
            "assets/CREDITS.md: Änderungen an der Radiomusik ({KATALOG}) fehlen"
        ));
    }
}
