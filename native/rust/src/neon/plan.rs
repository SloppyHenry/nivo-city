//! Neon of the whole city: which house gets which roof tubes, signs, billboards and light pools.
//! Every house decides by its own place, so its neon stays when other houses change.

use super::config::{Config, Level, Motif};
use super::depth::Side;
use super::lettering;
use super::letters::Letters;
use super::shops::{BLANK, Letter};
use super::spots::{Kind, Spot};
use crate::hausart;
use std::collections::HashMap;

type V = [f32; 3];

/// Tube: thickness and gap to the wall (m).
const TUBE: f32 = 0.14;
const TUBE_GAP: f32 = 0.1;
/// Edges this close in height (m) belong to one ring; a ring needs this much length.
const RING_M: f32 = 0.6;
const RING_LONG: f32 = 8.0;
/// Signs: thickness, gap to the wall, sizes (m); band 4:1, blade 1:4, roof 4:1, board 4:3.
const PANEL: f32 = 0.2;
const GAP: f32 = 0.15;
const BAND_HIGH: [f32; 2] = [0.55, 1.1];
const BLADE_WIDE: [f32; 2] = [0.8, 1.7];
/// Longest text down a sign across the wall where a picture fits as well (characters).
const COLUMN_LONG: usize = 9;
const ROOF_HIGH: [f32; 2] = [1.2, 3.5];
const BOARD_WIDE: [f32; 2] = [3.2, 9.0];
/// Width of one shop (m); a longer strip gets several signs.
const SHOP: f32 = 6.5;
/// A billboard needs this much air in front of it (m).
const AIR: f32 = 9.0;
/// Neon area (m²) on the front of a model from which it gets only the smallest share.
const OWN_NEON: f32 = 60.0;
const OWN_SHARE: f32 = 0.35;
/// Light pool on the ground: size along and across the wall (m).
const POOL_DEEP: f32 = 5.0;
/// Share of the signs that swell slowly.
const ALIVE: f32 = 0.18;
const GRID: f32 = 32.0;

/// A box: middle, axes (x reading direction, y up, z thickness) with their lengths.
#[derive(Clone, Copy, Debug)]
pub struct Item {
    pub at: V,
    pub x: V,
    pub y: V,
    pub z: V,
    pub color: usize,
    /// Atlas picture; 0 for tubes and pools.
    pub motif: usize,
    /// 0 = steady, else the phase of a slow swell (0..1].
    pub phase: f32,
}

#[derive(Default)]
pub struct Plan {
    pub tubes: Vec<Item>,
    pub signs: Vec<Item>,
    pub pools: Vec<Item>,
    /// Lettering on the blank panels among the signs.
    pub letters: Vec<Letter>,
}

/// What signs can show: the pictures of the atlas and letters, in the language of the game.
pub struct Pictures {
    pub motifs: Vec<Motif>,
    pub letters: Letters,
    pub english: bool,
}

pub struct Model {
    pub key: String,
    pub spots: Vec<Spot>,
    /// Neon area the model brings along (m²).
    pub lit: f32,
    /// Footprint: lowest and highest x and z.
    pub foot: [f32; 4],
}

pub struct House {
    pub model: usize,
    pub at: V,
    /// Axes of the model in the world.
    pub axes: [V; 3],
    pub area: String,
}

/// Where a house stands: its foot and the axes of the model in the world.
#[derive(Clone, Copy)]
pub struct Frame {
    pub at: V,
    pub axes: [V; 3],
}

impl Frame {
    pub fn world(&self, p: V) -> V {
        let mut out = self.at;
        for (axis, len) in self.axes.iter().zip(p) {
            for k in 0..3 {
                out[k] += axis[k] * len;
            }
        }
        out
    }

    pub fn turn(&self, p: V) -> V {
        let q = self.world(p);
        unit([q[0] - self.at[0], q[1] - self.at[1], q[2] - self.at[2]])
    }
}

impl House {
    fn frame(&self) -> Frame {
        Frame {
            at: self.at,
            axes: self.axes,
        }
    }

