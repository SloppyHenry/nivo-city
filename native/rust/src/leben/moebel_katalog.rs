//! Catalog of furniture (legacy 39 + new 206 PBR/Neon `wohnungsmoebel`),
//! surfaces, room specs and starter "Spilunke" presets.

use std::sync::OnceLock;

use serde::{Deserialize, Serialize};

/// Floor height in apartment GLBs (`boden_hoehe_m`).
pub const BODEN_Y: f64 = 0.05;
/// Refund share when selling a piece (percent).
pub const VERKAUF_PROZENT: i64 = 70;

#[derive(Clone, Debug, Serialize, Deserialize)]
pub struct MoebelDef {
    pub id: String,
    pub name: String,
    pub kategorie: String,
    pub untergruppe: String,
    pub stil: String,
    pub preis: i64,
    pub breite: f64,
    pub tiefe: f64,
    pub hoehe: f64,
    /// `"boden"`, `"teppich"`, `"wand"` or `"decke"` (`einrichtung_decke.rs`).
    pub montage: String,
    /// Asset subfolder under `assets/models/innen/` (`"wohnungsmoebel"`, `"moebel"` or a
    /// folder the piece shares with other buildings).
    pub ordner: String,
    /// Second way of standing: small decor, lamps and plants may also stand on top of a
    /// carrier (see `ablage`). Derived in [`katalog`] unless the entry says so.
    #[serde(default)]
    pub aufstellbar: bool,
    /// Height of the top surface of tables, chests and shelves that carry small pieces
    /// (`0.0` = carries nothing). Derived in [`katalog`] unless the entry names it, as the
    /// model is higher than its top (a lamp or books on it); below zero there: never any.
    #[serde(default)]
    pub ablage: f64,
    /// Where the spot of the piece (middle of its footprint at the lower end, hung pieces: at
    /// the ceiling) lies in its model, if not at the origin.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub versatz: Option<[f64; 3]>,
}

#[derive(Clone, Copy, Debug, Serialize)]
pub struct OberflaecheDef {
    pub id: &'static str,
    pub name: &'static str,
    /// `"wand"`, `"boden"` or `"decke"`.
    pub art: &'static str,
    pub preis: i64,
}

#[derive(Clone, Copy, Debug)]
pub struct RaumSpec {
    pub typ: &'static str,
    pub breite: f64,
    pub tiefe: f64,
    pub hoehe: f64,
    /// Visible underside of the ceiling above the origin of the room (m): what hangs from the
    /// ceiling is fixed there.
    pub decke: f64,
    /// Behind this z the sky is open (roof terrace), nothing can hang there.
    pub decke_bis: f64,
    pub tuer_x: f64,
    pub tuer_z: f64,
}

/// The authored homes, built larger than real rooms like the generated flats
/// (`interior/masse.rs`). Their models carry the same numbers (`tests/unit/test_room_scale.gd`);
/// after a change stored furnishings need a new step in `umbau.rs`.
pub const RAEUME: &[RaumSpec] = &[
    RaumSpec {
        typ: "innen/wohnen/einzimmer",
        breite: 7.0,
        tiefe: 9.0,
        hoehe: 3.6,
        decke: BODEN_Y + 3.6,
        decke_bis: f64::INFINITY,
        tuer_x: -2.5,
        tuer_z: -4.5,
    },
    RaumSpec {
        typ: "innen/wohnen/wg_zimmer",
        breite: 5.5,
        tiefe: 5.5,
        hoehe: 3.6,
        decke: BODEN_Y + 3.6,
        decke_bis: f64::INFINITY,
        tuer_x: 1.75,
        tuer_z: -2.75,
    },
    RaumSpec {
        typ: "innen/wohnen/loft",
        breite: 11.0,
        tiefe: 13.0,
        hoehe: 4.0,
        decke: BODEN_Y + 4.0,
        decke_bis: f64::INFINITY,
        tuer_x: 4.5,
        tuer_z: -6.5,
    },
    RaumSpec {
        typ: "innen/wohnen/penthouse",
        breite: 13.0,
        tiefe: 18.0,
        hoehe: 3.8,
        decke: BODEN_Y + 3.8,
        decke_bis: 6.0,
        tuer_x: 5.5,
        tuer_z: -9.0,
    },
];

pub const FARBEN: &[&str] = &[
    "standard",
    "anthrazit",
    "cyan",
    "pink",
    "warm",
    "gruen",
    "violett",
    "sand",
];

