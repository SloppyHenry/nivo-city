//! The findings in German: what is wrong and what helps. Editor, map check and map server show
//! the same words.

use super::check::{Finding, Kind};
use super::doc::Doc;
use crate::underground::Kind as RoomKind;

/// One finding in words.
pub struct Words {
    pub id: &'static str,
    /// Error: trains cannot run or people cannot get in. Else a hint.
    pub error: bool,
    pub text: String,
    pub advice: &'static str,
}

/// Number with a German decimal comma.
fn n(v: f64, digits: usize) -> String {
    format!("{v:.digits$}").replace('.', ",")
}

fn station(doc: &Doc, id: u32) -> String {
    let hall = doc.halls.iter().find(|h| h.station.id == id);
    hall.map_or_else(|| format!("Bahnhof {id}"), |h| format!("„{}“", h.name))
}

fn track(doc: &Doc, id: u32) -> String {
    let t = doc.stretches.iter().find(|t| t.track.id == id);
    let end = |s: Option<(u32, bool)>| s.map_or("offenes Ende".into(), |s| station(doc, s.0));
    t.map_or_else(
        || format!("Strecke {id}"),
        |t| format!("Strecke {} – {}", end(t.track.a), end(t.track.b)),
    )
}

fn line(doc: &Doc, id: u32) -> String {
    let l = doc.services.iter().find(|l| l.id == id);
    l.map_or_else(|| format!("Linie {id}"), |l| format!("Linie „{}“", l.name))
}

fn exit(value: f64) -> char {
    ['A', 'B', 'C', 'D'][(value.round() as usize).clamp(1, 4) - 1]
}

fn room(value: f64) -> &'static str {
    match RoomKind::from(value as i64) {
        Some(RoomKind::MetroStation) => "einen anderen Bahnhof",
        Some(RoomKind::MetroTunnel) => "einen anderen U-Bahn-Tunnel",
        Some(RoomKind::Garage) => "eine Tiefgarage",
        Some(RoomKind::RoadTunnel) => "einen Straßentunnel",
        Some(RoomKind::Cellar) => "einen Keller",
        _ => "ein Gewässer",
    }
}

pub fn words(doc: &Doc, f: &Finding) -> Words {
    let w = |id, error, text, advice| Words {
        id,
        error,
        text,
        advice,
    };
    match f.kind {
        Kind::House | Kind::Road | Kind::Water | Kind::Uneven | Kind::NoStairs | Kind::NoLine => {
            of_station(doc, f, &w)
        }
        Kind::Radius | Kind::Grade | Kind::Piece | Kind::OpenEnd | Kind::Shallow => {
            of_track(doc, f, &w)
        }
        Kind::Blocked => {
            let own = if doc.halls.iter().any(|h| h.station.id == f.id) {
                station(doc, f.id)
            } else {
                track(doc, f.id)
            };
            w(
                "ubahn_belegt",
                true,
                format!("{own} stößt an {}.", room(f.value)),
                "Seitlich vorbei oder tiefer bauen; 1 m Erde muss dazwischen bleiben.",
            )
        }
        _ => of_line(doc, f, &w),
    }
}

type Make<'a> = &'a dyn Fn(&'static str, bool, String, &'static str) -> Words;

fn of_station(doc: &Doc, f: &Finding, w: Make) -> Words {
    let name = station(doc, f.id);
    let (whole, tunnel) = (f.value == 0.0, f.value == 5.0);
    match f.kind {
        Kind::House if whole => w(
            "ubahn_unter_haus",
            true,
            format!("{name} liegt unter einem Haus."),
            "Bahnhof unter eine Straße oder einen Platz schieben.",
        ),
        Kind::House => w(
            "ubahn_aufgang",
            true,
            format!("Aufgang {} von {name} endet in einem Haus.", exit(f.value)),
            "Aufgang weglassen oder den Bahnhof verschieben.",
        ),
        Kind::Road => w(
            "ubahn_aufgang",
            true,
            format!(
                "Aufgang {} von {name} endet auf der Fahrbahn.",
                exit(f.value)
            ),
            "Die Treppen liegen 9,4 m neben der Mitte: Sie passen auf den Gehweg einer Hauptstraße (MAIN).",
        ),
        Kind::Water if tunnel => w(
            "ubahn_im_wasser",
            true,
            format!("{} liegt zu dicht unter einem Gewässer.", track(doc, f.id)),
            "Bahnhöfe weiter vom Ufer weg setzen, damit der Tunnel tief genug hinunterkommt.",
        ),
        Kind::Water if whole => w(
            "ubahn_im_wasser",
            true,
            format!("{name} liegt unter Wasser."),
            "Bahnhof an Land setzen.",
        ),
        Kind::Water => w(
            "ubahn_im_wasser",
            true,
            format!("Aufgang {} von {name} endet im Wasser.", exit(f.value)),
            "Aufgang weglassen oder den Bahnhof verschieben.",
        ),
        Kind::Uneven => w(
            "ubahn_schraeg",
            true,
            format!(
                "Die Straße über {name} ist zu schräg: {} m Unterschied, erlaubt sind 0,3 m.",
                n(f.value.abs(), 1)
            ),
            "Flachere Stelle oder kürzeren Bahnhof wählen.",
        ),
        Kind::NoStairs if whole => w(
            "ubahn_ohne_aufgang",
            true,
            format!("{name} hat keinen Aufgang."),
            "Je Bahnsteig mindestens einen Aufgang setzen.",
        ),
        Kind::NoStairs => w(
            "ubahn_ohne_aufgang",
            false,
            format!("{name}: Ein Bahnsteig hat keinen Aufgang."),
            "Je Bahnsteig mindestens einen Aufgang setzen.",
        ),
        _ => w(
            "ubahn_ohne_linie",
            false,
            format!("An {name} hält keine Linie."),
            "Bahnhof in eine Linie aufnehmen.",
        ),
    }
}

