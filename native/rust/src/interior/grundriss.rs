//! Floor plan of one apartment from its cut ([`Zuschnitt`]). Local frame: x across
//! the front, the entrance door in the front wall at z = 0, the window wall at
//! z = depth, facing the street like the real facade. The plan may be larger than the
//! real unit (the game places it at the real door and hides the building around it).

use super::ausblick::HINTEN;
use super::layout::{Block, CEILING, FLOOR, GLASS, PARTITION, SLAB, WALL};
use super::masse::{MASSE, Masse};
use super::wandfenster::{self, Platz};
use super::wohnung::{Stil, Zuschnitt};

pub const MOEBEL: i64 = 6;
pub const KUECHE: i64 = 7;

pub const T: f64 = 0.2;
pub(super) const P: f64 = 0.1;
/// Most distance between two ceiling lights.
const LICHT_ABSTAND: f64 = 5.5;

#[derive(Clone, Debug)]
pub struct Raum {
    pub name: &'static str,
    /// x0, z0, x1, z1
    pub rect: [f64; 4],
    /// Storey of the room (houses; 0 in an apartment).
    pub ebene: usize,
}

/// A doorway inside the home, for its frame and door leaf (always in a wall along x).
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Oeffnung {
    /// Middle of the opening on the floor (x, y, z).
    pub pos: [f64; 3],
    pub breite: f64,
    /// Thickness of the wall.
    pub wand: f64,
}

#[derive(Default, Debug)]
pub struct Grundriss {
    pub blocks: Vec<Block>,
    pub lights: Vec<[f64; 3]>,
    pub raeume: Vec<Raum>,
    pub oeffnungen: Vec<Oeffnung>,
    /// Windows in the outer walls.
    pub fenster: Vec<Platz>,
    pub breite: f64,
    pub tiefe: f64,
    pub hoehe: f64,
    /// Centre of the entrance door (x; z = 0).
    pub tuer_x: f64,
    /// Height of the level being built (houses stack several).
    pub oy: f64,
    pub etagen: usize,
    pub m: Masse,
}

impl Grundriss {
    pub(super) fn b(&mut self, min: [f64; 3], max: [f64; 3], role: i64) {
        if max[0] - min[0] > 0.01 && max[1] - min[1] > 0.01 && max[2] - min[2] > 0.01 {
            self.blocks.push(Block { min, max, role });
        }
    }

    pub(super) fn y0(&self) -> f64 {
        self.oy + SLAB
    }

    pub(super) fn y1(&self) -> f64 {
        self.oy + self.hoehe - 0.1
    }

    /// Top of the walls: under a further level they reach its floor.
    pub(super) fn oben(&self) -> f64 {
        let weiter = self.oy + self.hoehe * 1.5 < self.hoehe * self.etagen as f64;
        self.y1() + if weiter { 0.1 } else { 0.0 }
    }

    /// Wall along x at depth z from x0 to x1 with doorways [(centre, width)].
    pub(super) fn wand_x(
        &mut self,
        z: f64,
        x0: f64,
        x1: f64,
        t: f64,
        tueren: &[(f64, f64)],
        role: i64,
    ) {
        let (y0, y1) = (self.y0(), self.oben());
        let mut at = x0;
        let mut sorted = tueren.to_vec();
        sorted.sort_by(|a, b| a.0.total_cmp(&b.0));
        for (c, w) in sorted {
            let (l, r) = (c - w * 0.5, c + w * 0.5);
            self.b([at, y0, z - t * 0.5], [l, y1, z + t * 0.5], role);
            self.b(
                [l, y0 + self.m.tuer_h, z - t * 0.5],
                [r, y1, z + t * 0.5],
                role,
            );
            if role == PARTITION {
                self.oeffnungen.push(Oeffnung {
                    pos: [c, y0, z],
                    breite: w,
                    wand: t,
                });
            }
            at = r;
        }
        self.b([at, y0, z - t * 0.5], [x1, y1, z + t * 0.5], role);
    }