pub const OBERFLAECHEN: &[OberflaecheDef] = &[
    OberflaecheDef {
        id: "wand_spilunke",
        name: "Ranziger Putz",
        art: "wand",
        preis: 0,
    },
    OberflaecheDef {
        id: "wand_beton",
        name: "Sichtbeton",
        art: "wand",
        preis: 45,
    },
    OberflaecheDef {
        id: "wand_nachtblau",
        name: "Nachtblau",
        art: "wand",
        preis: 60,
    },
    OberflaecheDef {
        id: "wand_violett",
        name: "Neon-Violett",
        art: "wand",
        preis: 75,
    },
    OberflaecheDef {
        id: "wand_ziegel",
        name: "Loft-Ziegel",
        art: "wand",
        preis: 90,
    },
    OberflaecheDef {
        id: "wand_holz",
        name: "Holzpaneele",
        art: "wand",
        preis: 110,
    },
    OberflaecheDef {
        id: "wand_cyber",
        name: "Cyber-Cyan",
        art: "wand",
        preis: 130,
    },
    OberflaecheDef {
        id: "wand_edel",
        name: "Mitternacht",
        art: "wand",
        preis: 160,
    },
    OberflaecheDef {
        id: "boden_spilunke",
        name: "Altes Linoleum",
        art: "boden",
        preis: 0,
    },
    OberflaecheDef {
        id: "boden_dielen",
        name: "Holzdielen",
        art: "boden",
        preis: 55,
    },
    OberflaecheDef {
        id: "boden_parkett",
        name: "Warmes Parkett",
        art: "boden",
        preis: 95,
    },
    OberflaecheDef {
        id: "boden_beton",
        name: "Estrich",
        art: "boden",
        preis: 65,
    },
    OberflaecheDef {
        id: "boden_fliese",
        name: "Schiefer-Fliese",
        art: "boden",
        preis: 110,
    },
    OberflaecheDef {
        id: "boden_teppich",
        name: "Velours-Teppich",
        art: "boden",
        preis: 120,
    },
    OberflaecheDef {
        id: "boden_marmor",
        name: "Dunkler Stein",
        art: "boden",
        preis: 180,
    },
    OberflaecheDef {
        id: "boden_neon",
        name: "Studio-Boden",
        art: "boden",
        preis: 210,
    },
    OberflaecheDef {
        id: "decke_putz",
        name: "Glatter Putz",
        art: "decke",
        preis: 0,
    },
    OberflaecheDef {
        id: "decke_weiss",
        name: "Heller Strukturputz",
        art: "decke",
        preis: 40,
    },
    OberflaecheDef {
        id: "decke_beton",
        name: "Betondecke",
        art: "decke",
        preis: 60,
    },
    OberflaecheDef {
        id: "decke_holz",
        name: "Holzbalken",
        art: "decke",
        preis: 90,
    },
    OberflaecheDef {
        id: "decke_kassette",
        name: "Kassettendecke",
        art: "decke",
        preis: 120,
    },
    OberflaecheDef {
        id: "decke_nacht",
        name: "Sternenhimmel",
        art: "decke",
        preis: 140,
    },
];

const WOHNUNGSMOEBEL_JSON: &str = include_str!("wohnungsmoebel_katalog.json");

type LegacyRow = (
    &'static str,
    &'static str,
    &'static str,
    &'static str,
    &'static str,
    i64,
    f64,
    f64,
    f64,
    &'static str,
);

