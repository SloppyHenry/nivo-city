//! What one can use inside a car: seats and tilting windows, where they are and who has them.
//! All kinds of cars have the same places.

use std::collections::BTreeMap;

/// Sashes per side and seats per side at most.
pub const SASHES: u8 = 6;
pub const SEATS: u8 = 10;
/// Benches along the model (first, last, seats); the last one only between two passages.
const BENCHES: [(f64, f64, u8); 4] = [
    (-3.5, -1.5, 4),
    (1.5, 3.5, 4),
    (-7.16, -6.46, 1),
    (6.46, 7.16, 1),
];
/// End panel of a bench (m).
const PANEL: f64 = 0.035;
/// Middles of the windows along the model, in the order of the shader.
const WINDOWS: [f64; 6] = [-6.675, -3.0625, -1.9375, 1.9375, 3.0625, 6.675];
/// Hips on a seat beside the middle of the car: well forward, as the heads are deep (m).
const SEAT_X: f64 = 0.68;
/// The wall with its windows beside the middle of the car (m).
const WALL_X: f64 = 1.12;
/// One gets hold of a seat or a window from this close (m).
const REACH_SEAT: f64 = 0.95;
const REACH_WINDOW: f64 = 1.0;
/// Slack for what the server still believes (m).
const SLACK: f64 = 1.2;
/// Whoever is this far from the seat has left it (m).
const LEFT: f64 = 1.6;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Thing {
    Seat(u8),
    Sash(u8),
}

/// Car `n` of `cars`: whether its model stands the other way round and has a cab.
#[derive(Clone, Copy)]
pub struct Car {
    pub n: u32,
    pub cars: u32,
}

impl Car {
    fn end(self) -> bool {
        self.n == 0 || self.n + 1 == self.cars
    }

    /// From the model (across, along) to the car as the route sees it (x right, -z ahead).
    fn place(self, across: f64, along: f64) -> [f64; 2] {
        let s = if self.n == 0 { -1.0 } else { 1.0 };
        [s * across, -s * along]
    }

    /// Hips on seat `i` (0..10 left, 10..20 right side of the model).
    pub fn seat(self, i: u8) -> Option<[f64; 2]> {
        let (side, mut k) = (if i < SEATS { -1.0 } else { 1.0 }, i % SEATS);
        if i >= 2 * SEATS {
            return None;
        }
        let benches = if self.end() { &BENCHES[..3] } else { &BENCHES };
        for (a, b, n) in benches {
            if k < *n {
                let wide = (b - a - 2.0 * PANEL) / f64::from(*n);
                return Some(self.place(side * SEAT_X, a + PANEL + (f64::from(k) + 0.5) * wide));
            }
            k -= n;
        }
        None
    }

    /// Middle of sash `i` (0..6 left, 6..12 right side of the model).
    pub fn sash(self, i: u8) -> Option<[f64; 2]> {
        if i >= 2 * SASHES || (self.end() && i % SASHES == SASHES - 1) {
            return None;
        }
        let side = if i < SASHES { -1.0 } else { 1.0 };
        Some(self.place(side * WALL_X, WINDOWS[usize::from(i % SASHES)]))
    }

    /// Nearest of the `count` places that `at` gives, within `reach` of `p`.
    fn nearest(
        p: [f64; 2],
        count: u8,
        reach: f64,
        at: impl Fn(u8) -> Option<[f64; 2]>,
    ) -> Option<u8> {
        let far = |i: u8| at(i).map(|q| (p[0] - q[0]).hypot(p[1] - q[1]));
        (0..count)
            .filter_map(|i| Some((i, far(i)?)))
            .filter(|(_, d)| *d < reach)
            .min_by(|a, b| a.1.total_cmp(&b.1))
            .map(|(i, _)| i)
    }

    /// What the use key does at `p`: a free seat, else the window; for somebody `seated`
    /// always the window.
    pub fn usable(self, p: [f64; 2], taken: &[u8], seated: bool) -> Option<Thing> {
        let free = |i: u8| self.seat(i).filter(|_| !taken.contains(&i));
        let seat = Self::nearest(p, 2 * SEATS, REACH_SEAT, free).filter(|_| !seated);
        let window = || Self::nearest(p, 2 * SASHES, REACH_WINDOW, |i| self.sash(i));
        seat.map(Thing::Seat).or_else(|| window().map(Thing::Sash))
    }