    /// Whether ground point (x, z) lies inside the footprint.
    fn covers(&self, foot: [f32; 4], x: f32, z: f32) -> bool {
        let d = [x - self.at[0], z - self.at[2]];
        let u = d[0] * self.axes[0][0] + d[1] * self.axes[0][2];
        let w = d[0] * self.axes[2][0] + d[1] * self.axes[2][2];
        u > foot[0] && u < foot[1] && w > foot[2] && w < foot[3]
    }
}

fn unit(v: V) -> V {
    let l = (v[0] * v[0] + v[1] * v[1] + v[2] * v[2]).sqrt().max(1e-6);
    v.map(|c| c / l)
}

pub fn times(v: V, f: f32) -> V {
    v.map(|c| c * f)
}

fn plus(a: V, b: V) -> V {
    [a[0] + b[0], a[1] + b[1], a[2] + b[2]]
}

/// Dice of one house: the same place always throws the same numbers.
struct Dice(u64);

impl Dice {
    fn at(p: V, seed: u64) -> Self {
        let k = |v: f32| (v * 4.0).round() as i64 as u64;
        Self(seed ^ k(p[0]).wrapping_mul(0x9E37_79B9_7F4A_7C15) ^ k(p[2]).rotate_left(32))
    }

    fn next(&mut self) -> f32 {
        self.0 = self.0.wrapping_add(0x9E37_79B9_7F4A_7C15);
        let mut z = self.0;
        z = (z ^ (z >> 30)).wrapping_mul(0xBF58_476D_1CE4_E5B9);
        z = (z ^ (z >> 27)).wrapping_mul(0x94D0_49BB_1331_11EB);
        ((z ^ (z >> 31)) >> 40) as f32 / (1u64 << 24) as f32
    }

    fn pick(&mut self, n: usize) -> usize {
        ((self.next() * n as f32) as usize).min(n.saturating_sub(1))
    }

    /// How many pieces a chance gives; above 1 there is one for sure and maybe more.
    fn count(&mut self, chance: f32) -> usize {
        (chance + self.next()).max(0.0) as usize
    }

    fn phase(&mut self) -> f32 {
        let on = self.next() < ALIVE;
        let p = 0.05 + 0.95 * self.next();
        if on { p } else { 0.0 }
    }
}

struct Town<'a> {
    models: &'a [Model],
    houses: &'a [House],
    grid: HashMap<(i32, i32), Vec<usize>>,
}

impl Town<'_> {
    /// No other house within [`AIR`] m of `p` along `n`.
    fn open(&self, me: usize, p: V, n: V) -> bool {
        [1.0, 3.0, 6.0, AIR].iter().all(|d| {
            let q = plus(p, times(n, *d));
            let c = ((q[0] / GRID).floor() as i32, (q[2] / GRID).floor() as i32);
            (-2..=2).all(|dx| {
                (-2..=2).all(|dz| {
                    self.grid.get(&(c.0 + dx, c.1 + dz)).is_none_or(|l| {
                        l.iter().all(|i| {
                            let h = &self.houses[*i];
                            *i == me || !h.covers(self.models[h.model].foot, q[0], q[2])
                        })
                    })
                })
            })
        })
    }
}

pub fn plan(cfg: &Config, pictures: &Pictures, models: &[Model], houses: &[House]) -> Plan {
    let mut town = Town {
        models,
        houses,
        grid: HashMap::new(),
    };
    for (i, h) in houses.iter().enumerate() {
        let cell = (
            (h.at[0] / GRID).floor() as i32,
            (h.at[2] / GRID).floor() as i32,
        );
        town.grid.entry(cell).or_default().push(i);
    }
    let mut out = Plan::default();
    for i in 0..houses.len() {
        one(cfg, pictures, &town, i, &mut out);
    }
    out
}

/// A picture, or the blank panel with a text.
type Content = (usize, Option<&'static str>);

/// A house while it is being dressed.
struct Work<'a> {
    house: &'a House,
    model: &'a Model,
    dice: Dice,
    main: usize,
    accent: usize,
    /// What the signs of the house show already.
    shown: Vec<Content>,
}

