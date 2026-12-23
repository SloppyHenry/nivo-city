//! Builds the sections of the page from the sources.

use super::quellen::{Block, Zeile, bloecke, tabelle};
use super::{
    Abschnitt, Eintrag, Engine, EngineTeil, Gruppe, Katalog, Quellen, RustPakete, gruppieren,
    lizenz,
};

/// Row of `assets/CREDITS.md` that describes the radio music as a whole.
pub const KATALOG: &str = "resources/musik/katalog.json";
/// Rows for software that only a package contains name the script that builds it.
pub const PAKETBAU: &str = "tools/release/";

/// All sections in the order of the tabs.
pub fn register(q: &Quellen) -> Vec<Abschnitt> {
    let (zeilen, _) = tabelle(&q.credits_md);
    let (klaenge, _) = bloecke(&q.audio_toml);
    let (menue, klaenge): (Vec<Block>, Vec<Block>) = klaenge
        .into_iter()
        .partition(|b| feld(b, "file").starts_with("music/"));
    let mut musik = musik(&q.katalog, &zeilen);
    musik.extend(gruppieren(
        menue.iter().map(|b| ("Menümusik".to_string(), klang(b))),
    ));
    let fremd = |ordner: &str| -> Vec<Gruppe> {
        let rows = zeilen.iter().filter(|z| !z.eigen() && liegt_in(z, ordner));
        gruppieren(rows.map(|z| (z.urheber.clone(), aus_zeile(z))))
    };
    vec![
        abschnitt("projekt", "Projekt", projekt(&q.projekt, &zeilen)),
        abschnitt("musik", "Musik", musik),
        abschnitt(
            "klaenge",
            "Klänge",
            gruppieren(
                klaenge
                    .iter()
                    .map(|b| (seite(feld(b, "source_url")), klang(b))),
            ),
        ),
        abschnitt("modelle", "Figuren & Modelle", fremd("models/")),
        abschnitt("schriften", "Schriften", fremd("fonts/")),
        abschnitt(
            "software",
            "Software",
            software(&q.engine, &q.rust, &zeilen),
        ),
    ]
}

fn abschnitt(id: &'static str, titel: &'static str, gruppen: Vec<Gruppe>) -> Abschnitt {
    Abschnitt { id, titel, gruppen }
}

pub fn feld<'a>(b: &'a Block, name: &str) -> &'a str {
    b.get(name).map_or("", String::as_str)
}

fn liegt_in(z: &Zeile, ordner: &str) -> bool {
    z.dateien.iter().any(|d| d.starts_with(ordner))
}

/// Website of a source without "www.", as the heading of its entries.
fn seite(url: &str) -> String {
    let host = url.split("//").nth(1).unwrap_or(url);
    let host = host.split('/').next().unwrap_or(host);
    host.trim_start_matches("www.").to_string()
}

fn aus_zeile(z: &Zeile) -> Eintrag {
    let texte = match z.lizenz_datei.as_str() {
        "" => Vec::new(),
        "LICENSE" => vec!["datei:LICENSE".to_string()],
        d => vec![format!("datei:assets/{d}")],
    };
    Eintrag {
        werk: z.werk.clone(),
        urheber: z.urheber.clone(),
        lizenz: anzeige(&z.lizenz),
        lizenz_url: link(&z.lizenz),
        quelle: z.quelle.clone(),
        aenderungen: z.aenderungen.clone(),
        texte,
    }
}

fn link(name: &str) -> String {
    lizenz(name).map_or(String::new(), |l| l.url.to_string())
}

fn anzeige(name: &str) -> String {
    match name {
        "free (generated)" => "Frei (selbst erzeugt)",
        _ => lizenz(name).map_or(name, |l| l.name),
    }
    .to_string()
}

fn klang(b: &Block) -> Eintrag {
    Eintrag {
        werk: feld(b, "title").into(),
        urheber: feld(b, "author").into(),
        lizenz: anzeige(feld(b, "license")),
        lizenz_url: feld(b, "license_url").into(),
        quelle: feld(b, "source_url").into(),
        aenderungen: feld(b, "changes").into(),
        texte: Vec::new(),
    }
}