    fn within(p: [f64; 2], q: Option<[f64; 2]>, reach: f64) -> bool {
        q.is_some_and(|q| (p[0] - q[0]).hypot(p[1] - q[1]) < reach)
    }
}

/// Seat somebody has: line, train, car, seat.
type Seat = (u32, u32, u32, u8);

/// Open windows and taken seats of all trains, kept by the server.
#[derive(Default)]
pub struct Cabins {
    sashes: BTreeMap<(u32, u32, u32), u16>,
    seats: BTreeMap<String, Seat>,
    changed: Vec<(u32, u32)>,
}

impl Cabins {
    /// Player `who` at `p` in `car` of train (line, train) uses `thing`; why not.
    pub fn use_it(
        &mut self,
        who: &str,
        train: (u32, u32),
        car: Car,
        p: [f64; 2],
        thing: Thing,
    ) -> Result<(), &'static str> {
        match thing {
            Thing::Seat(i) => {
                if !Car::within(p, car.seat(i), REACH_SEAT + SLACK) {
                    return Err("Der Platz ist zu weit weg");
                }
                let seat = (train.0, train.1, car.n, i);
                if self.seats.iter().any(|(w, s)| *s == seat && w != who) {
                    return Err("Hier sitzt schon jemand");
                }
                self.leave(who);
                self.seats.insert(who.into(), seat);
            }
            Thing::Sash(i) => {
                if !Car::within(p, car.sash(i), REACH_WINDOW + SLACK) {
                    return Err("Das Fenster ist zu weit weg");
                }
                let key = (train.0, train.1, car.n);
                let mask = self.sashes.entry(key).or_default();
                *mask ^= 1 << i;
                if *mask == 0 {
                    self.sashes.remove(&key);
                }
            }
        }
        self.changed.push(train);
        Ok(())
    }

    /// `who` gets up.
    pub fn leave(&mut self, who: &str) {
        if let Some(s) = self.seats.remove(who) {
            self.changed.push((s.0, s.1));
        }
    }

    /// Everybody sitting.
    pub fn sitting(&self) -> impl Iterator<Item = &String> {
        self.seats.keys()
    }

    /// Frees the seat of `who` unless they are still at it: `at` = line, train, car, place.
    pub fn settle(&mut self, who: &str, at: Option<((u32, u32), Car, [f64; 2])>) {
        let Some(s) = self.seats.get(who) else { return };
        let there = at.is_some_and(|(train, car, p)| {
            train == (s.0, s.1) && car.n == s.2 && Car::within(p, car.seat(s.3), LEFT)
        });
        if !there {
            self.leave(who);
        }
    }

    /// Trains that changed since the last call.
    pub fn take_changed(&mut self) -> Vec<(u32, u32)> {
        let mut out = std::mem::take(&mut self.changed);
        out.sort_unstable();
        out.dedup();
        out
    }

    /// Trains with an open window or somebody sitting.
    pub fn known(&self) -> Vec<(u32, u32)> {
        let windows = self.sashes.keys().map(|k| (k.0, k.1));
        let mut out: Vec<_> = windows
            .chain(self.seats.values().map(|s| (s.0, s.1)))
            .collect();
        out.sort_unstable();
        out.dedup();
        out
    }

    /// Open windows of a train: car and mask each.
    pub fn windows(&self, train: (u32, u32)) -> Vec<(u32, u16)> {
        let own = |(k, m): (&(u32, u32, u32), &u16)| ((k.0, k.1) == train).then_some((k.2, *m));
        self.sashes.iter().filter_map(own).collect()
    }

    /// Who sits in a train: car, seat and player each.
    pub fn people(&self, train: (u32, u32)) -> Vec<(u32, u8, &str)> {
        let own = |(w, s): (&'_ String, &Seat)| (s.0, s.1) == train && !w.is_empty();
        let all = self.seats.iter().filter(|e| own(*e));
        all.map(|(w, s)| (s.2, s.3, w.as_str())).collect()
    }
}
