//! Leads an impossible position to the nearest possible one. It slides along the border of
//! the allowed area, starting from the last good position, so it never jumps while the
//! pointer moves on the wrong side.

/// How far the pointer is led to an allowed position in m.
const REACH: f64 = 400.0;
/// Distance per frame the led position glides while the pointer rests, in m.
const GLIDE: f64 = 0.35;
const BISECT: usize = 9;
const SLIDES: usize = 2;
const FAN: usize = 24;

/// Keeps the position of a running action allowed.
#[derive(Default)]
pub struct Guide {
    /// Last allowed position.
    pub good: Option<[f64; 2]>,
    /// Snapped pointer of the last call.
    want: [f64; 2],
    /// The pointer is somewhere impossible and was led away.
    pub led: bool,
}

impl Guide {
    /// Position for the wish `want`: itself if allowed, else the nearest allowed one. Along
    /// the border it glides at a limited speed, so the track never jumps there.
    pub fn to(&mut self, want: [f64; 2], bad: &dyn Fn([f64; 2]) -> f64) -> Option<[f64; 2]> {
        let goal = lead(want, self.good, REACH, bad)?;
        let mut to = goal;
        if let Some(g) = self.good.filter(|_| self.led) {
            let (d, cap) = (gap(goal, g), GLIDE + 2.0 * gap(want, self.want));
            if d > cap {
                let t = cap / d;
                let p = [g[0] + (goal[0] - g[0]) * t, g[1] + (goal[1] - g[1]) * t];
                to = pull_in(p, bad).unwrap_or(goal);
            }
        }
        self.want = want;
        self.led = to != want;
        self.good = Some(to);
        Some(to)
    }
}

/// Nearest position to `want` where `bad` is at most 0. `last` = last good position.
/// None if nothing within `reach` m works.
fn lead(
    want: [f64; 2],
    last: Option<[f64; 2]>,
    reach: f64,
    bad: &dyn Fn([f64; 2]) -> f64,
) -> Option<[f64; 2]> {
    if bad(want) <= 0.0 {
        return Some(want);
    }
    let start = last
        .filter(|p| bad(*p) <= 0.0)
        .or_else(|| fan(want, reach, bad))?;
    Some(slide(start, want, bad))
}

fn slide(start: [f64; 2], want: [f64; 2], bad: &dyn Fn([f64; 2]) -> f64) -> [f64; 2] {
    let mut best = border(start, want, bad);
    for _ in 0..SLIDES {
        let g = gradient(best, bad);
        let to = [want[0] - best[0], want[1] - best[1]];
        let gg = g[0] * g[0] + g[1] * g[1];
        if gg < 1e-12 {
            break;
        }
        let across = (to[0] * g[0] + to[1] * g[1]) / gg;
        let mut step = [to[0] - across * g[0], to[1] - across * g[1]];
        if step[0].hypot(step[1]) < 0.01 {
            break;
        }
        let mut moved = false;
        for _ in 0..4 {
            let p = pull_in([best[0] + step[0], best[1] + step[1]], bad);
            if let Some(p) = p.filter(|p| gap(*p, want) < gap(best, want) - 1e-4) {
                best = border(p, want, bad);
                moved = true;
                break;
            }
            step = [step[0] * 0.4, step[1] * 0.4];
        }
        if !moved {
            break;
        }
    }
    best
}

/// Moves `p` against the gradient until it is allowed.
fn pull_in(mut p: [f64; 2], bad: &dyn Fn([f64; 2]) -> f64) -> Option<[f64; 2]> {
    for _ in 0..5 {
        let v = bad(p);
        if v <= 0.0 {
            return Some(p);
        }
        let g = gradient(p, bad);
        let gg = g[0] * g[0] + g[1] * g[1];
        if gg < 1e-12 {
            return None;
        }
        let f = (v + 1e-4) / gg;
        p = [p[0] - g[0] * f, p[1] - g[1] * f];
    }
    (bad(p) <= 0.0).then_some(p)
}

/// Last allowed position on the way from the allowed `a` to `b`.
fn border(a: [f64; 2], b: [f64; 2], bad: &dyn Fn([f64; 2]) -> f64) -> [f64; 2] {
    if bad(b) <= 0.0 {
        return b;
    }
    let at = |t: f64| [a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t];
    let (mut lo, mut hi) = (0.0, 1.0);
    for _ in 0..BISECT {
        let mid = 0.5 * (lo + hi);
        if bad(at(mid)) <= 0.0 {
            lo = mid;
        } else {
            hi = mid;
        }
    }
    at(lo)
}

fn fan(want: [f64; 2], reach: f64, bad: &dyn Fn([f64; 2]) -> f64) -> Option<[f64; 2]> {
    let mut r = 6.0;
    while r <= reach {
        for i in 0..FAN {
            let a = std::f64::consts::TAU * i as f64 / FAN as f64;
            let p = [want[0] + r * a.cos(), want[1] + r * a.sin()];
            if bad(p) <= 0.0 {
                return Some(p);
            }
        }
        r *= 1.4;
    }
    None
}

fn gradient(p: [f64; 2], bad: &dyn Fn([f64; 2]) -> f64) -> [f64; 2] {
    const D: f64 = 0.05;
    let v = bad(p);
    [
        (bad([p[0] + D, p[1]]) - v) / D,
        (bad([p[0], p[1] + D]) - v) / D,
    ]
}

fn gap(a: [f64; 2], b: [f64; 2]) -> f64 {
    (a[0] - b[0]).hypot(a[1] - b[1])
}
