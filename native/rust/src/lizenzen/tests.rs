use std::collections::BTreeSet;
use std::path::Path;

use super::quellen::{bloecke, passt, tabelle};
use super::*;

const MD: &str = "\
| File | Work | Author | License | Source | Changes |
|---|---|---|---|---|---|
| `fonts/A-*.ttf` | A | Ann | SIL Open Font License 1.1 (`fonts/A-OFL.txt`) | https://a.example | |
| `audio/sfx/horn.wav` | Horn | this project | free (generated) | `tools/gen_audio.py` | |
| `resources/musik/katalog.json` | Radio | see | CC BY 4.0 | https://m.example | re-encoded |
";

fn klang(file: &str, lizenz: &str, url: &str) -> String {
    format!(
        "[[asset]]\nfile = \"{file}\"\ntitle = \"T\"\nauthor = \"B\"\nsource_url = \"https://b.example/x\"\n\
         license = \"{lizenz}\"\nlicense_url = \"{url}\" # link\ncredit = false\n"
    )
}

const CC0: &str = "https://creativecommons.org/publicdomain/zero/1.0/";

fn quellen() -> Quellen {
    Quellen {
        credits_md: MD.into(),
        audio_toml: klang("sfx/steps/grass_*.wav", "CC0", CC0),
        katalog: Katalog {
            titel: vec![Titel {
                titel: "Song".into(),
                kuenstler: "Kim".into(),
                lizenz: "CC-BY-4.0".into(),
                quelle: "https://k.example".into(),
            }],
        },
        ..Quellen::default()
    }
}

fn dateien(mehr: &[&str]) -> Vec<String> {
    let basis = [
        "fonts/A-Regular.ttf",
        "fonts/A-OFL.txt",
        "audio/sfx/horn.wav",
        "audio/sfx/steps/grass_0.wav",
    ];
    basis.iter().chain(mehr).map(|s| s.to_string()).collect()
}

/// Exactly one problem that contains all of `teile`.
fn ein_problem(q: &Quellen, files: &[String], teile: &[&str]) {
    let p = pruefen(q, files);
    assert_eq!(p.len(), 1, "{p:?}");
    assert!(teile.iter().all(|t| p[0].contains(t)), "{p:?}");
}

#[test]
fn complete_credits_have_no_problems() {
    assert_eq!(pruefen(&quellen(), &dateien(&[])), Vec::<String>::new());
}

#[test]
fn a_file_without_entry_is_named() {
    let q = quellen();
    ein_problem(
        &q,
        &dateien(&["audio/sfx/new.wav"]),
        &["audio/sfx/new.wav", "CREDITS.toml"],
    );
    ein_problem(
        &q,
        &dateien(&["fonts/B.ttf"]),
        &["fonts/B.ttf", "CREDITS.md"],
    );
}

#[test]
fn own_sounds_must_be_named_one_by_one() {
    let mut q = quellen();
    q.credits_md = MD.replace("audio/sfx/horn.wav", "audio/sfx/*.wav");
    ein_problem(&q, &dateien(&[]), &["audio/sfx/horn.wav"]);
}

#[test]
fn own_logos_must_be_named_one_by_one() {
    let mut q = quellen();
    q.credits_md += "| `ui/**` | Pictures | this project | MIT (`LICENSE`) | generated | |\n";
    assert!(pruefen(&q, &dateien(&["ui/settings/a.webp"])).is_empty());
    ein_problem(&q, &dateien(&["ui/radio/a.png"]), &["ui/radio/a.png"]);
}

/// Software of a package may have any license, but needs its text; it is shown as software.
#[test]
fn software_of_a_package_needs_its_license_text() {
    let zeile = "| `tools/release/x.sh` | Loader | Lee | MIT, Zlib (`licenses/x.txt`) | https://x.example | |\n";
    let mut q = quellen();
    q.credits_md += zeile;
    assert!(pruefen(&q, &dateien(&[])).is_empty());
    let software = register(&q).pop().unwrap();
    let e = software.gruppen.iter().flat_map(|g| &g.eintraege);
    let e = e.clone().find(|e| e.werk == "Loader").unwrap();
    assert_eq!(e.lizenz, "MIT, Zlib");
    assert_eq!(e.texte, ["datei:assets/licenses/x.txt"]);
    q.credits_md = MD.to_string() + &zeile.replace(" (`licenses/x.txt`)", "");
    ein_problem(&q, &dateien(&[]), &["Loader", "Lizenztext"]);
}

#[test]
fn a_forbidden_license_is_named() {
    let mut q = quellen();
    q.katalog.titel[0].lizenz = "CC-BY-NC-4.0".into();
    ein_problem(&q, &dateien(&[]), &["Song", "CC-BY-NC-4.0"]);
}

#[test]
fn attribution_needs_author_source_and_license_link() {
    let mut q = quellen();
    q.katalog.titel[0].kuenstler.clear();
    q.katalog.titel[0].quelle.clear();
    ein_problem(&q, &dateien(&[]), &["Urheber", "Quelle"]);
    let mut q = quellen();
    q.audio_toml = klang("sfx/steps/grass_*.wav", "CC-BY-4.0", CC0);
    ein_problem(&q, &dateien(&[]), &["Lizenzlink"]);
}

#[test]
fn unreadable_lines_and_entries_without_file_are_named() {
    let mut q = quellen();
    q.audio_toml.push_str("changes = \"open\n");
    ein_problem(&q, &dateien(&[]), &["Zeile 9"]);
    let mut q = quellen();
    q.audio_toml += &klang("sfx/gone.wav", "CC0", CC0);
    ein_problem(&q, &dateien(&[]), &["sfx/gone.wav"]);
    assert_eq!(tabelle("| a |\n|---|\n| b |").1.len(), 1);
}

