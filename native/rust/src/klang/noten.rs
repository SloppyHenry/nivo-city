//! Pieces that play by themselves (`resources/musik/noten.json`), written out by hand from works
//! whose composers died long ago. A voice is a row of `tone:beats`; `c4` is middle C, `f#4` a
//! half tone higher, `bb4` one lower, `c4+e4` sound together, `-` is a rest
//! (`c4:0.5` is half a beat).

use std::sync::LazyLock;

use serde::Deserialize;

/// Share of its written length that a tone sounds.
const GEBUNDEN: f32 = 0.96;

#[derive(Clone, Debug, Deserialize)]
pub struct Stueck {
    pub id: String,
    pub titel: String,
    pub komponist: String,
    pub instrumente: Vec<String>,
    /// Stop of the organ.
    pub register: i64,
    /// Beats per minute.
    pub tempo: f32,
    pub stimmen: Vec<String>,
}

#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Klang {
    pub von: f32,
    pub bis: f32,
    pub note: i32,
}

pub static STUECKE: LazyLock<Vec<Stueck>> = LazyLock::new(|| {
    serde_json::from_str(include_str!("../../../../resources/musik/noten.json"))
        .expect("resources/musik/noten.json is broken")
});

/// Key number (MIDI) of `c4`, `f#4`, `bb3` …
pub fn taste(name: &str) -> Option<i32> {
    let (kopf, oktave) = name.split_at(name.len().checked_sub(1)?);
    let mut zeichen = kopf.chars();
    let stufe = match zeichen.next()? {
        'c' => 0,
        'd' => 2,
        'e' => 4,
        'f' => 5,
        'g' => 7,
        'a' => 9,
        'b' => 11,
        _ => return None,
    };
    let halb = match zeichen.as_str() {
        "" => 0,
        "#" => 1,
        "b" => -1,
        _ => return None,
    };
    Some((oktave.parse::<i32>().ok()? + 1) * 12 + stufe + halb)
}

/// All tones of the piece by their start (s).
pub fn ablauf(s: &Stueck) -> Result<Vec<Klang>, String> {
    let schlag = 60.0 / s.tempo;
    let mut out = Vec::new();
    for stimme in &s.stimmen {
        let mut t = 0f32;
        for wort in stimme.split_whitespace().filter(|w| *w != "|") {
            let (namen, dauer) = wort.split_once(':').ok_or(format!("no length: {wort}"))?;
            let dauer = dauer
                .parse::<f32>()
                .map_err(|_| format!("bad length: {wort}"))?
                * schlag;
            for name in namen.split('+').filter(|n| *n != "-") {
                let note = taste(name).ok_or(format!("no such key: {wort}"))?;
                out.push(Klang {
                    von: t,
                    bis: t + dauer * GEBUNDEN,
                    note,
                });
            }
            t += dauer;
        }
    }
    out.sort_by(|a, b| a.von.total_cmp(&b.von).then(a.note.cmp(&b.note)));
    Ok(out)
}

#[cfg(test)]
mod tests {
    use super::super::ton::{HOECHSTER, TIEFSTER};
    use super::*;

    #[test]
    fn keys_have_their_numbers() {
        assert_eq!(taste("a4"), Some(69));
        assert_eq!(taste("c4"), Some(60));
        assert_eq!(taste("bb3"), Some(58));
        assert_eq!(taste("f#5"), Some(78));
        assert_eq!(taste("h4"), None);
        assert_eq!(taste(""), None);
    }

    #[test]
    fn all_pieces_can_be_played() {
        assert!(STUECKE.len() >= 5);
        for s in STUECKE.iter() {
            let k = ablauf(s).unwrap_or_else(|e| panic!("{}: {e}", s.id));
            assert!(k.len() > 20, "{}", s.id);
            for t in &k {
                assert!((TIEFSTER..=HOECHSTER).contains(&t.note), "{}: {t:?}", s.id);
            }
            assert!(!s.instrumente.is_empty() && (0..3).contains(&s.register));
        }
    }

    #[test]
    fn voices_of_a_piece_end_together() {
        for s in STUECKE.iter() {
            let ende = |v: &String| -> f32 {
                v.split_whitespace()
                    .filter_map(|w| w.split_once(':'))
                    .map(|w| w.1.parse::<f32>().unwrap())
                    .sum()
            };
            let alle: Vec<f32> = s.stimmen.iter().map(ende).collect();
            assert!(
                alle.iter().all(|e| (e - alle[0]).abs() < 0.01),
                "{}: {alle:?}",
                s.id
            );
        }
    }
}
