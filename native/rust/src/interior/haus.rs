//! Floor plan of a whole house of several storeys. Same frame as an apartment: the front
//! door at z = 0, the back wall at z = depth. Every level has a front band, a middle
//! band with the stairs along a side wall and a back band. Flights alternate sides and
//! directions: the even ones start in the front band and arrive at the back, the odd
//! ones the other way round, so one never stands in the stairwell of the other.

use super::grundriss::{Grundriss, KUECHE, MOEBEL, P, T};
use super::layout::{CEILING, FLOOR, GLASS, PARTITION, SLAB, WALL};
use super::masse::Masse;
use super::wohnung::{Stil, Zuschnitt};

/// Depth of a tread, highest riser.
const AUFTRITT: f64 = 0.27;
const STUFE: f64 = 0.19;
/// Nominal depths of the front and back band.
const VORNE: f64 = 2.4;
const HINTEN: f64 = 3.4;
const GELAENDER: f64 = 1.0;

/// The stairs of one house: risers, run and where the middle band begins and ends.
struct Treppe {
    n: usize,
    rise: f64,
    s0: f64,
    s1: f64,
    /// Width of a flight.
    breit: f64,
}

impl Treppe {
    /// x range of the flight leaving level [lv] (even: left wall, odd: right wall).
    fn seite(&self, lv: usize, w: f64) -> (f64, f64) {
        if lv.is_multiple_of(2) {
            (T, T + self.breit)
        } else {
            (w - T - self.breit, w - T)
        }
    }
}

pub fn plan(z: &Zuschnitt, min_b: f64, min_t: f64, m: &Masse) -> Grundriss {
    let h = m.hoehe(z.stil);
    let (vorne, hinten) = (VORNE * m.raum, HINTEN * m.raum);
    let n = (h / STUFE).ceil() as usize;
    let run = n as f64 * AUFTRITT;
    let w = (z.breite * m.raum).max(min_b).clamp(5.6, 30.0);
    let d = (z.tiefe * m.raum)
        .max(min_t)
        .max(2.0 * T + vorne + run + hinten)
        .min(30.0);
    let s0 = T + vorne.max((d - 2.0 * T - run) * 0.4);
    let t = Treppe {
        n,
        rise: h / n as f64,
        s0,
        s1: s0 + run,
        breit: m.treppe,
    };
    let mut g = Grundriss {
        breite: w,
        tiefe: d,
        hoehe: h,
        etagen: z.etagen,
        m: *m,
        ..Grundriss::default()
    };
    let half = m.tuer * 0.5 + T + 0.3;
    g.tuer_x = (w * z.tuer).clamp(T + m.treppe + half, w - T - m.treppe - half);
    for lv in 0..z.etagen {
        g.oy = lv as f64 * h;
        ebene(&mut g, z, &t, lv);
    }
    g.oy = 0.0;
    g
}

fn ebene(g: &mut Grundriss, z: &Zuschnitt, t: &Treppe, lv: usize) {
    let (w, d, oy, h) = (g.breite, g.tiefe, g.oy, g.hoehe);
    let hoch = lv + 1 < z.etagen;
    if lv == 0 {
        g.b([0.0, 0.0, 0.0], [w, SLAB, d], FLOOR);
    } else {
        let (h0, h1) = t.seite(lv - 1, w);
        g.b([0.0, oy, 0.0], [w, oy + SLAB, t.s0], FLOOR);
        g.b([0.0, oy, t.s1], [w, oy + SLAB, d], FLOOR);
        g.b([0.0, oy, t.s0], [h0, oy + SLAB, t.s1], FLOOR);
        g.b([h1, oy, t.s0], [w, oy + SLAB, t.s1], FLOOR);
        gelaender(g, t, lv, h0, h1);
    }
    if !hoch {
        g.b([0.0, oy + h - 0.1, 0.0], [w, oy + h, d], CEILING);
    }
    g.wand_z(T * 0.5, T, d - T, T, WALL);
    g.wand_z(w - T * 0.5, T, d - T, T, WALL);
    let tuer = (lv == 0).then_some(g.tuer_x);
    fenster(g, z.stil, 0.0, tuer);
    fenster(g, z.stil, d - T, None);
    if hoch {
        lauf(g, t, lv);
    }
    let mx = (T + t.breit, w - T - t.breit);
    g.raum("Flur", [mx.0, t.s0, mx.1, t.s1]);
    if lv == 0 {
        erdgeschoss(g, z, t);
        return;
    }
    // A band is a landing if a flight arrives or leaves there, else it holds two rooms.
    let vorne_frei = !lv.is_multiple_of(2);
    let (vorne, hinten) = if vorne_frei {
        (["Bad", "Arbeiten"], ["Diele", ""])
    } else {
        (["Diele", ""], ["Schlafen", "Kinderzimmer"])
    };
    band(g, [T, T, w - T, t.s0], t.s0, vorne, mx);
    band(g, [T, t.s1, w - T, d - T], t.s1, hinten, mx);
}

