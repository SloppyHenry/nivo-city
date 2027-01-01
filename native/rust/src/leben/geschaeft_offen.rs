//! Which houses open as shops beyond the spread of `geschaeft_ort.rs`: all whose business sells
//! goods and that have a room to sell them in.

use std::collections::HashMap;

use super::geschaeft::{ARTEN, Art};
use super::geschaeft_ort::Gebaeude;
use crate::einkauf;
use crate::hausart;

fn abstand(a: &Gebaeude, b: &Gebaeude) -> f64 {
    (a.x - b.x).hypot(a.z - b.z)
}

/// From `kandidaten` (indices into `g`) the one farthest from all `schon`; ties keep the
/// earlier one. With nothing chosen yet the first one.
pub(super) fn weitester(g: &[Gebaeude], kandidaten: &[usize], schon: &[usize]) -> Option<usize> {
    let mut best: Option<(usize, f64)> = None;
    for &k in kandidaten {
        let d = schon
            .iter()
            .map(|&s| abstand(&g[k], &g[s]))
            .fold(f64::INFINITY, f64::min);
        if best.is_none_or(|(_, bd)| d > bd) {
            best = Some((k, d));
        }
    }
    best.map(|(k, _)| k)
}

/// The houses of `rest` without goods of their own, so a borrowed room hides no shop; all of
/// `rest` if there is none.
pub(super) fn lieber_leer(g: &[Gebaeude], rest: &[usize]) -> Vec<usize> {
    let waren = |i: usize| hausart::geschaeft(&g[i].modell).map(|h| h.waren.as_str());
    let leer: Vec<usize> = (rest.iter().copied())
        .filter(|&i| !waren(i).is_some_and(|w| ARTEN.iter().any(|a| a.id == w)))
        .collect();
    if leer.is_empty() { rest.to_vec() } else { leer }
}

/// Every free house of `reihe` with the goods of one of the `arten` and a room for them opens.
pub(super) fn oeffnen(
    g: &[Gebaeude],
    reihe: &[usize],
    arten: &[&Art],
    frei: &mut [bool],
    je_art: &mut [Vec<usize>],
    alle: &mut Vec<usize>,
) {
    let mut platz: HashMap<(&str, &str), bool> = HashMap::new();
    for &i in reihe {
        if !frei[i] || hausart::art(&g[i].modell) == Some(hausart::Art::Wohnhaus) {
            continue;
        }
        let Some(geschaeft) = hausart::geschaeft(&g[i].modell) else {
            continue;
        };
        let Some(k) = arten.iter().position(|a| a.id == geschaeft.waren) else {
            continue;
        };
        let modell = hausart::ohne_ort(&g[i].modell);
        let art = arten[k];
        // Goods ordered at a counter need no room to walk through.
        let offen = !art.begehbar()
            || *platz
                .entry((g[i].modell.as_str(), &art.id))
                .or_insert_with(|| {
                    // A house furnished as another shop keeps its furniture and stays closed.
                    einkauf::raum(modell).is_some_and(|r| {
                        r.plaene.is_empty() || r.plaene.iter().any(|p| p.art == art.id)
                    }) && einkauf::plan::plan(&g[i].modell, art)
                        .is_some_and(|p| !p.faecher.is_empty())
                });
        if offen {
            frei[i] = false;
            je_art[k].push(i);
            alle.push(i);
        }
    }
}

#[cfg(test)]
mod tests {
    use super::super::geschaeft_ort::{Gebaeude, verteilen};

    #[test]
    fn every_shop_with_goods_and_a_room_is_open() {
        let haus = |i: u32| Gebaeude {
            modell: "altstadt/haus_baecker".into(),
            x: f64::from(i) * 30.0,
            z: 0.0,
            ox: 0.0,
            oz: 1.0,
            breite: 1.2,
        };
        let g: Vec<Gebaeude> = (0..60).map(haus).collect();
        let n = verteilen(&g)
            .iter()
            .filter(|o| o.art == "baeckerei")
            .count();
        assert_eq!(n, 60);
    }
}