    /// Wall along z at x from z0 to z1 (no doorways).
    pub(super) fn wand_z(&mut self, x: f64, z0: f64, z1: f64, t: f64, role: i64) {
        let (y0, y1) = (self.y0(), self.oben());
        self.b([x - t * 0.5, y0, z0], [x + t * 0.5, y1, z1], role);
    }

    pub(super) fn moebel(&mut self, x: f64, z: f64, sx: f64, sz: f64, h: f64, role: i64) {
        let y = self.y0();
        self.b(
            [x - sx * 0.5, y, z - sz * 0.5],
            [x + sx * 0.5, y + h, z + sz * 0.5],
            role,
        );
    }

    /// Room [name] over [rect] on the current level, with ceiling lights about every
    /// [`LICHT_ABSTAND`] metres so big rooms are lit to their corners.
    pub(super) fn raum(&mut self, name: &'static str, rect: [f64; 4]) {
        let (w, d) = (rect[2] - rect[0], rect[3] - rect[1]);
        let (nx, nz) = (
            (w / LICHT_ABSTAND).ceil().max(1.0),
            (d / LICHT_ABSTAND).ceil().max(1.0),
        );
        for i in 0..nx as usize {
            for k in 0..nz as usize {
                self.lights.push([
                    rect[0] + w * (i as f64 + 0.5) / nx,
                    self.oy + self.hoehe - 0.5,
                    rect[1] + d * (k as f64 + 0.5) / nz,
                ]);
            }
        }
        let ebene = (self.oy / self.hoehe.max(0.1)).round() as usize;
        self.raeume.push(Raum { name, rect, ebene });
    }
}

/// Window wall at z = depth for buildings without panes on the facade: windows per room span,
/// by style.
fn fensterwand(g: &mut Grundriss, stil: Stil, spans: &[[f64; 2]]) {
    let (y0, y1) = (g.y0(), g.y1());
    let z0 = g.tiefe - T;
    let z1 = g.tiefe;
    let (bruestung, sturz, breit, abstand): (f64, f64, f64, f64) = match stil {
        Stil::Kammer => (1.1, 2.4, 1.2, 2.8),
        Stil::Platte => (0.9, 2.7, 2.2, 3.2),
        Stil::Altbau => (0.8, 3.2, 1.3, 2.3),
        Stil::Haus => (0.7, 2.7, 1.9, 3.0),
        Stil::Glas => (0.05, y1 - 0.15 - y0, 99.0, 0.0),
    };
    let (sill, head) = (y0 + bruestung, (y0 + sturz).min(y1));
    for span in spans {
        let [a, c] = *span;
        let len = c - a;
        let mut openings = Vec::new();
        if stil == Stil::Glas {
            openings.push((a + 0.1, c - 0.1));
        } else {
            let n = ((len / abstand).floor() as i64).max(1);
            let w = breit.min(len - 0.4);
            for i in 0..n {
                let m = a + len * (i as f64 + 0.5) / n as f64;
                openings.push((m - w * 0.5, m + w * 0.5));
            }
        }
        let mut at = a;
        for (l, r) in openings {
            g.b([at, y0, z0], [l, y1, z1], WALL);
            g.b([l, y0, z0], [r, sill, z1], WALL);
            g.b([l, sill, z0], [r, head, z1], GLASS);
            g.b([l, head, z0], [r, y1, z1], WALL);
            g.fenster.push(Platz::glatt(HINTEN, [l, r], [sill, head]));
            at = r;
        }
        g.b([at, y0, z0], [c, y1, z1], WALL);
    }
}

/// The plan of cut [z], at least [min_b] wide and [min_t] deep.
pub fn plan(z: &Zuschnitt, min_b: f64, min_t: f64) -> Grundriss {
    plan_mit(z, min_b, min_t, &MASSE)
}

