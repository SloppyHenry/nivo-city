//! The counters of pubs, bars and clubs, where drinks are sold inside the house.

use super::geschaeft::{ARTEN, BAR, CLUB};
use super::geschaeft_ort::{Gebaeude, Ort};
use crate::einkauf;
use crate::hausart;
use crate::sim::crowd_places::Kind;
use crate::sim::nightlife;

/// The counters of the pub, bar or club `g`, in front of its tills.
pub(super) fn theken(i: usize, g: &Gebaeude) -> Vec<Ort> {
    let Some(haus) = nightlife::house(&g.modell) else {
        return Vec::new();
    };
    let art = match nightlife::kind(&g.modell) {
        Kind::Club => CLUB,
        _ => BAR,
    };
    let frame = nightlife::Frame::new(
        [0.0, -1.0],
        [g.ox as f32, g.oz as f32],
        haus.tuer,
        [g.x as f32, g.z as f32],
    );
    let theke = |(p, d): ([f32; 3], [f32; 2])| {
        let (at, out) = (frame.at([p[0], p[2]]), frame.turn(d));
        let (x, z) = (f64::from(at[0]), f64::from(at[1]));
        Ort {
            id: format!("{art}@{}_{}", x.round() as i64, z.round() as i64),
            art: art.to_string(),
            gebaeude: i,
            x,
            z,
            px: x,
            pz: z,
            ox: f64::from(out[0]),
            oz: f64::from(out[1]),
            hoch: f64::from(p[1]),
        }
    };
    nightlife::tills(&g.modell).into_iter().map(theke).collect()
}

/// The counters of a bar or barber in a shop room furnished for it (`einkauf`).
pub(super) fn theken_im_laden(i: usize, g: &Gebaeude) -> Vec<Ort> {
    let bar = hausart::geschaeft(&g.modell)
        .and_then(|h| ARTEN.iter().find(|a| a.id == h.waren))
        .filter(|a| !a.begehbar());
    let (Some(art), Some(raum)) = (bar, einkauf::raum(&g.modell)) else {
        return Vec::new();
    };
    let Some(plan) = einkauf::plan::nach_wahl(&g.modell, Some(art)) else {
        return Vec::new();
    };
    let frame = nightlife::Frame::new(
        [0.0, -1.0],
        [g.ox as f32, g.oz as f32],
        [raum.tuer[0] as f32, raum.tuer[1] as f32],
        [g.x as f32, g.z as f32],
    );
    let theke = |k: &einkauf::plan::Kasse| {
        let at = frame.at([k.kunde[0] as f32, k.kunde[1] as f32]);
        let out = frame.turn(nightlife::looks(k.grad as f32));
        let (x, z) = (f64::from(at[0]), f64::from(at[1]));
        Ort {
            id: format!("{}@{}_{}", art.id, x.round() as i64, z.round() as i64),
            art: art.id.clone(),
            gebaeude: i,
            x,
            z,
            px: x,
            pz: z,
            ox: f64::from(out[0]),
            oz: f64::from(out[1]),
            hoch: plan.boden,
        }
    };
    plan.kassen.iter().map(theke).collect()
}
