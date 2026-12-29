//! The signs of the shops: what [`crate::hausart`] says about a house, hung on its front.
//!
//! The sign above the door takes the place of the lettering the model brings along, so it sits
//! on the board made for it; the sign across the wall takes a free strip of the facade.

use super::config::Motif;
use super::depth::Side;
use super::letters::{CAPITAL, Glyph, Letters};
use super::plan::{Frame, Item, times};
use super::spots::{Kind, Spot};
use crate::hausart::{FARBEN, Laden, Schild, Wunsch, haus};

type V = [f32; 3];

/// Picture that is only a dark panel.
const BLANK: &str = "leer";
/// Thickness of a panel, how far a picture and letters stand out of it (m).
const PANEL: f32 = 0.16;
const PICTURE: f32 = 0.02;
const LETTER: f32 = 0.03;
/// Height of the sign above the door: share of the model's own lettering, limits (m).
const OVER: f32 = 1.25;
const HIGH: [f32; 2] = [1.0, 2.4];
/// Picture, capitals and gaps as share of that height.
const PICTURE_HIGH: f32 = 0.7;
const TEXT_HIGH: f32 = 0.4;
const PAD: f32 = 0.22;
/// A free strip of wall is used up to this width at least (m).
const STRIP: f32 = 5.0;
/// Middle of the sign where the model has neither lettering nor a free strip (m).
const PLAIN_Y: f32 = 3.4;
/// Sign across the wall: width, gap to the wall, lowest edge (m); height is 4 widths.
const WIDE: [f32; 2] = [0.8, 1.5];
const GAP: f32 = 0.15;
const LOW: f32 = 3.7;
/// Column of letters next to a picture, and the largest letter, as share of the width.
const COLUMN: f32 = 0.55;
const LETTER_MOST: f32 = 0.8;
/// Light on the pavement (m).
const POOL_DEEP: f32 = 5.0;
/// Lamp in front of the sign: outward and below its lower edge (m).
const LAMP: [f32; 2] = [1.2, 0.6];

/// A shop house on the map.
pub struct Shop<'a> {
    /// "group/model@x,z".
    pub id: &'a str,
    /// Changes of the map (JSON), "" = none.
    pub changes: &'a str,
    pub frame: Frame,
    /// Lettering of the model: from u0 to u1 along the front, y0 to y1 high, `out` m outward.
    pub lettering: Option<[f32; 5]>,
    pub spots: Vec<Spot>,
    /// Footprint: lowest and highest x and z.
    pub foot: [f32; 4],
}

/// A letter in the world, a square facing along z.
pub struct Letter {
    pub at: V,
    pub x: V,
    pub y: V,
    pub z: V,
    pub color: usize,
    pub uv: [f32; 4],
}

#[derive(Default)]
pub struct Signs {
    /// Panels and pictures, with a glowing rim or without.
    pub boards: Vec<(Item, bool)>,
    pub letters: Vec<Letter>,
    pub pools: Vec<Item>,
    /// Place and color of a lamp.
    pub lamps: Vec<(V, usize)>,
}

pub struct Hanger<'a> {
    pub motifs: &'a [Motif],
    pub letters: &'a Letters,
    pub english: bool,
}

/// Plane of a sign: middle, reading direction, outward.
#[derive(Clone, Copy)]
struct Plane {
    at: V,
    right: V,
    face: V,
}

impl Plane {
    fn spot(&self, right: f32, up: f32, out: f32) -> V {
        let mut p = self.at;
        for (k, v) in p.iter_mut().enumerate() {
            *v += self.right[k] * right + self.face[k] * out;
        }
        p[1] += up;
        p
    }

    /// Box of `size` around the point `right` of the middle.
    fn board(&self, right: f32, size: [f32; 3], color: usize, motif: usize) -> Item {
        Item {
            at: self.spot(right, 0.0, 0.0),
            x: times(self.right, size[0]),
            y: [0.0, size[1], 0.0],
            z: times(self.face, size[2]),
            color,
            motif,
            phase: 0.0,
        }
    }

    /// Letter `g` with an em of `em` m, its pen origin at `pen`.
    fn letter(&self, g: &Glyph, em: f32, pen: [f32; 2], color: usize) -> Letter {
        Letter {
            at: self.spot(
                pen[0] + g.at[0] * em,
                pen[1] + g.at[1] * em,
                PANEL * 0.5 + LETTER,
            ),
            x: times(self.right, g.size[0] * em),
            y: [0.0, g.size[1] * em, 0.0],
            z: self.face,
            color,
            uv: g.uv,
        }
    }
}