/// [`plan`] with the sizes [m].
pub fn plan_mit(z: &Zuschnitt, min_b: f64, min_t: f64, m: &Masse) -> Grundriss {
    if z.etagen > 1 {
        return super::haus::plan(z, min_b, min_t, m);
    }
    let w = (z.breite * m.raum).max(min_b).min(40.0);
    let d = (z.tiefe * m.raum).max(min_t).min(40.0);
    let mut g = Grundriss {
        breite: w,
        tiefe: d,
        hoehe: m.hoehe(z.stil),
        etagen: 1,
        m: *m,
        ..Grundriss::default()
    };
    let half = m.tuer * 0.5 + T + 0.6;
    g.tuer_x = (w * z.tuer).clamp(half, w - half);
    g.b([0.0, 0.0, 0.0], [w, SLAB, d], FLOOR);
    g.b([0.0, g.hoehe - 0.1, 0.0], [w, g.hoehe, d], CEILING);
    let tx = g.tuer_x;
    if z.ausblick.is_none() {
        g.wand_x(T * 0.5, 0.0, w, T, &[(tx, m.tuer)], WALL);
        g.wand_z(T * 0.5, T, d - T, T, WALL);
        g.wand_z(w - T * 0.5, T, d - T, T, WALL);
    }
    let spans = if z.zimmer <= 1 {
        einraum(&mut g, z)
    } else {
        mehrraum(&mut g, z)
    };
    match z.ausblick {
        Some(a) => {
            let tuer = [tx - m.tuer * 0.5, tx + m.tuer * 0.5];
            wandfenster::waende(&mut g, a.fenster(0), Some(tuer), &[]);
        }
        None => fensterwand(&mut g, z.stil, &spans),
    }
    g
}

/// One room: bath box in a front corner, kitchen along a side wall. Returns the stretches of
/// the back wall between the inner walls, as [`mehrraum`].
fn einraum(g: &mut Grundriss, z: &Zuschnitt) -> Vec<[f64; 2]> {
    let (w, d) = (g.breite, g.tiefe);
    let links = g.tuer_x >= w * 0.5;
    let neben = g.m.tuer * 0.5 + 0.3;
    let frei = if links {
        g.tuer_x - neben - T
    } else {
        w - T - g.tuer_x - neben
    };
    let (bw, bd) = (frei.min(2.2 * g.m.raum), 2.3 * g.m.raum);
    let (b0, b1) = if links {
        (T, T + bw)
    } else {
        (w - T - bw, w - T)
    };
    g.wand_z(if links { b1 } else { b0 }, T, T + bd, P, PARTITION);
    g.wand_x(
        T + bd,
        b0,
        b1,
        P,
        &[((b0 + b1) * 0.5, g.m.badtuer.min(bw - 0.3))],
        PARTITION,
    );
    g.raum("Bad", [b0, T, b1, T + bd]);
    g.moebel(
        (b0 + b1) * 0.5,
        T + 0.45,
        (bw - 0.3).min(1.9),
        0.75,
        0.55,
        KUECHE,
    );
    // Kitchen on the other side wall, behind the entrance zone.
    let kx = if links { w - T - 0.3 } else { T + 0.3 };
    let kz0 = T + 1.6;
    g.moebel(kx, kz0 + 1.2, 0.6, 2.4, 0.9, KUECHE);
    g.raum("Wohnen", [T, T + bd, w - T, d - T]);
    // Bed in the corner by the window on the bath side, sofa facing the window.
    let bed_x = if links { T + 0.85 } else { w - T - 0.85 };
    let schlafen = if z.stil == Stil::Kammer { 0.9 } else { 1.4 };
    g.moebel(bed_x, d - T - 1.1, schlafen, 2.0, 0.5, MOEBEL);
    let sofa_z = (d - T - 2.6).max(T + bd + 1.4);
    g.moebel(
        w * 0.5 + if links { 0.6 } else { -0.6 },
        sofa_z,
        1.8,
        0.8,
        0.45,
        MOEBEL,
    );
    vec![[T, w - T]]
}

