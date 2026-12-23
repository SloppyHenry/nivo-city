//! Heading and curvature of a point from its neighbors, like a flexible ruler held at the
//! points: the curvature arriving from the left equals the one leaving to the right. Only
//! the point itself is solved; its neighbors keep their values, so changes stay local.

use super::curve::Node;
use crate::alignment::fit::wrap;

/// What a point is tied to on one side.
#[derive(Clone, Copy, Debug)]
pub enum Tie {
    /// Neighbor with a given heading.
    Held(Node),
    /// Open end of the track: it turns freely (curvature 0 there).
    Free([f64; 2]),
}

impl Tie {
    fn pos(&self) -> [f64; 2] {
        match self {
            Tie::Held(n) => n.pos(),
            Tie::Free(p) => *p,
        }
    }

    /// Stiffness and wanted heading for a point at `p`; `before` = this tie comes first on
    /// the track.
    fn pull(&self, p: [f64; 2], before: bool) -> (f64, f64) {
        let q = self.pos();
        let (a, b) = if before { (q, p) } else { (p, q) };
        let (dx, dz) = (b[0] - a[0], b[1] - a[1]);
        let c = dx.hypot(dz).max(0.1);
        let phi = dz.atan2(dx);
        match self {
            Tie::Held(n) => (4.0 / c, phi - 0.5 * wrap(n.h - phi)),
            Tie::Free(_) => (3.0 / c, phi),
        }
    }
}

/// Node at `p` between `before` and `after`.
pub fn settle(p: [f64; 2], before: Tie, after: Tie) -> Node {
    let (wa, ha) = before.pull(p, true);
    let (wb, hb) = after.pull(p, false);
    let turn = wrap(hb - ha);
    let h = wrap(ha + turn * wb / (wa + wb));
    // Bending arriving from the left: stiffness times the angle away from the wanted heading.
    let k = wa * wrap(h - ha);
    Node {
        x: p[0],
        z: p[1],
        h,
        k,
    }
}

/// Open end at `p` whose neighbor is `next` (`first` = the track starts here).
pub fn open_end(p: [f64; 2], next: &Node, first: bool) -> Node {
    let (_, h) = Tie::Held(*next).pull(p, !first);
    Node {
        x: p[0],
        z: p[1],
        h: wrap(h),
        k: 0.0,
    }
}