fn of_track(doc: &Doc, f: &Finding, w: Make) -> Words {
    let name = track(doc, f.id);
    match f.kind {
        Kind::Radius => w(
            "ubahn_kurve_eng",
            true,
            format!(
                "{name}: Bogen zu eng, {} m, nötig sind 60 m.",
                n(f.value, 0)
            ),
            "Punkte weiter auseinander setzen oder den Bahnhof in Fahrtrichtung drehen.",
        ),
        Kind::Grade => w(
            "ubahn_zu_steil",
            true,
            format!(
                "{name} ist zu steil: {} %, erlaubt sind 4 %.",
                n(100.0 * f.value, 1)
            ),
            "Bahnhöfe weiter auseinander oder auf ähnliche Höhe setzen.",
        ),
        Kind::Piece => w(
            "ubahn_zu_kurz",
            true,
            format!(
                "{name}: Zwei Punkte liegen zu dicht beieinander ({} m).",
                n(f.value, 1)
            ),
            "Mindestens 12 m Abstand lassen.",
        ),
        Kind::Shallow => w(
            "ubahn_zu_flach",
            true,
            format!("{name} liegt zu dicht unter der Oberfläche."),
            "Tiefer führen oder die Bahnhöfe weiter auseinander setzen.",
        ),
        _ => w(
            "ubahn_offenes_ende",
            false,
            format!("{name} endet ohne Bahnhof."),
            "Bahnhof ans Ende setzen.",
        ),
    }
}

fn headway(doc: &Doc, f: &Finding) -> String {
    let now = doc.services.iter().find(|l| l.id == f.id);
    let now = n(now.map_or(0.0, |l| l.headway), 0);
    let name = line(doc, f.id);
    let next = match f.value {
        v if v > 0.0 => format!(", ab {} s passt es", n(v, 0)),
        _ => String::new(),
    };
    format!("{name}: Bei {now} s Takt kommen sich Züge zu nahe{next}.")
}

fn of_line(doc: &Doc, f: &Finding, w: Make) -> Words {
    let name = line(doc, f.id);
    match f.kind {
        Kind::NoTrack => w(
            "ubahn_ohne_strecke",
            true,
            format!(
                "{name}: Vor {} fehlt die Strecke.",
                station(doc, f.value as u32)
            ),
            "Die beiden Bahnhöfe verbinden.",
        ),
        Kind::Turn => w(
            "ubahn_kehrt_um",
            true,
            format!(
                "{name} müsste in {} umkehren.",
                station(doc, f.value as u32)
            ),
            "Die Strecken an verschiedene Enden des Bahnhofs anschließen.",
        ),
        Kind::LongTrain => w(
            "ubahn_zug_zu_lang",
            true,
            format!(
                "{name}: Der Zug ist mit {} m länger als ein Bahnsteig.",
                n(f.value, 0)
            ),
            "Weniger Wagen oder längere Bahnhöfe.",
        ),
        Kind::Headway => w("ubahn_takt", true, headway(doc, f), "Größeren Takt wählen."),
        Kind::Switch => w(
            "ubahn_gleiswechsel",
            false,
            format!(
                "{name}: Vor dem Endbahnhof ist der Bogen zu eng zum Gleiswechsel ({} m).",
                n(f.value, 0)
            ),
            "Vor dem Endbahnhof mindestens 48 m gerade oder mit 100 m Bogen führen.",
        ),
        _ => w(
            "ubahn_ein_halt",
            false,
            format!("{name} hat weniger als zwei Halte."),
            "Zweiten Bahnhof setzen und verbinden.",
        ),
    }
}
