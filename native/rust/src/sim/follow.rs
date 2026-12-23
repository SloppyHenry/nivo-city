//! Display pose of an AI car (display only, the simulation keeps the exact lane point).
//! Kinematic bicycle as a tractrix: the front axle sits on the lane, its wheels point along
//! the lane; the rear axle is dragged behind at wheelbase distance. So the body turns
//! smoothly, the rear cuts the corner like a real car and the front wheels steer by the
//! angle between body and lane, all without drifting off the lane.

use super::lanes::LaneNet;
use super::steer::{MAX_STEER, WHEELBASE};

/// Front axle lies this far ahead of the car centre (m).
const HALF_BASE: f32 = (WHEELBASE / 2.0) as f32;
/// Front and rear further apart than this (respawn, jump): set the rear afresh (m).
const RESET: f32 = (WHEELBASE * 2.5) as f32;

#[derive(Clone, Copy, Debug, Default)]
pub struct Follow {
    pub front: [f32; 2],
    pub rear: [f32; 2],
    /// Front wheel angle, same sign as the yaw (positive = left).
    pub steer: f32,
    ready: bool,
}

impl Follow {
    /// A car with its axles at `front` and `rear` whose front wheels point to `ahead`.
    pub fn between(front: [f32; 2], rear: [f32; 2], ahead: [f32; 2]) -> Self {
        let mut f = Self {
            front,
            rear,
            steer: 0.0,
            ready: true,
        };
        let (v, w) = (f.heading(), [ahead[0] - front[0], ahead[1] - front[1]]);
        if w[0].hypot(w[1]) > 0.05 {
            let turn = (v[1] * w[0] - v[0] * w[1]).atan2(v[0] * w[0] + v[1] * w[1]);
            f.steer = turn.clamp(-MAX_STEER as f32, MAX_STEER as f32);
        }
        f
    }

    /// A car standing at `c` facing `h`.
    pub fn standing(c: [f32; 2], h: [f32; 2]) -> Self {
        let at = |k: f32| [c[0] + h[0] * k, c[1] + h[1] * k];
        Self::between(at(HALF_BASE), at(-HALF_BASE), at(HALF_BASE))
    }

    /// A car standing at `c` facing `h` (tests).
    #[cfg(test)]
    pub fn at(c: [f32; 2], h: [f32; 2]) -> Self {
        let k = HALF_BASE;
        Self {
            front: [c[0] + h[0] * k, c[1] + h[1] * k],
            rear: [c[0] - h[0] * k, c[1] - h[1] * k],
            steer: 0.0,
            ready: true,
        }
    }

    /// Moves the axles to the simulated car centre `c` on `piece` at arc length `s`
    /// (continuing on `next`).
    pub fn update(&mut self, net: &LaneNet, c: [f32; 2], piece: i32, next: i32, s: f64) {
        let h = route_heading(net, piece, next, s);
        let front = [c[0] + h[0] * HALF_BASE, c[1] + h[1] * HALF_BASE];
        let mut v = [front[0] - self.rear[0], front[1] - self.rear[1]];
        let len = (v[0] * v[0] + v[1] * v[1]).sqrt();
        if !self.ready || len > RESET || len < 1e-4 {
            v = h;
        } else {
            v = [v[0] / len, v[1] / len];
        }
        let base = WHEELBASE as f32;
        self.front = front;
        self.rear = [front[0] - v[0] * base, front[1] - v[1] * base];
        self.ready = true;
        // Wheels point along the lane at the front axle.
        let w = route_heading(net, piece, next, s + HALF_BASE as f64);
        let turn = libm::atan2(
            (v[1] * w[0] - v[0] * w[1]) as f64,
            (v[0] * w[0] + v[1] * w[1]) as f64,
        );
        self.steer = turn.clamp(-MAX_STEER, MAX_STEER) as f32;
    }

    /// Car centre (xz).
    pub fn center(&self) -> [f32; 2] {
        [
            (self.front[0] + self.rear[0]) * 0.5,
            (self.front[1] + self.rear[1]) * 0.5,
        ]
    }

    /// Body direction (xz, normalised).
    pub fn heading(&self) -> [f32; 2] {
        let v = [self.front[0] - self.rear[0], self.front[1] - self.rear[1]];
        let l = (v[0] * v[0] + v[1] * v[1]).sqrt();
        if l > 1e-6 {
            [v[0] / l, v[1] / l]
        } else {
            [0.0, 1.0]
        }
    }
}

/// Smoothed lane direction at arc length `s` on `piece`, continuing on `next` past its end.
pub fn route_heading(net: &LaneNet, piece: i32, next: i32, s: f64) -> [f32; 2] {
    if piece < 0 {
        return [0.0, 1.0];
    }
    let p = piece as usize;
    let len = net.pieces[p].length as f64;
    if s <= len || next < 0 {
        return net.smooth_heading_at(p, s.min(len));
    }
    let n = next as usize;
    net.smooth_heading_at(n, (s - len).min(net.pieces[n].length as f64))
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::sim::lanes::{Kind, Piece};

    fn yaw(h: [f32; 2]) -> f32 {
        h[0].atan2(h[1])
    }

    #[test]
    fn body_turns_smoothly_and_rear_cuts_the_corner() {
        // 90° bend: +z, then +x, as a polyline with a sharp corner.
        let mut net = LaneNet::default();
        net.pieces.push(Piece::new(
            Kind::Lane,
            vec![[0.0, 0.0, 0.0], [0.0, 0.0, 20.0], [20.0, 0.0, 20.0]],
            10.0,
        ));
        let mut f = Follow::default();
        let mut last = 0.0_f32;
        let mut max_jump = 0.0_f32;
        let mut s = 0.0;
        while s < 38.0 {
            let c = net.point_at(0, s);
            f.update(&net, [c[0], c[2]], 0, -1, s);
            let y = yaw(f.heading());
            max_jump = max_jump.max((y - last).abs());
            last = y;
            s += 0.1;
        }
        // Sharp corner, yet per 10 cm the body turns only a little.
        assert!(max_jump < 0.08, "{max_jump}");
        assert!((last - std::f32::consts::FRAC_PI_2).abs() < 0.05, "{last}");
    }

    #[test]
    fn rear_resets_after_a_jump() {
        let mut net = LaneNet::default();
        net.pieces.push(Piece::new(
            Kind::Lane,
            vec![[0.0, 0.0, 0.0], [0.0, 0.0, 100.0]],
            10.0,
        ));
        let mut f = Follow::default();
        f.update(&net, [0.0, 5.0], 0, -1, 5.0);
        f.update(&net, [0.0, 80.0], 0, -1, 80.0);
        assert!((yaw(f.heading())).abs() < 1e-4);
        assert!((f.center()[1] - 80.0).abs() < 1e-3);
    }
}
