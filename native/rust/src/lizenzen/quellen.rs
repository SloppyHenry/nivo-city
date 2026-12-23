//! Readers for the hand-kept credit files: the table of `assets/CREDITS.md` and the
//! `[[asset]]` blocks of `assets/audio/CREDITS.toml`.

use std::collections::BTreeMap;

/// Author of our own work in `assets/CREDITS.md`.
pub const EIGEN: &str = "this project";
const SPALTEN: usize = 6;

/// One row of `assets/CREDITS.md`.
#[derive(Clone, Debug, Default, PartialEq)]
pub struct Zeile {
    /// Path patterns below `assets/`.
    pub dateien: Vec<String>,
    pub werk: String,
    pub urheber: String,
    pub lizenz: String,
    /// License text named in backticks next to the license.
    pub lizenz_datei: String,
    pub quelle: String,
    pub aenderungen: String,
}

impl Zeile {
    pub fn eigen(&self) -> bool {
        self.urheber == EIGEN
    }
}

pub type Block = BTreeMap<String, String>;

/// Rows of the first table; broken rows are named in the second list.
pub fn tabelle(md: &str) -> (Vec<Zeile>, Vec<String>) {
    let mut out = Vec::new();
    let mut fehler = Vec::new();
    let rows = md.lines().map(str::trim).filter(|l| l.starts_with('|'));
    for row in rows.skip(2) {
        let inner = row.trim_start_matches('|');
        let inner = inner.strip_suffix('|').unwrap_or(inner);
        let cells: Vec<&str> = inner.split('|').map(str::trim).collect();
        if cells.len() != SPALTEN {
            fehler.push(format!(
                "assets/CREDITS.md: {} statt {SPALTEN} Spalten in „{row}“",
                cells.len()
            ));
            continue;
        }
        let (lizenz, rest) = cells[3].split_once(" (`").unwrap_or((cells[3], ""));
        out.push(Zeile {
            dateien: in_backticks(cells[0]),
            werk: cells[1].replace('`', ""),
            urheber: cells[2].into(),
            lizenz: lizenz.into(),
            lizenz_datei: rest.trim_end_matches("`)").into(),
            quelle: cells[4].replace('`', ""),
            aenderungen: cells[5].into(),
        });
    }
    (out, fehler)
}

fn in_backticks(cell: &str) -> Vec<String> {
    cell.split('`')
        .skip(1)
        .step_by(2)
        .map(str::to_string)
        .collect()
}

/// The `[[asset]]` blocks; only the TOML used there is known: comments, `key = "text"`,
/// `key = true`. Anything else is named in the second list.
pub fn bloecke(toml: &str) -> (Vec<Block>, Vec<String>) {
    let mut out: Vec<Block> = Vec::new();
    let mut fehler = Vec::new();
    for (i, line) in toml.lines().map(str::trim).enumerate() {
        if line.is_empty() || line.starts_with('#') {
            continue;
        }
        if line == "[[asset]]" {
            out.push(Block::new());
            continue;
        }
        let field = line
            .split_once('=')
            .and_then(|(k, v)| Some((k.trim(), wert(v.trim())?)));
        match (field, out.last_mut()) {
            (Some((k, v)), Some(block)) => {
                block.insert(k.into(), v);
            }
            _ => fehler.push(format!(
                "assets/audio/CREDITS.toml, Zeile {}: nicht lesbar: {line}",
                i + 1
            )),
        }
    }
    (out, fehler)
}

fn wert(raw: &str) -> Option<String> {
    let Some(rest) = raw.strip_prefix('"') else {
        let plain = raw.split('#').next()?.trim();
        return matches!(plain, "true" | "false").then(|| plain.to_string());
    };
    let mut out = String::new();
    let mut chars = rest.chars();
    while let Some(c) = chars.next() {
        match c {
            '"' => {
                let tail = chars.as_str().trim();
                return (tail.is_empty() || tail.starts_with('#')).then_some(out);
            }
            '\\' => out.push(chars.next()?),
            _ => out.push(c),
        }
    }
    None
}

/// Path pattern: `*` stays within a folder, `**` crosses folders.
pub fn passt(muster: &str, pfad: &str) -> bool {
    fn ab(m: &[u8], p: &[u8]) -> bool {
        match m {
            [] => p.is_empty(),
            [b'*', b'*', rest @ ..] => (0..=p.len()).any(|i| ab(rest, &p[i..])),
            [b'*', rest @ ..] => (0..=p.len())
                .take_while(|&i| i == 0 || p[i - 1] != b'/')
                .any(|i| ab(rest, &p[i..])),
            [c, rest @ ..] => p.first() == Some(c) && ab(rest, &p[1..]),
        }
    }
    ab(muster.as_bytes(), pfad.as_bytes())
}