impl Hanger<'_> {
    pub fn hang(&self, shop: &Shop, out: &mut Signs) {
        let wunsch: Wunsch = serde_json::from_str(shop.changes).unwrap_or_default();
        let Some(laden) = haus(shop.id, &wunsch).and_then(|h| h.laden) else {
            return;
        };
        let Laden {
            vorne, seitlich, ..
        } = laden;
        let front = vorne.map(|s| self.front(shop, &s, out));
        if let Some(s) = seitlich {
            let above = front.unwrap_or([0.0; 3]);
            self.across(shop, &s, above, front.is_none(), out);
        }
    }

    fn motif(&self, name: &str) -> Option<usize> {
        self.motifs.iter().position(|m| m.name == name)
    }

    fn text<'s>(&self, s: &'s Schild) -> &'s str {
        if self.english { &s.en } else { &s.de }
    }

    /// Sign above the door; its left and right end along the wall and its upper edge.
    fn front(&self, shop: &Shop, s: &Schild, out: &mut Signs) -> [f32; 3] {
        let place = shop.board();
        let color = color(s);
        let picture = self.motif(&s.motiv);
        let (glyphs, line) = self.letters.line(self.text(s));
        let em = TEXT_HIGH / CAPITAL;
        // Everything first in heights of the sign, then as large as the place allows.
        let shown = picture.map_or(0.0, |_| PICTURE_HIGH * 4.0);
        let gap = if shown > 0.0 && line > 0.0 { PAD } else { 0.0 };
        let long = 2.0 * PAD + shown + gap + line * em;
        let high = place.high.min(place.wide / long);
        let half = high * long * 0.5;
        let mid = place.mid(half, shop.foot);
        let plane = shop.plane([mid, place.y, place.out + PANEL * 0.5]);
        if let Some(blank) = self.motif(BLANK) {
            let size = [half * 2.0, high, PANEL];
            out.boards
                .push((plane.board(0.0, size, color, blank), true));
        }
        let mut pen = -half + PAD * high;
        if let Some(m) = picture {
            let size = [shown * high, PICTURE_HIGH * high, PANEL + 2.0 * PICTURE];
            let at = pen + size[0] * 0.5;
            out.boards.push((plane.board(at, size, color, m), false));
            pen += size[0] + gap * high;
        }
        let base = -TEXT_HIGH * high * 0.5;
        let em = em * high;
        out.letters
            .extend((glyphs.iter()).map(|g| plane.letter(g, em, [pen, base], color)));
        let low = place.y - high * 0.5;
        shop.shine([mid, low, place.out], half * 1.8, color, out);
        [mid - half, mid + half, place.y + high * 0.5]
    }

    /// Sign across the wall that reads from both sides of the street: the picture, a column of
    /// letters next to it, or the letters alone. `taken`: the sign above the door.
    fn across(&self, shop: &Shop, s: &Schild, taken: [f32; 3], lamp: bool, out: &mut Signs) {
        let color = color(s);
        let picture = self.motif(&s.motiv);
        let (glyphs, rows) = self.letters.column(self.text(s));
        let place = shop.strip(taken);
        let wide = place.wide;
        let shown = if picture.is_some() { wide } else { 0.0 };
        let column = match (picture, rows) {
            (_, 0) => 0.0,
            (Some(_), _) => wide * COLUMN,
            (None, _) => wide,
        };
        let all = shown + column;
        if all <= 0.0 {
            return;
        }
        let high = wide * 4.0;
        let q = [place.u, place.low + high * 0.5, place.out + GAP + all * 0.5];
        let front = shop.plane(q);
        for turn in [1.0, -1.0] {
            // Seen from one side the wall is on the left, from the other on the right.
            let plane = Plane {
                at: front.at,
                right: times(front.face, turn),
                face: times(front.right, -turn),
            };
            let first = turn > 0.0;
            if let Some(blank) = self.motif(BLANK).filter(|_| first && rows > 0) {
                let size = [all, high, PANEL];
                out.boards
                    .push((plane.board(0.0, size, color, blank), true));
            }
            if let Some(m) = picture.filter(|_| first) {
                let thick = PANEL + if rows > 0 { 2.0 * PICTURE } else { 0.0 };
                let item = plane.board(-column * 0.5, [shown, high, thick], color, m);
                out.boards.push((item, rows == 0));
            }
            if rows > 0 {
                let step = (high * 0.94 / rows as f32).min(column * LETTER_MOST / CAPITAL);
                let em = step.min(column * LETTER_MOST);
                let top = step * (rows as f32 - 1.0) * 0.5;
                let x = shown * 0.5 * turn;
                out.letters.extend(
                    glyphs
                        .iter()
                        .map(|(row, g)| plane.letter(g, em, [x, top - step * *row as f32], color)),
                );
            }
        }
        let foot = [place.u, place.low, place.out];
        if lamp {
            shop.shine(foot, 4.0, color, out);
        } else {
            out.pools.push(shop.pool(foot, 4.0, color));
        }
    }
}

