//! Where a car is on its lane ([`Driver`]): position, heading, lane changes, stop line.

use super::driver::{Driver, Route, SHIFT_GAP, SHIFT_REST, SHIFT_SLOW, STOP_LINE_BACK};
use super::lanes::{Kind, LaneNet};

/// `smoothstep(0, 1, x)`.
fn smoothstep01(x: f64) -> f64 {
    let s = x.clamp(0.0, 1.0);
    s * s * (3.0 - 2.0 * s)
}

impl Driver {
    /// Vehicle centre (xz) as driven: [`Self::lane_position`] plus the sideways offset.
    pub fn position(&self, net: &LaneNet) -> [f32; 2] {
        let c = self.lane_position(net);
        if self.nudge == 0.0 {
            return c;
        }
        let h = self.heading(net);
        let n = self.nudge as f32;
        [c[0] - h[1] * n, c[1] + h[0] * n]
    }

    /// Vehicle centre (xz) on the lane, between the old and the new lane during a lane change.
    pub fn lane_position(&self, net: &LaneNet) -> [f32; 2] {
        let mut v = net.point_at(self.piece as usize, self.s);
        if self.shift_t < 1.0 {
            let ratio = net.pieces[self.shift_from as usize].length as f64
                / (net.pieces[self.piece as usize].length as f64).max(0.01);
            let old = net.point_at(self.shift_from as usize, self.s * ratio);
            let w = smoothstep01(self.shift_t) as f32;
            v = [
                old[0] + (v[0] - old[0]) * w,
                old[1] + (v[1] - old[1]) * w,
                old[2] + (v[2] - old[2]) * w,
            ];
        }
        [v[0], v[2]]
    }

    pub fn height(&self, net: &LaneNet) -> f32 {
        net.point_at(self.piece as usize, self.s)[1]
    }

    pub fn heading(&self, net: &LaneNet) -> [f32; 2] {
        net.heading_at(self.piece as usize, self.s)
    }

    pub fn wants_shift(&self, net: &LaneNet) -> bool {
        let p = &net.pieces[self.piece as usize];
        p.kind == Kind::Lane
            && p.side >= 0
            && self.shift_t >= 1.0
            && !self.ghost
            && self.last_gap < SHIFT_GAP
            && self.speed < self.cruise * SHIFT_SLOW
            && p.length as f64 - self.s > SHIFT_REST
    }

    pub fn shift_to_side(&mut self, r: &mut Route, net: &LaneNet) {
        let old = self.piece;
        let side = net.pieces[old as usize].side;
        let ratio = net.pieces[side as usize].length as f64
            / (net.pieces[old as usize].length as f64).max(0.01);
        if self.held >= 0 {
            self.release_gate(r.gate);
        }
        self.piece = side;
        self.s *= ratio;
        self.shift_from = old;
        self.shift_t = 0.0;
        self.next_piece = self.choose(side, r);
    }

    pub(super) fn distance_to_stop(&self, net: &LaneNet) -> f64 {
        let p = &net.pieces[self.piece as usize];
        if p.kind != Kind::Lane {
            return 0.0;
        }
        self.to_line(net).max(0.0)
    }

    /// Signed distance of the front to the stop line; negative = past it.
    pub(super) fn to_line(&self, net: &LaneNet) -> f64 {
        let p = &net.pieces[self.piece as usize];
        let back = if p.light >= 0 || p.cw_in >= 0 {
            STOP_LINE_BACK
        } else {
            0.0
        };
        p.length as f64 - back - self.s - 0.5 * self.length
    }
}
