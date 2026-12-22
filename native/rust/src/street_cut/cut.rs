//! Splitting a street at a point: where the junction lies, which inner points each part
//! keeps and how a stored profile (`profil`: station, height) is divided. Used by the editor
//! (`RoadEdit.split_at`) and by the map server. No Godot types.

use crate::plan_geo::{self as geo, P};

/// Largest difference between the stored and the real line length (m), as `SegmentProfile`.
const LENGTH_TOL: f64 = 0.5;

/// Entry of a stored profile: station and height.
pub type Entry = [f64; 2];

pub enum Cut {
    /// The point lies at the start or end: nothing to split.
    Start,
    End,
    At(Split),
}

pub struct Split {
    /// Place of the junction on the line.
    pub p: P,
    /// Inner points `0..first` stay in the first part, `second..` in the second.
    pub first: usize,
    pub second: usize,
    /// Both halves of a valid stored profile; the second one starts at 0 again.
    pub profiles: Option<(Vec<Entry>, Vec<Entry>)>,
}

impl Split {
    /// Street height at the junction, if the street has a stored profile.
    pub fn height(&self) -> Option<f64> {
        self.profiles.as_ref().map(|p| p.1[0][1])
    }
}

/// Splits `line` at the foot point of `p`. Within `end_tol` of an end the street stays whole,
/// within `vertex_tol` of an inner point that point becomes the junction.
pub fn cut(line: &[P], profile: &[Entry], p: P, end_tol: f32, vertex_tol: f32) -> Cut {
    let Some(&end) = line.last().filter(|_| line.len() > 1) else {
        return Cut::Start;
    };
    let (leg, mut q) = foot(line, p);
    if geo::dist(q, line[0]) <= end_tol {
        return Cut::Start;
    }
    if geo::dist(q, end) <= end_tol {
        return Cut::End;
    }
    let (mut first, mut second) = (leg, leg);
    if leg + 2 < line.len() && geo::dist(q, line[leg + 1]) <= vertex_tol {
        q = line[leg + 1];
        second = leg + 1;
    } else if leg > 0 && geo::dist(q, line[leg]) <= vertex_tol {
        q = line[leg];
        first = leg - 1;
    }
    let s = geo::length(&line[..=leg]) + geo::dist(line[leg], q);
    let total = geo::length(line);
    let profiles =
        valid(profile, f64::from(total)).then(|| halves(profile, f64::from(s), f64::from(total)));
    Cut::At(Split {
        p: q,
        first,
        second,
        profiles,
    })
}

/// Piece of `line` closest to `p` and the foot point there.
fn foot(line: &[P], p: P) -> (usize, P) {
    let (mut leg, mut best, mut d) = (0, line[0], f32::INFINITY);
    for (i, w) in line.windows(2).enumerate() {
        let q = geo::closest(p, w[0], w[1]).0;
        if geo::dist(q, p) < d {
            (leg, best, d) = (i, q, geo::dist(q, p));
        }
    }
    (leg, best)
}

fn valid(prof: &[Entry], total: f64) -> bool {
    prof.len() > 1
        && prof[0][0].abs() < 1e-3
        && prof.windows(2).all(|w| w[0][0] <= w[1][0])
        && (prof[prof.len() - 1][0] - total).abs() <= LENGTH_TOL
}

fn mm(v: f64) -> f64 {
    (v * 1000.0).round() / 1000.0
}

fn halves(prof: &[Entry], at: f64, total: f64) -> (Vec<Entry>, Vec<Entry>) {
    let s = at * prof[prof.len() - 1][0] / total.max(1e-6);
    let k = prof
        .windows(2)
        .position(|w| s <= w[1][0])
        .unwrap_or(prof.len() - 2);
    let (a, b) = (prof[k], prof[k + 1]);
    let u = ((s - a[0]) / (b[0] - a[0]).max(1e-6)).clamp(0.0, 1.0);
    let y = mm(a[1] + (b[1] - a[1]) * u);
    let mut first: Vec<Entry> = prof.iter().copied().filter(|e| e[0] < s - 1e-3).collect();
    first.push([mm(s), y]);
    let mut second = vec![[0.0, y]];
    second.extend(
        prof.iter()
            .filter(|e| e[0] > s + 1e-3)
            .map(|e| [mm(e[0] - s), e[1]]),
    );
    (first, second)
}

#[cfg(test)]
mod tests {
    use super::*;

    const LINE: [P; 4] = [[0.0, 0.0], [30.0, 0.0], [70.0, 0.0], [100.0, 0.0]];

    fn split(p: P, prof: &[Entry]) -> Split {
        match cut(&LINE, prof, p, 0.75, 0.75) {
            Cut::At(s) => s,
            _ => panic!("no split at {p:?}"),
        }
    }

    #[test]
    fn inner_points_go_to_their_half() {
        let s = split([50.0, 3.0], &[]);
        assert_eq!((s.p, s.first, s.second), ([50.0, 0.0], 1, 1));
        assert!(s.profiles.is_none());
    }

    #[test]
    fn a_point_next_to_a_vertex_uses_it() {
        for x in [29.6, 30.0, 30.4] {
            let s = split([x, 0.0], &[]);
            assert_eq!((s.p, s.first, s.second), ([30.0, 0.0], 0, 1), "{x}");
        }
        assert!(matches!(
            cut(&LINE, &[], [0.5, 0.0], 0.75, 0.75),
            Cut::Start
        ));
        assert!(matches!(cut(&LINE, &[], [99.5, 0.0], 0.75, 0.75), Cut::End));
    }

    #[test]
    fn the_profile_is_divided_at_the_junction() {
        let s = split([50.0, 0.0], &[[0.0, 0.0], [40.0, 8.0], [100.0, 2.0]]);
        assert_eq!(s.height(), Some(7.0));
        let (a, b) = s.profiles.expect("profile");
        assert_eq!(a, [[0.0, 0.0], [40.0, 8.0], [50.0, 7.0]]);
        assert_eq!(b, [[0.0, 7.0], [50.0, 2.0]]);
        // Belongs to another line length: dropped.
        assert!(
            split([50.0, 0.0], &[[0.0, 0.0], [80.0, 2.0]])
                .profiles
                .is_none()
        );
    }
}