/// Where the sign above the door may hang: middle, height, room along the wall.
struct Board {
    u: f32,
    y: f32,
    out: f32,
    high: f32,
    wide: f32,
}

impl Board {
    /// Middle of a sign with half width `half`, so that it stays on the facade.
    fn mid(&self, half: f32, foot: [f32; 4]) -> f32 {
        let (lo, hi) = (foot[0] + half, foot[1] - half);
        if lo > hi {
            (foot[0] + foot[1]) * 0.5
        } else {
            self.u.clamp(lo, hi)
        }
    }
}

struct Strip {
    u: f32,
    low: f32,
    out: f32,
    wide: f32,
}

impl Shop<'_> {
    fn board(&self) -> Board {
        let facade = (self.foot[1] - self.foot[0]).max(2.0);
        if let Some([u0, u1, y0, y1, out]) = self.lettering {
            return Board {
                u: (u0 + u1) * 0.5,
                y: (y0 + y1) * 0.5,
                out,
                high: ((y1 - y0) * OVER).clamp(HIGH[0], HIGH[1]),
                wide: facade,
            };
        }
        let mid = (self.foot[0] + self.foot[1]) * 0.5;
        let near = |s: &Spot| ((s.u[0] + s.u[1]) * 0.5 - mid).abs();
        let free = self.front(Kind::Band);
        let best = free.min_by(|a, b| near(a).total_cmp(&near(b)));
        match best {
            Some(s) => Board {
                u: (s.u[0] + s.u[1]) * 0.5,
                y: (s.y[0] + s.y[1]) * 0.5,
                out: s.out,
                high: (s.y[1] - s.y[0]).clamp(HIGH[0], OVER),
                wide: (s.u[1] - s.u[0]).max(STRIP).min(facade),
            },
            None => Board {
                u: mid,
                y: PLAIN_Y,
                out: -self.foot[2],
                high: HIGH[0],
                wide: facade,
            },
        }
    }

    /// Free strip farthest from the middle of the sign above the door, clear of it.
    fn strip(&self, taken: [f32; 3]) -> Strip {
        let mid = (taken[0] + taken[1]) * 0.5;
        let far = |s: &Spot| ((s.u[0] + s.u[1]) * 0.5 - mid).abs();
        let best = self
            .front(Kind::Blade)
            .max_by(|a, b| far(a).total_cmp(&far(b)));
        let (u, low, top, out) = best.map_or_else(
            || {
                let u = (self.foot[1] - 0.4).max(self.foot[0]);
                (u, LOW, LOW + 4.0 * WIDE[0], -self.foot[2])
            },
            |s| ((s.u[0] + s.u[1]) * 0.5, s.y[0], s.y[1], s.out),
        );
        let over = u > taken[0] - 0.4 && u < taken[1] + 0.4;
        let low = if over { low.max(taken[2] + 0.15) } else { low };
        Strip {
            u,
            low,
            out,
            wide: ((top - low) / 4.0).clamp(WIDE[0], WIDE[1]),
        }
    }

    fn front(&self, kind: Kind) -> impl Iterator<Item = &Spot> {
        (self.spots.iter()).filter(move |s| s.kind == kind && s.side == Side::Front)
    }

    /// Plane of a sign flat on the front at `q` (along, high, outward).
    fn plane(&self, q: V) -> Plane {
        let face = self.frame.turn(Side::Front.solid([0.0, 0.0, 1.0]));
        Plane {
            at: self.frame.world(Side::Front.solid(q)),
            right: [face[2], 0.0, -face[0]],
            face,
        }
    }

    /// Lamp below the lower edge `q` of a sign and its light on the pavement, `long` m wide.
    fn shine(&self, q: V, long: f32, color: usize, out: &mut Signs) {
        let lamp = [q[0], q[1] - LAMP[1], q[2] + LAMP[0]];
        let at = self.frame.world(Side::Front.solid(lamp));
        out.lamps.push((at, color));
        out.pools.push(self.pool(q, long, color));
    }

    fn pool(&self, q: V, long: f32, color: usize) -> Item {
        let plane = self.plane([q[0], 0.0, q[2] + POOL_DEEP * 0.5 - 0.3]);
        Item {
            y: [0.0, 1.0, 0.0],
            ..plane.board(0.0, [long, 1.0, POOL_DEEP], color, 0)
        }
    }
}

fn color(s: &Schild) -> usize {
    FARBEN.iter().position(|f| *f == s.farbe).unwrap_or(0)
}
