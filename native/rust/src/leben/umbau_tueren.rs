//! Doors in own walls get the width of today's inner doors when a furnishing is converted
//! ([`super::umbau`]): the segment grows into the full wall it continues.

use super::einrichtung::WandSegment;

/// Length of a wall segment with a single door: opening of 1.4 m and its frame (m).
pub const TUER_SEGMENT: f64 = 1.5;
/// Shortest full wall that may be left over (m), the limit for building one.
const REST: f64 = 0.45;
const EPS: f64 = 0.011;

fn quer(w: &WandSegment) -> bool {
    (w.x1 - w.x0).abs() >= (w.z1 - w.z0).abs()
}

/// Ends along the wall `[low, high]` and its line.
fn spanne(w: &WandSegment) -> ([f64; 2], f64) {
    if quer(w) {
        ([w.x0.min(w.x1), w.x0.max(w.x1)], w.z0)
    } else {
        ([w.z0.min(w.z1), w.z0.max(w.z1)], w.x0)
    }
}

/// Moves the low (`ende` 0) or high (1) end of `w` to `v`; the direction stays.
fn setzen(w: &mut WandSegment, ende: usize, v: f64) {
    let v = (v * 100.0).round() / 100.0;
    let (a, b) = if quer(w) {
        (&mut w.x0, &mut w.x1)
    } else {
        (&mut w.z0, &mut w.z1)
    };
    let erster = (*a <= *b) == (ende == 0);
    *(if erster { a } else { b }) = v;
}

/// The full wall that continues door `t` at its `ende`, and how much it can give.
fn nachbar(waende: &[WandSegment], t: usize, ende: usize) -> Option<(usize, f64)> {
    let (s, l) = spanne(&waende[t]);
    waende.iter().enumerate().find_map(|(i, w)| {
        let (n, nl) = spanne(w);
        let passt = i != t
            && w.art == "voll"
            && quer(w) == quer(&waende[t])
            && (nl - l).abs() < EPS
            && (n[1 - ende] - s[ende]).abs() < EPS;
        passt.then_some((i, (n[1] - n[0] - REST).max(0.0)))
    })
}

/// Widens every single door as far as the walls beside it allow.
pub fn verbreitern(waende: &mut [WandSegment]) {
    for t in 0..waende.len() {
        if waende[t].art != "tuer" || waende[t].tuer == "tuer_doppel" {
            continue;
        }
        let (s, _) = spanne(&waende[t]);
        let fehlt = TUER_SEGMENT - (s[1] - s[0]);
        if fehlt < EPS {
            continue;
        }
        let seiten = [nachbar(waende, t, 0), nachbar(waende, t, 1)];
        let kann = seiten.map(|n| n.map_or(0.0, |(_, frei)| frei));
        let links = (fehlt * 0.5).max(fehlt - kann[1]).min(kann[0]);
        let gibt = [links, (fehlt - links).min(kann[1])];
        for ende in 0..2 {
            if let Some((i, _)) = seiten[ende].filter(|_| gibt[ende] >= EPS) {
                let v = s[ende] + if ende == 0 { -gibt[0] } else { gibt[1] };
                setzen(&mut waende[t], ende, v);
                setzen(&mut waende[i], 1 - ende, v);
            }
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn wand(x0: f64, z0: f64, x1: f64, z1: f64, art: &str) -> WandSegment {
        WandSegment {
            uid: format!("w{x0}{z0}"),
            x0,
            z0,
            x1,
            z1,
            art: art.into(),
            tuer: if art == "tuer" {
                "tuer_holz_glatt".into()
            } else {
                String::new()
            },
        }
    }

    #[test]
    fn a_door_grows_into_both_walls() {
        let mut w = [
            wand(-2.0, 1.0, 0.0, 1.0, "voll"),
            wand(1.0, 1.0, 0.0, 1.0, "tuer"),
            wand(1.0, 1.0, 3.0, 1.0, "voll"),
        ];
        verbreitern(&mut w);
        assert_eq!((w[0].x1, w[2].x0), (-0.25, 1.25));
        assert_eq!((w[1].x0, w[1].x1), (1.25, -0.25), "direction kept");
        let once = w.clone();
        verbreitern(&mut w);
        assert_eq!(w, once);
    }

    #[test]
    fn one_side_gives_more_when_the_other_cannot() {
        let mut w = [
            wand(2.0, -1.0, 2.0, 0.0, "tuer"),
            wand(2.0, 0.0, 2.0, 2.0, "voll"),
            wand(2.0, -1.5, 2.0, -1.0, "voll"),
        ];
        verbreitern(&mut w);
        assert_eq!((w[0].z0, w[0].z1), (-1.05, 0.45));
        assert_eq!((w[2].z1, w[1].z0), (-1.05, 0.45));
    }

    #[test]
    fn a_door_between_corners_stays() {
        let mut w = [
            wand(0.0, 0.0, 1.0, 0.0, "tuer"),
            wand(1.0, 0.0, 1.0, 3.0, "voll"),
        ];
        let alt = w.clone();
        verbreitern(&mut w);
        assert_eq!(w, alt);
    }
}