fn legacy_moebel() -> Vec<MoebelDef> {
    let rows: &[LegacyRow] = &[
        (
            "sofa_billig",
            "Sofa (Alt)",
            "moebel",
            "sofas",
            "billig",
            60,
            1.4,
            0.85,
            0.8,
            "boden",
        ),
        (
            "sofa_solide",
            "Sofa (Solide)",
            "moebel",
            "sofas",
            "solide",
            180,
            1.8,
            0.9,
            0.9,
            "boden",
        ),
        (
            "sofa_luxus",
            "Sofa (Luxus)",
            "moebel",
            "sofas",
            "luxus",
            480,
            2.4,
            0.85,
            1.02,
            "boden",
        ),
        (
            "sessel_billig",
            "Sessel (Alt)",
            "moebel",
            "sofas",
            "billig",
            35,
            0.7,
            0.85,
            0.8,
            "boden",
        ),
        (
            "sessel_solide",
            "Sessel (Solide)",
            "moebel",
            "sofas",
            "solide",
            110,
            0.85,
            0.85,
            1.0,
            "boden",
        ),
        (
            "sessel_luxus",
            "Sessel (Luxus)",
            "moebel",
            "sofas",
            "luxus",
            290,
            1.2,
            0.85,
            1.02,
            "boden",
        ),
        (
            "tisch_billig",
            "Tisch (Alt)",
            "moebel",
            "tische",
            "billig",
            40,
            1.2,
            0.8,
            0.75,
            "boden",
        ),
        (
            "tisch_solide",
            "Tisch (Solide)",
            "moebel",
            "tische",
            "solide",
            130,
            1.6,
            0.9,
            0.8,
            "boden",
        ),
        (
            "tisch_luxus",
            "Tisch (Luxus)",
            "moebel",
            "tische",
            "luxus",
            340,
            2.0,
            1.0,
            0.8,
            "boden",
        ),
        (
            "stuhl_billig",
            "Stuhl (Alt)",
            "moebel",
            "stuehle",
            "billig",
            15,
            0.4,
            0.4,
            0.9,
            "boden",
        ),
        (
            "stuhl_solide",
            "Stuhl (Solide)",
            "moebel",
            "stuehle",
            "solide",
            45,
            0.4,
            0.4,
            1.0,
            "boden",
        ),
        (
            "stuhl_luxus",
            "Stuhl (Luxus)",
            "moebel",
            "stuehle",
            "luxus",
            120,
            0.5,
            0.45,
            1.3,
            "boden",
        ),
        (
            "schrank_billig",
            "Schrank (Alt)",
            "moebel",
            "schraenke",
            "billig",
            55,
            0.8,
            0.5,
            1.77,
            "boden",
        ),
        (
            "schrank_solide",
            "Schrank (Solide)",
            "moebel",
            "schraenke",
            "solide",
            160,
            1.2,
            0.65,
            2.15,
            "boden",
        ),
        (
            "schrank_luxus",
            "Schrank (Luxus)",
            "moebel",
            "schraenke",
            "luxus",
            420,
            1.8,
            0.65,
            2.45,
            "boden",
        ),
        (
            "bett_billig",
            "Bett (Alt)",
            "moebel",
            "betten",
            "billig",
            50,
            0.93,
            2.0,
            0.6,
            "boden",
        ),
        (
            "bett_solide",
            "Bett (Solide)",
            "moebel",
            "betten",
            "solide",
            170,
            1.6,
            2.0,
            0.8,
            "boden",
        ),
        (
            "kueche_billig",
            "Küche (Alt)",
            "sonstiges",
            "kueche_bad",
            "billig",
            120,
            2.4,
            0.68,
            1.95,
            "boden",
        ),
        (
            "kueche_solide",
            "Küche (Solide)",
            "sonstiges",
            "kueche_bad",
            "solide",
            360,
            2.4,
            0.9,
            1.95,
            "boden",
        ),
        (
            "kueche_luxus",
            "Küche (Luxus)",
            "sonstiges",
            "kueche_bad",
            "luxus",
            850,
            2.4,
            0.9,
            1.95,
            "boden",
        ),
        (
            "bad_billig",
            "Bad (Alt)",
            "sonstiges",
            "kueche_bad",
            "billig",
            100,
            2.0,
            0.73,
            1.4,
            "boden",
        ),
        (
            "bad_solide",
            "Bad (Solide)",
            "sonstiges",
            "kueche_bad",
            "solide",
            310,
            2.0,
            1.03,
            1.4,
            "boden",
        ),
        (
            "bad_luxus",
            "Bad (Luxus)",
            "sonstiges",
            "kueche_bad",
            "luxus",
            760,
            2.05,
            1.0,
            1.4,
            "boden",
        ),
        (
            "fernseher_billig",
            "Fernseher (Alt)",
            "sonstiges",
            "technik",
            "billig",
            75,
            0.9,
            0.4,
            0.93,
            "boden",
        ),
        (
            "fernseher_solide",
            "Fernseher (Solide)",
            "sonstiges",
            "technik",
            "solide",
            240,
            1.5,
            0.4,
            1.1,
            "boden",
        ),
        (
            "fernseher_luxus",
            "Fernseher (Luxus)",
            "sonstiges",
            "technik",
            "luxus",
            620,
            1.9,
            0.5,
            1.35,
            "boden",
        ),
        (
            "lampe_billig",
            "Stehlampe (Alt)",
            "deko",
            "licht",
            "billig",
            25,
            0.32,
            0.32,
            1.35,
            "boden",
        ),
        (
            "lampe_solide",
            "Stehlampe (Solide)",
            "deko",
            "licht",
            "solide",
            80,
            0.32,
            0.32,
            1.55,
            "boden",
        ),
        (
            "lampe_luxus",
            "Stehlampe (Luxus)",
            "deko",
            "licht",
            "luxus",
            210,
            0.45,
            0.45,
            1.7,
            "boden",
        ),
        (
            "pflanze_billig",
            "Pflanze (Alt)",
            "deko",
            "pflanzen",
            "billig",
            18,
            0.32,
            0.28,
            0.85,
            "boden",
        ),
        (
            "pflanze_solide",
            "Pflanze (Solide)",
            "deko",
            "pflanzen",
            "solide",
            55,
            0.4,
            0.35,
            0.77,
            "boden",
        ),
        (
            "pflanze_luxus",
            "Pflanze (Luxus)",
            "deko",
            "pflanzen",
            "luxus",
            150,
            1.08,
            0.93,
            1.38,
            "boden",
        ),
        (
            "teppich_billig",
            "Teppich (Alt)",
            "boden",
            "teppiche",
            "billig",
            22,
            1.6,
            1.1,
            0.03,
            "teppich",
        ),
        (
            "teppich_solide",
            "Teppich (Solide)",
            "boden",
            "teppiche",
            "solide",
            75,
            2.4,
            1.8,
            0.05,
            "teppich",
        ),
        (
            "teppich_luxus",
            "Teppich (Luxus)",
            "boden",
            "teppiche",
            "luxus",
            220,
            2.8,
            2.0,
            0.05,
            "teppich",
        ),
        (
            "wandbild_billig",
            "Wandbild (Alt)",
            "wand",
            "bilder",
            "billig",
            20,
            0.8,
            0.05,
            0.6,
            "wand",
        ),
        (
            "wandbild_solide",
            "Wandbild (Solide)",
            "wand",
            "bilder",
            "solide",
            65,
            1.2,
            0.17,
            0.9,
            "wand",
        ),
        (
            "wandbild_luxus",
            "Wandbild (Luxus)",
            "wand",
            "bilder",
            "luxus",
            190,
            1.8,
            0.1,
            1.2,
            "wand",
        ),
    ];
    rows.iter()
        .map(
            |&(id, name, kat, ug, stil, preis, breite, tiefe, hoehe, montage)| MoebelDef {
                id: id.into(),
                name: name.into(),
                kategorie: kat.into(),
                untergruppe: ug.into(),
                stil: stil.into(),
                preis,
                breite,
                tiefe,
                hoehe,
                montage: montage.into(),
                ordner: "moebel".into(),
                aufstellbar: false,
                ablage: 0.0,
                versatz: None,
            },
        )
        .collect()
}