impl Work<'_> {
    /// Point on the wall of `side`, and the wall's directions along and outward.
    fn wall(&self, side: Side, q: V) -> (V, V, V) {
        let at = self.house.frame().world(side.solid(q));
        let along = self.house.frame().turn(side.solid([1.0, 0.0, 0.0]));
        let out = self.house.frame().turn(side.solid([0.0, 0.0, 1.0]));
        (at, along, out)
    }

    fn motif(&mut self, motifs: &[Motif], kind: &str) -> Option<usize> {
        let fit: Vec<usize> = (0..motifs.len())
            .filter(|i| motifs[*i].kind == kind && motifs[*i].fits(&self.model.key))
            .collect();
        (!fit.is_empty()).then(|| fit[self.dice.pick(fit.len())])
    }

    /// What the next sign on a special building shows; nothing twice while there is a choice.
    fn content(&mut self, p: &Pictures, upright: bool) -> Option<Content> {
        let fit = hausart::schilder(&self.model.key)?;
        // Pictures with words come as `<name>_de` and `<name>_en`.
        let tongue = if p.english { "en" } else { "de" };
        let at = |name: &str| p.motifs.iter().position(|m| m.name == name);
        let find = |name: &str| at(name).or_else(|| at(&format!("{name}_{tongue}")));
        let names = if upright { &fit.seitlich } else { &fit.vorne };
        let mut all: Vec<Content> = (names.iter().filter_map(|n| find(n)))
            .map(|m| (m, None))
            .collect();
        let most = if upright && !all.is_empty() {
            COLUMN_LONG
        } else {
            usize::MAX
        };
        if let Some(blank) = find(BLANK) {
            let texts = (fit.texte.iter()).map(|t| if p.english { &t.en } else { &t.de });
            all.extend(
                texts
                    .filter(|t| t.chars().count() <= most)
                    .map(|t| (blank, Some(t.as_str()))),
            );
        }
        let new: Vec<Content> = (all.iter().copied())
            .filter(|c| !self.shown.contains(c))
            .collect();
        let from = if new.is_empty() { all } else { new };
        if from.is_empty() {
            return None;
        }
        let content = from[self.dice.pick(from.len())];
        self.shown.push(content);
        Some(content)
    }

    /// Flat sign on a wall that reads from outside: middle `q`, width and height.
    fn flat(&self, side: Side, q: V, size: [f32; 2], color: usize, motif: usize) -> Item {
        let (at, _, out) = self.wall(side, q);
        let right = [out[2], 0.0, -out[0]];
        Item {
            at,
            x: times(right, size[0]),
            y: [0.0, size[1], 0.0],
            z: times(out, PANEL),
            color,
            motif,
            phase: 0.0,
        }
    }
}

fn one(cfg: &Config, pictures: &Pictures, town: &Town, i: usize, out: &mut Plan) {
    let house = &town.houses[i];
    let model = &town.models[house.model];
    let level = cfg.level(&model.key);
    let (factor, colors) = cfg.quarter(&house.area);
    if colors.is_empty() || factor <= 0.0 {
        return;
    }
    let share = factor * (1.0 - model.lit / OWN_NEON).clamp(OWN_SHARE, 1.0);
    let mut dice = Dice::at(house.at, 0x4E45_4F4E);
    let main = dice.pick(colors.len());
    let accent = (main + 1 + dice.pick(colors.len().saturating_sub(1).max(1))) % colors.len();
    let mut w = Work {
        house,
        model,
        dice,
        main: colors[main],
        accent: colors[accent],
        shown: Vec::new(),
    };
    tubes(&mut w, &level, share, out);
    signs(&mut w, &level, share, pictures, out);
    boards(&mut w, &level, share, &pictures.motifs, town, i, out);
}