/// Front band (bath, kitchen, entrance), a cross hall, rooms along the windows.
fn mehrraum(g: &mut Grundriss, z: &Zuschnitt) -> Vec<[f64; 2]> {
    let (w, d, tx) = (g.breite, g.tiefe, g.tuer_x);
    let m = g.m;
    let front = T + z.vorne * m.vorne;
    let hall = front + m.flur;
    let gang = m.gang;
    let (l0, l1, r0, r1) = (T, tx - gang, tx + gang, w - T);
    let (bad, kueche) = if z.bad_links {
        ((l0, l1), (r0, r1))
    } else {
        ((r0, r1), (l0, l1))
    };
    g.wand_z(l1, T, front, P, PARTITION);
    g.wand_z(r0, T, front, P, PARTITION);
    // The passage is open up to the ceiling and has a lamp of its own.
    g.lights.push([tx, g.hoehe - 0.45, (T + front) * 0.5]);
    let mut hall_doors = Vec::new();
    if bad.1 - bad.0 >= m.band_min {
        hall_doors.push(((bad.0 + bad.1) * 0.5, m.badtuer.min(bad.1 - bad.0 - 0.3)));
        g.raum("Bad", [bad.0, T, bad.1, front]);
        g.moebel(
            bad.0 + (bad.1 - bad.0) * 0.5,
            T + 0.45,
            (bad.1 - bad.0 - 0.3).min(1.7),
            0.75,
            0.55,
            KUECHE,
        );
    }
    if kueche.1 - kueche.0 >= m.band_min {
        let mitte = (kueche.0 + kueche.1) * 0.5;
        hall_doors.push((
            mitte,
            if z.offen {
                kueche.1 - kueche.0 - 0.2
            } else {
                m.innentuer.min(kueche.1 - kueche.0 - 0.3)
            },
        ));
        g.raum("Küche", [kueche.0, T, kueche.1, front]);
        let lang = (kueche.1 - kueche.0 - 0.3).min(m.kueche);
        g.moebel(mitte, T + 0.4, lang, 0.6, 0.9, KUECHE);
    }
    for (a, b) in [(l0, l1), (r0, r1)] {
        let doors: Vec<_> = hall_doors
            .iter()
            .copied()
            .filter(|t| t.0 > a && t.0 < b)
            .collect();
        g.wand_x(front, a, b, P, &doors, PARTITION);
    }
    // Back rooms.
    let inner = w - 2.0 * T;
    let mut at = T;
    let mut spans = Vec::new();
    let wohnen = z
        .teilung
        .iter()
        .cloned()
        .enumerate()
        .max_by(|a, b| a.1.total_cmp(&b.1))
        .map_or(0, |m| m.0);
    let mut doors = Vec::new();
    for (i, share) in z.teilung.iter().enumerate() {
        let end = if i + 1 == z.teilung.len() {
            w - T
        } else {
            at + inner * share
        };
        if i + 1 < z.teilung.len() {
            g.wand_z(end, hall, d - T, P, PARTITION);
        }
        let mid = (at + end) * 0.5;
        let room = [at, hall, end, d - T];
        if i == wohnen {
            let wide = if z.offen { end - at - 0.3 } else { m.durchgang };
            doors.push((mid, wide));
            g.raum("Wohnen", room);
            g.moebel(mid, d - T - 2.4, 2.0, 0.85, 0.45, MOEBEL);
            g.moebel(mid, d - T - 1.3, 1.0, 0.55, 0.4, MOEBEL);
        } else {
            let tuer = at + m.innentuer * 0.5 + 0.25;
            doors.push((tuer, m.innentuer));
            let breit = end - at;
            let name = if doors.len() <= 2 || breit > 3.6 * m.raum {
                "Schlafen"
            } else {
                "Arbeiten"
            };
            g.raum(name, room);
            let bett = if name == "Schlafen" {
                1.6_f64.min(breit - 1.4)
            } else {
                0.9
            };
            g.moebel(end - bett * 0.5 - 0.2, d - T - 1.25, bett, 2.0, 0.5, MOEBEL);
            if name == "Arbeiten" {
                g.moebel(at + 0.8, d - T - 0.4, 1.2, 0.6, 0.75, MOEBEL);
            }
        }
        spans.push([at, end]);
        at = end;
    }
    g.wand_x(hall, T, w - T, P, &doors, PARTITION);
    g.raum("Flur", [T, front, w - T, hall]);
    spans
}

#[cfg(test)]
mod tests {
    use super::super::wohnung::{adresse, zuschnitt};
    use super::*;