pub fn katalog() -> &'static [MoebelDef] {
    static ALL: OnceLock<Vec<MoebelDef>> = OnceLock::new();
    ALL.get_or_init(|| {
        let mut out: Vec<MoebelDef> = serde_json::from_str(WOHNUNGSMOEBEL_JSON).unwrap_or_default();
        for leg in legacy_moebel() {
            if !out.iter().any(|m| m.id == leg.id) {
                out.push(leg);
            }
        }
        for m in &mut out {
            m.aufstellbar = m.aufstellbar || ist_aufstellbar(m);
            if m.ablage == 0.0 && !m.aufstellbar {
                m.ablage = ablage_von(m);
            }
            m.ablage = m.ablage.max(0.0);
        }
        out
    })
}

/// Small floor decor, lamps and plants may stand on a carrier.
fn ist_aufstellbar(m: &MoebelDef) -> bool {
    m.montage == "boden"
        && matches!(
            m.untergruppe.as_str(),
            "deko" | "lampe" | "pflanze" | "kunst"
        )
        && m.breite <= 0.7
        && m.tiefe <= 0.7
        && m.hoehe <= 0.9
}

/// Top height of tables, chests and shelves (`0.0` for everything else).
fn ablage_von(m: &MoebelDef) -> f64 {
    let carrier = m.montage == "boden"
        && matches!(m.untergruppe.as_str(), "tisch" | "kommode" | "regal")
        && (0.3..=2.1).contains(&m.hoehe)
        && m.breite >= 0.35
        && m.tiefe >= 0.25
        && !m.id.contains("stuhl")
        && !m.id.contains("hocker");
    if carrier { m.hoehe } else { 0.0 }
}

pub fn moebel_by_id(id: &str) -> Option<&'static MoebelDef> {
    katalog().iter().find(|m| m.id == id)
}

pub fn oberflaeche_by_id(id: &str) -> Option<OberflaecheDef> {
    OBERFLAECHEN.iter().copied().find(|o| o.id == id)
}

