//! Why big bunches form ([`super::crowd_metrics`]): what the people in the biggest bunch of
//! a sample are doing, tallied over all samples with a bunch of at least [`BIG`].

use std::collections::HashMap;

use super::crowd::{Crowd, State};

/// Bunches this big or bigger are explained.
pub const BIG: usize = 10;

fn doing(c: &Crowd, i: usize) -> String {
    let l = c.walkers[i].follow.map_or(i, |(l, _)| l);
    let w = &c.walkers[l];
    if let Some(v) = &w.visit {
        format!("visit {:?} {:?}", c.places.list[v.place].kind, v.stage)
    } else if let Some(s) = &w.stop {
        format!("stop {:?}", s.kind)
    } else if w.state == State::Wait {
        "wait at light".into()
    } else if w.state == State::Cross {
        "crossing".into()
    } else if c.walkers[i].hit.holds() {
        "hit".into()
    } else if super::crowd_trip::heading(c, l) {
        "walk (errand)".into()
    } else if w.resident.is_some() {
        "walk (resident)".into()
    } else {
        "walk".into()
    }
}

/// Tallies what the members of a bunch do, and the nearest place kind to its centre.
pub fn explain(c: &Crowd, members: &[usize], at: &[[f32; 2]], why: &mut HashMap<String, usize>) {
    if members.len() < BIG {
        return;
    }
    for &i in members {
        *why.entry(doing(c, i)).or_default() += 1;
    }
    let n = members.len() as f32;
    let mid = members.iter().fold([0.0f32; 2], |a, &i| {
        [a[0] + at[i][0] / n, a[1] + at[i][1] / n]
    });
    let near = c
        .places
        .list
        .iter()
        .map(|p| ((p.spot[0] - mid[0]).hypot(p.spot[1] - mid[1]), p.kind))
        .min_by(|a, b| a.0.total_cmp(&b.0));
    let key = match near {
        Some((d, k)) if d < 6.0 => format!("centre near {k:?}"),
        _ => "centre away from places".into(),
    };
    *why.entry(key).or_default() += 1;
    *why.entry("bunches".into()).or_default() += 1;
}
