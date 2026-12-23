//! Snapping of the pointer to ends, axes and guide lines. Two ways to compare:
//! `Click` jumps onto the target and lets go later than it caught (hysteresis);
//! `Magnet` pulls softly, so the position never jumps, however the pointer moves.

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Way {
    Click,
    Magnet,
}

/// What a target is; the number goes to the display (0 = nothing).
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Kind {
    StationEnd = 1,
    TrackEnd = 2,
    Straight = 3,
    Street = 4,
}

#[derive(Clone, Copy, Debug, PartialEq)]
pub enum Shape {
    Spot([f64; 2]),
    /// Straight line from `a` to `b`.
    Line([f64; 2], [f64; 2]),
}

#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Target {
    pub kind: Kind,
    /// Tells targets of one kind apart (station or track, side).
    pub id: u32,
    pub shape: Shape,
}

#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Hit {
    pub pos: [f64; 2],
    /// Target that counts as reached.
    pub target: Option<Target>,
    /// End that pulls and how firmly (0..1): the track turns into its direction by this share.
    pub grip: Option<(Target, f64)>,
}

/// Full pull up to this share of the radius.
const CORE: f64 = 0.35;
/// A caught target is held up to this multiple of the radius.
const HOLD: f64 = 1.6;

impl Target {
    pub fn nearest(&self, p: [f64; 2]) -> [f64; 2] {
        match self.shape {
            Shape::Spot(q) => q,
            Shape::Line(a, b) => {
                let (dx, dz) = (b[0] - a[0], b[1] - a[1]);
                let l2 = (dx * dx + dz * dz).max(1e-9);
                let t = (((p[0] - a[0]) * dx + (p[1] - a[1]) * dz) / l2).clamp(0.0, 1.0);
                [a[0] + dx * t, a[1] + dz * t]
            }
        }
    }

    fn is_spot(&self) -> bool {
        matches!(self.shape, Shape::Spot(_))
    }

    fn same(&self, o: &Target) -> bool {
        self.kind == o.kind && self.id == o.id
    }
}

fn gap(a: [f64; 2], b: [f64; 2]) -> f64 {
    (a[0] - b[0]).hypot(a[1] - b[1])
}

/// Snaps `p`; `held` = target of the last call.
pub fn snap(way: Way, p: [f64; 2], targets: &[Target], radius: f64, held: Option<Target>) -> Hit {
    match way {
        Way::Click => click(p, targets, radius, held),
        Way::Magnet => magnet(p, targets, radius, held),
    }
}

fn click(p: [f64; 2], targets: &[Target], radius: f64, held: Option<Target>) -> Hit {
    let reach = |t: &Target| {
        let keep = held.is_some_and(|h| h.same(t));
        radius * if keep { HOLD } else { 1.0 }
    };
    // Share of the own reach that is used up: a held target must be clearly beaten.
    let mut best: Option<(f64, &Target)> = None;
    for t in targets {
        let used = gap(t.nearest(p), p) / reach(t);
        // Ends win over lines as long as they are in reach.
        let rank = used - if t.is_spot() { 1.0 } else { 0.0 };
        if used < 1.0 && best.is_none_or(|b| rank < b.0) {
            best = Some((rank, t));
        }
    }
    match best {
        Some((_, t)) => Hit {
            pos: t.nearest(p),
            target: Some(*t),
            grip: t.is_spot().then_some((*t, 1.0)),
        },
        None => Hit {
            pos: p,
            target: None,
            grip: None,
        },
    }
}

/// Share of the pull at distance `d`: 1 near the target, smoothly 0 at the radius.
fn pull(d: f64, radius: f64) -> f64 {
    let t = ((radius - d) / (radius * (1.0 - CORE))).clamp(0.0, 1.0);
    t * t * (3.0 - 2.0 * t)
}

fn magnet(p: [f64; 2], targets: &[Target], radius: f64, held: Option<Target>) -> Hit {
    let mut pos = p;
    let mut near: Option<(f64, Target)> = None;
    let mut grip = None;
    // Each pull is continuous and they run one after the other, so the sum is as well.
    for spots in [false, true] {
        for t in targets.iter().filter(|t| t.is_spot() == spots) {
            let q = t.nearest(pos);
            let w = pull(gap(q, p), radius);
            pos = [pos[0] + (q[0] - pos[0]) * w, pos[1] + (q[1] - pos[1]) * w];
            if spots && w > 0.0 {
                grip = Some((*t, w));
            }
            // The label has hysteresis, the position does not need it.
            let limit = if held.is_some_and(|h| h.same(t)) {
                0.6
            } else {
                0.95
            };
            if w >= limit && (spots || near.is_none_or(|n| w > n.0)) {
                near = Some((w, *t));
            }
        }
    }
    Hit {
        pos,
        target: near.map(|n| n.1),
        grip,
    }
}