pub fn raum(typ: &str) -> RaumSpec {
    if let Some(r) = super::wohnung_raum::raum(typ) {
        return r;
    }
    RAEUME
        .iter()
        .copied()
        .find(|r| r.typ == typ)
        .unwrap_or(RAEUME[0])
}

/// Starter "ranzige Spilunke" items as `(teil, x, y, z, rot, wand)`: only the shabbiest
/// `_schrott` pieces, with a small bathroom (see [`start_waende`]) and a mirror over the sink.
/// Everything sits on the side away from the entrance (`s`), the kitchen on the other wall;
/// only the bare minimum, all against the walls, so the room has clear walkways.
pub fn start_spilunke(typ: &str) -> Vec<(&'static str, f64, f64, f64, i64, &'static str)> {
    let r = raum(typ);
    let (rx, rz) = (r.breite * 0.5, r.tiefe * 0.5);
    let s = if r.tuer_x > 0.0 { -1.0 } else { 1.0 };
    // rot facing +x is 3, facing -x is 1; wall items use the same as the wall they hang on.
    let (rot_s, wand_s, rot_o, wand_o) = if s > 0.0 {
        (1, "+x", 3, "-x")
    } else {
        (3, "-x", 1, "+x")
    };
    // The lamp stands by the kitchen wall; in the smallest room that spot belongs to the door.
    let lampe = if rz >= 3.0 {
        (-s * (rx - 0.3), -0.65)
    } else {
        (s * (rx - 1.6), -rz + 1.0)
    };
    let mut out = vec![
        ("lampe_schrott", lampe.0, BODEN_Y, lampe.1, 0, ""),
        (
            "toilette_schrott",
            s * (rx - 0.35),
            BODEN_Y,
            rz - 0.31,
            0,
            "",
        ),
        (
            "waschbecken_schrott",
            s * (rx - 0.23),
            BODEN_Y,
            rz - 1.2,
            rot_s,
            "",
        ),
        (
            "spiegel_schrott",
            s * (rx - 0.03),
            1.15,
            rz - 1.2,
            rot_s,
            wand_s,
        ),
        ("bett_schrott", s * (rx - 0.6), BODEN_Y, -rz + 1.05, 2, ""),
        (
            "schrank_schrott",
            s * (rx - 1.6),
            BODEN_Y,
            -rz + 0.26,
            2,
            "",
        ),
        ("herd_schrott", -s * (rx - 0.33), BODEN_Y, 0.0, rot_o, ""),
        ("spuele_schrott", -s * (rx - 0.33), BODEN_Y, 0.66, rot_o, ""),
        (
            "kuehlschrank_schrott",
            -s * (rx - 0.36),
            BODEN_Y,
            1.35,
            rot_o,
            "",
        ),
        ("tisch_schrott", -s * (rx - 1.6), BODEN_Y, rz - 0.6, 0, ""),
        ("stuhl_schrott", -s * (rx - 1.6), BODEN_Y, rz - 1.05, 2, ""),
        (
            "bild_poster_schrott",
            -s * (rx - 0.03),
            1.5,
            -1.2,
            rot_o,
            wand_o,
        ),
    ];
    if rz >= 3.0 {
        // Larger rooms get a sofa and a bin in the corner; the middle stays free to walk.
        out.extend([
            ("sofa_schrott", s * (rx - 0.45), BODEN_Y, 0.2, rot_s, ""),
            (
                "muelleimer_schrott",
                -s * (rx - 0.3),
                BODEN_Y,
                rz - 0.3,
                0,
                "",
            ),
        ]);
    }
    out
}

/// Inner walls of the starter bathroom as `(x0, z0, x1, z1, art, tuer)`: a corner at the
/// far end, on the side away from the entrance, with a shabby door.
pub fn start_waende(typ: &str) -> Vec<(f64, f64, f64, f64, &'static str, &'static str)> {
    let r = raum(typ);
    let (rx, rz) = (r.breite * 0.5, r.tiefe * 0.5);
    let s = if r.tuer_x > 0.0 { -1.0 } else { 1.0 };
    // The one-room flat has its own niche of 2 m by 2 m around the bathroom.
    let (breit, tief) = if typ.ends_with("einzimmer") {
        (1.5, 1.9)
    } else {
        (2.1, 2.5)
    };
    let (bx, bz) = (s * (rx - breit), rz - tief);
    vec![
        (bx, bz, bx, rz, "voll", ""),
        (bx, bz, s * rx, bz, "tuer", "tuer_schrott"),
    ]
}