#[test]
fn values_keep_quotes_and_hashes() {
    let (b, fehler) = bloecke("[[asset]]\ntitle = \"a \\\"b\\\" #1 = x\"\n");
    assert!(fehler.is_empty());
    assert_eq!(b[0]["title"], "a \"b\" #1 = x");
}

#[test]
fn patterns_stay_within_a_folder_unless_doubled() {
    assert!(passt("a/*.wav", "a/b.wav"));
    assert!(!passt("a/*.wav", "a/b/c.wav"));
    assert!(passt("a/**", "a/b/c.wav"));
    assert!(!passt("a/b", "a/bc"));
}

#[test]
fn the_register_carries_attribution_and_texts() {
    let mut q = quellen();
    q.engine = Engine {
        version: "4.8".into(),
        lizenzen: vec!["Expat".into(), "Apache-2.0".into()],
        teile: vec![EngineTeil {
            name: "lib".into(),
            urheber: vec!["X".into()],
            lizenz: "Apache-2.0 and Expat".into(),
        }],
    };
    let r = register(&q);
    let ids: Vec<&str> = r.iter().map(|a| a.id).collect();
    assert_eq!(
        ids,
        [
            "projekt",
            "musik",
            "klaenge",
            "modelle",
            "schriften",
            "software"
        ]
    );
    let song = &r[1].gruppen[0].eintraege[0];
    assert_eq!(song.lizenz, "CC BY 4.0");
    assert_eq!(
        song.lizenz_url,
        "https://creativecommons.org/licenses/by/4.0/"
    );
    assert_eq!(song.aenderungen, "re-encoded");
    assert_eq!(r[2].gruppen[0].titel, "b.example");
    assert_eq!(
        r[4].gruppen[0].eintraege[0].texte,
        ["datei:assets/fonts/A-OFL.txt"]
    );
    assert_eq!(
        r[5].gruppen[1].eintraege[0].texte,
        ["engine:Apache-2.0", "engine:Expat"]
    );
}

/// `resources/lizenzen/rust_pakete.json` knows every package of `Cargo.lock`.
#[test]
fn the_rust_package_list_matches_the_lock_file() {
    let crate_dir = Path::new(env!("CARGO_MANIFEST_DIR"));
    let lock = std::fs::read_to_string(crate_dir.join("Cargo.lock")).unwrap();
    let liste = crate_dir.join("../../resources/lizenzen/rust_pakete.json");
    let liste: serde_json::Value =
        serde_json::from_str(&std::fs::read_to_string(liste).unwrap()).unwrap();
    let mut im_lock = BTreeSet::new();
    let mut name = "";
    for line in lock.lines() {
        if let Some(n) = line.strip_prefix("name = ") {
            name = n.trim_matches('"');
        } else if let Some(v) = line.strip_prefix("version = ")
            && !name.is_empty()
            && name != env!("CARGO_PKG_NAME")
        {
            im_lock.insert(format!("{name} {}", v.trim_matches('"')));
        }
    }
    let texte = liste["texte"].as_array().unwrap().len() as u64;
    let mut bekannt: BTreeSet<String> = liste["nicht_enthalten"]
        .as_array()
        .unwrap()
        .iter()
        .map(|v| v.as_str().unwrap().to_string())
        .collect();
    // The first entry is the standard library, which is not in the lock file.
    for p in &liste["pakete"].as_array().unwrap()[1..] {
        let nummern = p["texte"].as_array().unwrap();
        assert!(!nummern.is_empty() && nummern.iter().all(|n| n.as_u64().unwrap() < texte));
        bekannt.insert(format!(
            "{} {}",
            p["name"].as_str().unwrap(),
            p["version"].as_str().unwrap()
        ));
    }
    let hinweis = "run tools/gen_rust_licenses.py";
    let fehlt: Vec<_> = im_lock.difference(&bekannt).collect();
    let alt: Vec<_> = bekannt.difference(&im_lock).collect();
    assert!(fehlt.is_empty(), "not listed, {hinweis}: {fehlt:?}");
    assert!(
        alt.is_empty(),
        "no longer in Cargo.lock, {hinweis}: {alt:?}"
    );
}

#[test]
fn the_game_hands_over_the_json_files_as_text() {
    let raw = serde_json::json!({
        "katalog": r#"{"version": 1, "titel": [{"titel": "Song"}]}"#,
        "rust": r#"{"pakete": [{"name": "a", "texte": [3]}], "texte": []}"#,
    });
    let q: Quellen = serde_json::from_value(raw).unwrap();
    assert_eq!(q.katalog.titel[0].titel, "Song");
    assert_eq!(q.rust.pakete[0].texte, [3]);
}

#[test]
fn an_engine_library_in_several_folders_is_one_entry() {
    let teil = |name: &str, urheber: &str| EngineTeil {
        name: name.into(),
        urheber: vec![urheber.into()],
        lizenz: "Zlib".into(),
    };
    let q = Quellen {
        engine: Engine {
            teile: vec![teil("Godot Engine", "G"), teil("a", "X"), teil("a", "Y")],
            ..Engine::default()
        },
        ..Quellen::default()
    };
    let teile = &register(&q)[5].gruppen[1].eintraege;
    assert_eq!(teile.len(), 1);
    assert_eq!(teile[0].urheber, "X; Y");
}
