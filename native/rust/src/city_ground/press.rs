//! Grass under wheels and feet: a small map around the view, fixed to the world and repeating,
//! with how far the blades are pressed down and which way they lean. It rises slowly again.

use crate::plan_geo::P;

/// Cells along one edge and edge of a cell (m); the map covers `N * CELL` m.
pub const N: usize = 136;
pub const CELL: f32 = 0.4;
/// Blades around a body still give way up to this distance (m).
const SOFT: f32 = 0.45;

/// Pressed grass stands again after this time (s).
pub const RISE_S: f32 = 5.0;

/// Car or walker: middle, unit vector forwards, half width and half length (m).
#[derive(Clone, Copy, Debug)]
pub struct Body {
    pub at: P,
    pub ahead: P,
    pub half: P,
}

#[derive(Clone, Copy, Debug, Default, PartialEq)]
struct Cell {
    /// World cell this value belongs to.
    home: (i32, i32),
    press: f32,
    lean: P,
}

pub struct Press {
    cells: Vec<Cell>,
    live: bool,
}

impl Default for Press {
    fn default() -> Self {
        Self {
            cells: vec![Cell::default(); N * N],
            live: false,
        }
    }
}

fn slot(x: i32, z: i32) -> usize {
    let n = N as i32;
    (z.rem_euclid(n) * n + x.rem_euclid(n)) as usize
}

fn grid(v: f32) -> i32 {
    (v / CELL).floor() as i32
}

impl Body {
    /// How hard and which way the body bends grass at `p`.
    fn on(&self, p: P) -> (f32, P) {
        let side = [-self.ahead[1], self.ahead[0]];
        let d = [p[0] - self.at[0], p[1] - self.at[1]];
        let along = d[0] * self.ahead[0] + d[1] * self.ahead[1];
        let across = d[0] * side[0] + d[1] * side[1];
        let out = [
            (across.abs() - self.half[0]).max(0.0),
            (along.abs() - self.half[1]).max(0.0),
        ];
        let press = 1.0 - out[0].hypot(out[1]) / SOFT;
        if press <= 0.0 {
            return (0.0, [0.0; 2]);
        }
        // Outwards at the flanks, forwards under a long body.
        let w = across / (self.half[0] + SOFT);
        let l = if self.half[1] > self.half[0] * 1.2 {
            0.7
        } else {
            along / (self.half[1] + SOFT)
        };
        let v = [
            side[0] * w + self.ahead[0] * l,
            side[1] * w + self.ahead[1] * l,
        ];
        let len = v[0].hypot(v[1]).max(1e-3);
        (press, [v[0] / len, v[1] / len])
    }
}

impl Press {
    /// One step of `dt` s with the view at `center`; false = nothing is pressed, nothing changed.
    pub fn step(&mut self, dt: f32, center: P, bodies: &[Body]) -> bool {
        let was = self.live;
        if !was && bodies.is_empty() {
            return false;
        }
        self.live = false;
        let half = N as i32 / 2;
        let (cx, cz) = (grid(center[0]), grid(center[1]));
        let fits =
            |x: i32, z: i32| (-half..half).contains(&(x - cx)) && (-half..half).contains(&(z - cz));
        for c in &mut self.cells {
            c.press = (c.press - dt / RISE_S).max(0.0);
            if !fits(c.home.0, c.home.1) {
                c.press = 0.0;
            }
            self.live |= c.press > 0.0;
        }
        for b in bodies {
            let r = b.half[0].hypot(b.half[1]) + SOFT;
            for z in grid(b.at[1] - r)..=grid(b.at[1] + r) {
                for x in grid(b.at[0] - r)..=grid(b.at[0] + r) {
                    if !fits(x, z) {
                        continue;
                    }
                    let p = [(x as f32 + 0.5) * CELL, (z as f32 + 0.5) * CELL];
                    let (press, lean) = b.on(p);
                    let c = &mut self.cells[slot(x, z)];
                    if press > 0.0 && press >= c.press {
                        *c = Cell {
                            home: (x, z),
                            press,
                            lean,
                        };
                        self.live = true;
                    }
                }
            }
        }
        was || self.live
    }

    /// Pressed 0..1 and lean at `p`.
    #[cfg(test)]
    pub fn at(&self, p: P) -> (f32, P) {
        let home = (grid(p[0]), grid(p[1]));
        let c = &self.cells[slot(home.0, home.1)];
        if c.home == home && c.press > 0.0 {
            (c.press, c.lean)
        } else {
            (0.0, [0.0; 2])
        }
    }

    /// Picture RGBA8: lean × press as red and green (128 = none), press as blue.
    pub fn picture(&self) -> Vec<u8> {
        let mut out = Vec::with_capacity(N * N * 4);
        let byte = |v: f32| (128.0 + v * 127.0).round().clamp(0.0, 255.0) as u8;
        for c in &self.cells {
            out.extend([
                byte(c.lean[0] * c.press),
                byte(c.lean[1] * c.press),
                (c.press * 255.0).round() as u8,
                255,
            ]);
        }
        out
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    const CAR: Body = Body {
        at: [10.0, 20.0],
        ahead: [0.0, 1.0],
        half: [0.9, 2.2],
    };
    const WALKER: Body = Body {
        at: [-5.0, -5.0],
        ahead: [0.0, 1.0],
        half: [0.25, 0.25],
    };

    #[test]
    fn cars_flatten_and_walkers_part_the_grass() {
        let mut g = Press::default();
        assert!(!g.step(0.04, [0.0, 0.0], &[]));
        assert!(g.step(0.04, [0.0, 0.0], &[CAR, WALKER]));
        let (press, lean) = g.at([10.1, 21.0]);
        assert!(press == 1.0 && lean[1] > 0.9, "{press} {lean:?}");
        assert_eq!(g.at([13.0, 20.0]).0, 0.0);
        let (right, left) = (g.at([-4.6, -5.0]), g.at([-5.4, -5.0]));
        assert!(right.0 > 0.3 && right.1[0] > 0.0);
        assert!(left.0 > 0.3 && left.1[0] < 0.0);
    }

    #[test]
    fn grass_rises_again_and_the_map_moves_on() {
        let mut g = Press::default();
        g.step(0.04, [0.0, 0.0], &[CAR]);
        assert!(g.step(RISE_S * 0.5, [0.0, 0.0], &[]));
        let half = g.at([10.1, 21.0]).0;
        assert!(half > 0.4 && half < 0.6, "{half}");
        // The view is far away: the old place no longer shows up at the repeated one.
        assert!(g.step(0.04, [200.0, 0.0], &[]));
        assert!(g.picture().chunks(4).all(|c| c[2] == 0));
        assert!(!g.step(0.04, [200.0, 0.0], &[]));
    }
}