/// Rings along the roof edges and upright tubes at the corners of the front.
fn tubes(w: &mut Work, level: &Level, share: f32, out: &mut Plan) {
    let want = w.dice.next() < level.edge * share;
    let upright = w.dice.next() < level.corner * share;
    let spots = &w.model.spots;
    let mut rings: Vec<(f32, f32)> = Vec::new();
    for e in spots.iter().filter(|s| s.kind == Kind::Edge) {
        let long = e.u[1] - e.u[0];
        match rings.iter_mut().find(|r| (r.0 - e.y[0]).abs() < RING_M) {
            Some(r) => r.1 += long,
            None => rings.push((e.y[0], long)),
        }
    }
    rings.retain(|r| r.1 >= RING_LONG);
    rings.sort_by(|a, b| b.0.total_cmp(&a.0));
    // The highest edge shapes the skyline, the lowest is the one seen from the street.
    if rings.len() > 2 {
        let low = rings.remove(rings.len() - 1);
        rings.insert(1, low);
    }
    rings.truncate(level.rings.max(1.0) as usize);
    if want {
        for (n, ring) in rings.iter().enumerate() {
            let color = if n % 2 == 0 { w.main } else { w.accent };
            for e in spots.iter().filter(|s| s.kind == Kind::Edge) {
                if (e.y[0] - ring.0).abs() < RING_M {
                    let mid = [(e.u[0] + e.u[1]) * 0.5, e.y[0], e.out + TUBE_GAP];
                    let (at, along, face) = w.wall(e.side, mid);
                    out.tubes.push(Item {
                        at,
                        x: times(along, e.u[1] - e.u[0] + 2.0 * TUBE_GAP),
                        y: [0.0, TUBE, 0.0],
                        z: times(face, TUBE),
                        color,
                        motif: 0,
                        phase: 0.0,
                    });
                }
            }
        }
    }
    let strip = w.dice.next() < level.strip * share;
    for s in of(w.model, Kind::Band).iter().filter(|_| strip) {
        let mid = [(s.u[0] + s.u[1]) * 0.5, s.y[0], s.out + TUBE_GAP];
        let (at, along, face) = w.wall(s.side, mid);
        out.tubes.push(Item {
            at,
            x: times(along, s.u[1] - s.u[0]),
            y: [0.0, TUBE, 0.0],
            z: times(face, TUBE),
            color: w.accent,
            motif: 0,
            phase: 0.0,
        });
    }
    let top = rings.first().map_or(0.0, |r| r.0);
    for c in spots.iter().filter(|s| {
        upright && s.kind == Kind::Corner && s.side == Side::Front && (s.y[1] - top).abs() < RING_M
    }) {
        let mid = [c.u[0], (c.y[0] + c.y[1]) * 0.5, c.out + TUBE_GAP];
        let (at, along, face) = w.wall(c.side, mid);
        out.tubes.push(Item {
            at,
            x: [0.0, c.y[1] - c.y[0], 0.0],
            y: times(along, TUBE),
            z: times(face, TUBE),
            color: w.main,
            motif: 0,
            phase: 0.0,
        });
    }
}

/// Upright signs in front of the house, signs above the ground floor, each with a light pool.
fn signs(w: &mut Work, level: &Level, share: f32, pictures: &Pictures, out: &mut Plan) {
    let count = [
        w.dice.count(level.blade * share),
        w.dice.count(level.band * share),
    ];
    let mut blades = of(w.model, Kind::Blade);
    for n in 0..count[0].min(blades.len()) {
        let s = blades.swap_remove(w.dice.pick(blades.len()));
        if let Some((motif, text)) = w.content(pictures, true) {
            let color = if n % 2 == 0 { w.accent } else { w.main };
            blade(w, &s, motif, color, out);
            write(pictures, text, true, out);
        }
    }
    // A long strip holds several shops.
    let mut shops: Vec<Spot> = Vec::new();
    for s in of(w.model, Kind::Band) {
        let long = s.u[1] - s.u[0];
        let parts = (long / SHOP).floor().max(1.0);
        shops.extend((0..parts as usize).map(|k| Spot {
            u: [k as f32, k as f32 + 1.0].map(|f| s.u[0] + long / parts * f),
            ..s
        }));
    }
    for n in 0..count[1].min(shops.len()) {
        let s = shops.swap_remove(w.dice.pick(shops.len()));
        if let Some((motif, text)) = w.content(pictures, false) {
            let color = if n % 2 == 0 { w.main } else { w.accent };
            band(w, &s, motif, color, out);
            write(pictures, text, false, out);
        }
    }
}

/// Puts `text` on the sign hung last.
fn write(pictures: &Pictures, text: Option<&str>, upright: bool, out: &mut Plan) {
    if let (Some(text), Some(sign)) = (text, out.signs.last()) {
        let letters = lettering::write(&pictures.letters, sign, upright, text);
        out.letters.extend(letters);
    }
}