    /// Grid flood fill at hip height from inside the entrance: every room is reachable.
    fn reachable(g: &Grundriss) -> bool {
        let step = 0.1;
        let (nx, nz) = ((g.breite / step) as usize, (g.tiefe / step) as usize);
        let y = SLAB + 0.6;
        let blocked = |x: f64, z: f64| {
            g.blocks.iter().any(|b| {
                b.role != FLOOR
                    && b.role != CEILING
                    && x > b.min[0] - 0.25
                    && x < b.max[0] + 0.25
                    && z > b.min[2] - 0.25
                    && z < b.max[2] + 0.25
                    && y > b.min[1]
                    && y < b.max[1]
            })
        };
        let mut seen = vec![false; nx * nz];
        let start = ((g.tuer_x / step) as usize, (0.6 / step) as usize);
        let mut todo = vec![start];
        while let Some((i, k)) = todo.pop() {
            if i >= nx || k >= nz || seen[k * nx + i] || blocked(i as f64 * step, k as f64 * step) {
                continue;
            }
            seen[k * nx + i] = true;
            todo.extend([
                (i + 1, k),
                (i.wrapping_sub(1), k),
                (i, k + 1),
                (i, k.wrapping_sub(1)),
            ]);
        }
        g.raeume.iter().all(|r| {
            // Some free cell of the room is reached.
            let mut hit = false;
            let mut x = r.rect[0] + 0.3;
            while x < r.rect[2] - 0.3 && !hit {
                let mut zz = r.rect[1] + 0.3;
                while zz < r.rect[3] - 0.3 && !hit {
                    let (i, k) = ((x / step) as usize, (zz / step) as usize);
                    hit = i < nx && k < nz && seen[k * nx + i];
                    zz += 0.2;
                }
                x += 0.2;
            }
            hit
        })
    }

    #[test]
    fn every_room_of_many_cuts_is_reachable() {
        for gruppe in [
            "slums/h",
            "hochhaeuser/h",
            "altstadt/h",
            "haeuser/h",
            "wolkenkratzer/h",
        ] {
            for nr in 1..25 {
                let a = adresse(&format!("{gruppe}@3,4#5.{nr}")).unwrap();
                let z = zuschnitt(&a);
                for (mb, mt) in [(0.0, 0.0), (z.breite + 3.0, z.tiefe + 2.0)] {
                    let g = plan(&z, mb, mt);
                    assert!(reachable(&g), "{} {nr} {mb}", a.text());
                    assert!(g.blocks.iter().any(|b| b.role == GLASS));
                    assert!(g.raeume.len() >= 2);
                }
            }
        }
    }

    #[test]
    fn inner_doorways_are_listed_and_open() {
        for nr in 1..25 {
            for haus in ["hochhaeuser/h@3,4#5", "haeuser/h@3,4#5"] {
                let z = zuschnitt(&adresse(&format!("{haus}.{nr}")).unwrap());
                let g = plan(&z, 0.0, 0.0);
                assert!(!g.oeffnungen.is_empty(), "{haus}.{nr}");
                for o in &g.oeffnungen {
                    let (x, y, tz) = (o.pos[0], o.pos[1] + 1.0, o.pos[2]);
                    let inside = |b: &Block, x: f64| {
                        x > b.min[0]
                            && x < b.max[0]
                            && y > b.min[1]
                            && y < b.max[1]
                            && tz > b.min[2]
                            && tz < b.max[2]
                    };
                    for at in [x, x - o.breite * 0.5 + 0.02, x + o.breite * 0.5 - 0.02] {
                        assert!(!g.blocks.iter().any(|b| inside(b, at)), "{haus}.{nr} {o:?}");
                    }
                }
            }
        }
    }

    #[test]
    fn entrance_is_open() {
        let z = zuschnitt(&adresse("hochhaeuser/h@0,0#3.1").unwrap());
        let g = plan(&z, 0.0, 0.0);
        let y = SLAB + 1.0;
        assert!(!g.blocks.iter().any(|b| b.role == WALL
            && g.tuer_x > b.min[0]
            && g.tuer_x < b.max[0]
            && 0.1 > b.min[2]
            && 0.1 < b.max[2]
            && y > b.min[1]
            && y < b.max[1]));
    }
}