/// Ground floor: hall and kitchen at the front, living room at the back.
fn erdgeschoss(g: &mut Grundriss, z: &Zuschnitt, t: &Treppe) {
    let (w, d) = (g.breite, g.tiefe);
    g.raum("Diele & Küche", [T, T, w - T, t.s0]);
    let links = g.tuer_x > w * 0.5;
    let (k0, k1) = if links {
        (T + t.breit + 0.2, g.tuer_x - g.m.tuer)
    } else {
        (g.tuer_x + g.m.tuer, w - T - 0.1)
    };
    if k1 - k0 > 1.2 {
        let lang = (k1 - k0).min(g.m.kueche);
        g.moebel((k0 + k1) * 0.5, T + 0.35, lang, 0.6, 0.9, KUECHE);
    }
    g.raum("Wohnen", [T, t.s1, w - T, d - T]);
    let mid = w * 0.5;
    g.moebel(mid, d - T - 2.2, 2.2, 0.9, 0.45, MOEBEL);
    g.moebel(mid, d - T - 1.1, 1.1, 0.6, 0.4, MOEBEL);
    if z.stil != Stil::Kammer {
        g.moebel(mid, t.s1 + 1.0, 1.6, 0.9, 0.75, MOEBEL);
    }
}

/// Band [r] with its open edge at z = [kante] towards the middle: either one landing
/// ([names][1] empty) or two rooms behind a wall with a door each.
fn band(g: &mut Grundriss, r: [f64; 4], kante: f64, names: [&'static str; 2], mx: (f64, f64)) {
    if names[1].is_empty() {
        g.raum(names[0], r);
        return;
    }
    let mid = (r[0] + r[2]) * 0.5;
    let breit = g.m.innentuer;
    let rand = breit * 0.5 + 0.15;
    let doors = [(mx.0 + rand, breit), (mx.1 - rand, breit)];
    g.wand_x(kante, r[0], r[2], P, &doors, PARTITION);
    g.wand_z(mid, r[1], r[3], P, PARTITION);
    g.raum(names[0], [r[0], r[1], mid, r[3]]);
    g.raum(names[1], [mid, r[1], r[2], r[3]]);
    let fern = if kante <= r[1] + 0.01 { r[3] } else { r[1] };
    let zf = if fern > kante { fern - 1.2 } else { fern + 1.2 };
    for (i, name) in names.iter().enumerate() {
        let x = if i == 0 { r[0] + 1.0 } else { r[2] - 1.0 };
        match *name {
            "Schlafen" => g.moebel(
                x + if i == 0 { 0.2 } else { -0.2 },
                zf,
                1.6,
                2.0,
                0.5,
                MOEBEL,
            ),
            "Kinderzimmer" => g.moebel(x, zf, 0.9, 2.0, 0.5, MOEBEL),
            "Bad" => g.moebel(x, zf, 1.7, 0.75, 0.55, KUECHE),
            _ => g.moebel(x, zf, 1.2, 0.6, 0.75, MOEBEL),
        }
    }
}

/// The flight from level [lv] up to the next: solid steps along one side wall.
fn lauf(g: &mut Grundriss, t: &Treppe, lv: usize) {
    let (x0, x1) = t.seite(lv, g.breite);
    let base = g.oy + SLAB;
    for i in 0..t.n {
        let top = base + (i + 1) as f64 * t.rise;
        let (a, b) = if lv.is_multiple_of(2) {
            (t.s0 + i as f64 * AUFTRITT, t.s0 + (i + 1) as f64 * AUFTRITT)
        } else {
            (t.s1 - (i + 1) as f64 * AUFTRITT, t.s1 - i as f64 * AUFTRITT)
        };
        g.b([x0, base, a], [x1, top, b], FLOOR);
    }
}

/// Railing around the stairwell of the flight arriving on level [lv]: along its inner
/// side and across its lower end; the arrival end stays open.
fn gelaender(g: &mut Grundriss, t: &Treppe, lv: usize, h0: f64, h1: f64) {
    let y0 = g.oy + SLAB;
    let y1 = y0 + GELAENDER;
    let innen = if (lv - 1).is_multiple_of(2) { h1 } else { h0 };
    g.b(
        [innen - P * 0.5, y0, t.s0],
        [innen + P * 0.5, y1, t.s1],
        PARTITION,
    );
    let unten = if (lv - 1).is_multiple_of(2) {
        t.s0
    } else {
        t.s1
    };
    g.b(
        [h0, y0, unten - P * 0.5],
        [h1, y1, unten + P * 0.5],
        PARTITION,
    );
}

/// Outer wall along x at z..z+T with windows per style and the front door if given.
fn fenster(g: &mut Grundriss, stil: Stil, z: f64, tuer: Option<f64>) {
    let (y0, y1) = (g.y0(), g.y1());
    let (bruestung, sturz, breit, abstand): (f64, f64, f64, f64) = match stil {
        Stil::Kammer => (1.1, 2.4, 1.1, 3.0),
        Stil::Altbau => (0.8, 3.0, 1.3, 2.3),
        Stil::Glas => (0.1, 3.0, 2.9, 3.4),
        _ => (0.8, 2.6, 1.6, 2.8),
    };
    let (sill, head) = (y0 + bruestung, (y0 + sturz).min(y1 - 0.1));
    let (a, c) = (T, g.breite - T);
    let k = ((c - a) / abstand).floor().max(1.0) as usize;
    let mut cuts: Vec<(f64, f64, bool)> = (0..k)
        .map(|i| {
            let m = a + (c - a) * (i as f64 + 0.5) / k as f64;
            (m - breit * 0.5, m + breit * 0.5, false)
        })
        .collect();
    if let Some(tx) = tuer {
        let (l, r) = (tx - g.m.tuer * 0.5, tx + g.m.tuer * 0.5);
        cuts.retain(|c| c.1 < l - 0.3 || c.0 > r + 0.3);
        cuts.push((l, r, true));
        cuts.sort_by(|p, q| p.0.total_cmp(&q.0));
    }
    let mut at = a;
    for (l, r, door) in cuts {
        g.b([at, y0, z], [l, y1, z + T], WALL);
        if door {
            g.b([l, y0 + g.m.tuer_h, z], [r, y1, z + T], WALL);
        } else {
            g.b([l, y0, z], [r, sill, z + T], WALL);
            g.b([l, sill, z], [r, head, z + T], GLASS);
            g.b([l, head, z], [r, y1, z + T], WALL);
        }
        at = r;
    }
    g.b([at, y0, z], [c, y1, z + T], WALL);
}

#[cfg(test)]
mod tests {
    use super::super::masse::MASSE;
    use super::super::wohnung::{adresse, zuschnitt};
    use super::*;

    #[test]
    fn stairs_reach_every_level() {
        for text in ["altstadt/h@1,2#0.2", "haeuser/h@5,5#0.3", "slums/h@0,9#0.2"] {
            let z = zuschnitt(&adresse(text).unwrap());
            assert!(z.ganz && z.etagen >= 2, "{text}");
            let g = plan(&z, 6.5, 11.5, &MASSE);
            assert!(g.breite >= 6.5 && g.tiefe >= 11.5);
            for lv in 1..z.etagen {
                let floor = lv as f64 * g.hoehe + SLAB;
                let top = g
                    .blocks
                    .iter()
                    .filter(|b| b.role == FLOOR && b.max[1] < floor + 0.01)
                    .map(|b| b.max[1])
                    .fold(0.0, f64::max);
                assert!((top - floor).abs() < 1e-6, "{text} level {lv}");
                let glass = g.blocks.iter().any(|b| {
                    b.role == GLASS && b.min[1] > floor - SLAB && b.max[1] < floor + g.hoehe
                });
                assert!(glass, "{text} windows on level {lv}");
            }
            assert!(g.raeume.len() >= 3 * z.etagen);
            assert_eq!(g.etagen, z.etagen);
        }
    }

    #[test]
    fn houses_have_names_prices_and_owners() {
        let a = adresse("altstadt/h@1,2#0.3").unwrap();
        let z = zuschnitt(&a);
        assert!(z.name().ends_with("Stadthaus"));
        assert!(super::super::wohnung::preis(&a) > 0);
        assert!(adresse("altstadt/h@1,2#0.7").is_none());
        let hut = zuschnitt(&adresse("slums/h@1,2#0.1").unwrap());
        assert!(hut.ganz && hut.etagen == 1 && hut.name().contains("Hütte"));
    }
}