/// Panel across the wall: its text faces along the wall, both ways.
fn blade(w: &mut Work, s: &Spot, motif: usize, color: usize, out: &mut Plan) {
    let wide = ((s.y[1] - s.y[0]) / 4.0).clamp(BLADE_WIDE[0], BLADE_WIDE[1]);
    let mid = [
        (s.u[0] + s.u[1]) * 0.5,
        s.y[0] + wide * 2.0,
        s.out + GAP + wide * 0.5,
    ];
    let (at, along, face) = w.wall(s.side, mid);
    out.signs.push(Item {
        at,
        x: times([along[2], 0.0, -along[0]], wide),
        y: [0.0, wide * 4.0, 0.0],
        z: times(along, PANEL),
        color,
        motif,
        phase: w.dice.phase(),
    });
    out.pools
        .push(pool(w, [mid[0], 0.0, s.out], 4.0, face, color));
}

fn band(w: &mut Work, s: &Spot, motif: usize, color: usize, out: &mut Plan) {
    let high = ((s.u[1] - s.u[0]) * 0.9 / 4.0)
        .min((s.y[1] - s.y[0]) * 0.92)
        .clamp(BAND_HIGH[0], BAND_HIGH[1]);
    let mid = [
        (s.u[0] + s.u[1]) * 0.5,
        (s.y[0] + s.y[1]) * 0.5,
        s.out + GAP,
    ];
    let mut sign = w.flat(s.side, mid, [high * 4.0, high], color, motif);
    sign.phase = w.dice.phase();
    out.signs.push(sign);
    let (_, _, face) = w.wall(s.side, mid);
    out.pools
        .push(pool(w, [mid[0], 0.0, s.out], high * 5.0, face, color));
}

/// Billboard on the largest blank wall with air in front of it, letters on the roof.
fn boards(
    w: &mut Work,
    level: &Level,
    share: f32,
    motifs: &[Motif],
    town: &Town,
    me: usize,
    out: &mut Plan,
) {
    let (board, roof) = (
        w.dice.next() < level.board * share,
        w.dice.next() < level.roof * share,
    );
    if board {
        let mut walls = of(w.model, Kind::Wall);
        let size = |s: &Spot| (s.u[1] - s.u[0]).min((s.y[1] - s.y[0]) * 4.0 / 3.0);
        walls.sort_by(|a, b| size(b).total_cmp(&size(a)));
        for s in walls {
            let wide = (size(&s) * 0.9).min(BOARD_WIDE[1]);
            let mid = [
                (s.u[0] + s.u[1]) * 0.5,
                (s.y[0] + s.y[1]) * 0.5,
                s.out + GAP,
            ];
            let (at, _, face) = w.wall(s.side, mid);
            if wide < BOARD_WIDE[0] || !town.open(me, at, face) {
                continue;
            }
            if let Some(motif) = w.motif(motifs, "board") {
                out.signs
                    .push(w.flat(s.side, mid, [wide, wide * 0.75], w.accent, motif));
            }
            break;
        }
    }
    let top = of(w.model, Kind::Edge)
        .into_iter()
        .filter(|s| s.side == Side::Front)
        .max_by(|a, b| a.y[0].total_cmp(&b.y[0]));
    if roof && let Some(s) = top {
        let high = ((s.u[1] - s.u[0]) * 0.8 / 4.0).min(ROOF_HIGH[1]);
        if high >= ROOF_HIGH[0]
            && let Some(motif) = w.motif(motifs, "roof")
        {
            let mid = [
                (s.u[0] + s.u[1]) * 0.5,
                s.y[0] + 0.4 + high * 0.5,
                s.out - 0.5,
            ];
            let sign = w.flat(s.side, mid, [high * 4.0, high], w.main, motif);
            out.signs.push(sign);
        }
    }
}

fn of(model: &Model, kind: Kind) -> Vec<Spot> {
    model
        .spots
        .iter()
        .filter(|s| s.kind == kind)
        .copied()
        .collect()
}

/// Colored light on the pavement in front of the front wall at `q`, `long` m wide.
fn pool(w: &Work, q: V, long: f32, face: V, color: usize) -> Item {
    let (at, along, _) = w.wall(Side::Front, [q[0], q[1], q[2] + POOL_DEEP * 0.5 - 0.3]);
    Item {
        at,
        x: times(along, long),
        y: [0.0, 1.0, 0.0],
        z: times(face, POOL_DEEP),
        color,
        motif: 0,
        phase: 0.0,
    }
}