/// Radio tracks by artist: licences that demand attribution first, then the most tracks.
fn musik(katalog: &Katalog, zeilen: &[Zeile]) -> Vec<Gruppe> {
    let aenderungen = zeilen
        .iter()
        .find(|z| z.dateien.iter().any(|d| d == KATALOG))
        .map_or(String::new(), |z| z.aenderungen.clone());
    let mut gruppen = gruppieren(katalog.titel.iter().map(|t| {
        let e = Eintrag {
            werk: t.titel.clone(),
            urheber: t.kuenstler.clone(),
            lizenz: anzeige(&t.lizenz),
            lizenz_url: link(&t.lizenz),
            quelle: t.quelle.clone(),
            aenderungen: aenderungen.clone(),
            texte: Vec::new(),
        };
        (t.kuenstler.clone(), e)
    }));
    gruppen.sort_by_key(|g| {
        let pflicht = g.eintraege.iter().any(|e| e.lizenz.starts_with("CC BY"));
        (!pflicht, std::cmp::Reverse(g.eintraege.len()))
    });
    for g in &mut gruppen {
        g.eintraege.sort_by_key(|e| e.werk.to_lowercase());
    }
    gruppen
}

/// The game itself and our own material; the holder stands in the license text.
fn projekt(text: &str, zeilen: &[Zeile]) -> Vec<Gruppe> {
    let inhaber = text
        .lines()
        .find_map(|l| l.trim().strip_prefix("Copyright (c) "))
        .unwrap_or("")
        .trim_start_matches(|c: char| c.is_ascii_digit() || c == ' ');
    let spiel = Eintrag {
        werk: "Nivo City".into(),
        urheber: inhaber.into(),
        lizenz: text.lines().next().unwrap_or("").trim().into(),
        quelle: "https://www.nivo-game.de".into(),
        texte: vec!["datei:LICENSE".into()],
        ..Eintrag::default()
    };
    let eigene = zeilen.iter().filter(|z| z.eigen()).map(|z| {
        let mut e = aus_zeile(z);
        e.urheber = inhaber.into();
        ("Eigenes Material".to_string(), e)
    });
    gruppieren(std::iter::once(("Spiel".to_string(), spiel)).chain(eigene))
}

fn software(engine: &Engine, rust: &RustPakete, zeilen: &[Zeile]) -> Vec<Gruppe> {
    let godot = Eintrag {
        werk: format!("Godot Engine {}", engine.version)
            .trim_end()
            .to_string(),
        urheber: "Juan Linietsky, Ariel Manzur und die Mitwirkenden von Godot".into(),
        lizenz: "MIT".into(),
        lizenz_url: "https://godotengine.org/license".into(),
        quelle: "https://godotengine.org".into(),
        texte: vec!["godot".into()],
        ..Eintrag::default()
    };
    let teile = zusammengefasst(&engine.teile).into_iter().map(|t| {
        let e = Eintrag {
            urheber: t.urheber.join("; "),
            texte: engine_texte(&t.lizenz, &engine.lizenzen),
            werk: t.name,
            lizenz: t.lizenz,
            ..Eintrag::default()
        };
        ("In Godot enthalten".to_string(), e)
    });
    let pakete = rust.pakete.iter().map(|p| {
        let e = Eintrag {
            werk: format!("{} {}", p.name, p.version),
            urheber: p.urheber.clone(),
            lizenz: p.lizenz.clone(),
            quelle: p.quelle.clone(),
            texte: p.texte.iter().map(|i| format!("rust:{i}")).collect(),
            ..Eintrag::default()
        };
        ("Rust-Pakete der Spielbibliothek".to_string(), e)
    });
    let paketbau = zeilen
        .iter()
        .filter(|z| liegt_in(z, PAKETBAU))
        .map(|z| ("Nur im Linux-AppImage".to_string(), aus_zeile(z)));
    let alle = std::iter::once(("Spiel-Engine".to_string(), godot));
    gruppieren(alle.chain(paketbau).chain(teile).chain(pakete))
}

/// The engine lists a library once per folder: one entry per library and license, without the
/// engine itself.
fn zusammengefasst(teile: &[EngineTeil]) -> Vec<EngineTeil> {
    let mut out: Vec<EngineTeil> = Vec::new();
    for t in teile.iter().filter(|t| t.name != "Godot Engine") {
        let da = out
            .iter_mut()
            .find(|o| o.name == t.name && o.lizenz == t.lizenz);
        let Some(da) = da else {
            out.push(t.clone());
            continue;
        };
        for u in &t.urheber {
            if !da.urheber.contains(u) {
                da.urheber.push(u.clone());
            }
        }
    }
    out
}

/// Texts for an expression such as "Apache-2.0 and Expat".
fn engine_texte(ausdruck: &str, bekannt: &[String]) -> Vec<String> {
    let mut out: Vec<String> = Vec::new();
    for name in ausdruck
        .split(" and ")
        .flat_map(|s| s.split(" or "))
        .flat_map(|s| s.split(" with "))
        .flat_map(|s| s.split(", "))
    {
        let treffer = bekannt.iter().find(|b| b.eq_ignore_ascii_case(name.trim()));
        let text = treffer.map(|b| format!("engine:{b}"));
        out.extend(text.filter(|t| !out.contains(t)));
    }
    out
}
