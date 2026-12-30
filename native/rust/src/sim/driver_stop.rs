//! When a car must stop or wait ([`Driver`]): lights, crossings, junction gates, and the
//! wanted acceleration after the driver model.

use super::crowd_traits::Drive;
use super::driver::{
    DECEL, Driver, GATE_MARGIN, MIN_GAP, PAST_LINE, STUCK_SPEED, World, YELLOW_SAFETY,
};
use super::driver_idm;
use super::knots;
use super::lanes::{Kind, LaneNet};
use super::lights::Light;

/// Stops short of the end of a junction link when people are on the crossing after it (m).
pub(super) const YIELD_BACK: f64 = 0.5;

/// This far (m) from the line it knows that somebody else has a turn ([`super::patience`]).
const TURN_SEEN: f64 = 40.0;

impl Driver {
    pub(super) fn occupied(w: &World, cw: i32) -> bool {
        cw >= 0 && (cw as usize) < w.crosswalks.len() && w.crosswalks[cw as usize]
    }

    pub(super) fn must_stop(&self, w: &World) -> bool {
        let net = w.net;
        let p = &net.pieces[self.piece as usize];
        if p.kind != Kind::Lane || p.light < 0 || self.to_line(net) < -PAST_LINE {
            return false;
        }
        if self.siren {
            return Self::occupied(w, p.cw_in);
        }
        let light = w.lights.vehicle(p.light);
        if light == Light::Red {
            return true;
        }
        let mut blocked = Self::occupied(w, p.cw_in);
        if self.next_piece >= 0 {
            let np = &net.pieces[self.next_piece as usize];
            if !np.next.is_empty() {
                blocked = blocked || Self::occupied(w, net.pieces[np.next[0] as usize].cw_out);
            }
        }
        if light == Light::Yellow {
            return blocked
                || self.distance_to_stop(net)
                    > self.speed * self.speed / (2.0 * DECEL) + YELLOW_SAFETY;
        }
        blocked
    }

    /// Whether it has to stop at the line: light, people crossing or somebody else's turn.
    pub(super) fn must_wait(&mut self, delta: f64, w: &mut World) -> bool {
        let before = self.yields.1;
        self.yields = (None, 0.0);
        let stop = self.stops_at_light(w) || self.wait_at_junction(w);
        if self.yields.0.is_some() && self.speed < STUCK_SPEED {
            self.yields.1 = before + delta;
        }
        stop
    }

    /// [`Self::must_stop`]; whoever waits leaves the junction to the others meanwhile.
    pub(super) fn stops_at_light(&mut self, w: &mut World) -> bool {
        let stop = self.must_stop(w);
        if stop && self.held == self.next_piece {
            self.release_gate(w.gate);
        }
        stop
    }

    pub(super) fn wait_at_junction(&mut self, w: &mut World) -> bool {
        if self.next_piece < 0 || self.held == self.next_piece {
            return false;
        }
        let p = &w.net.pieces[self.piece as usize];
        if p.kind != Kind::Lane || !w.gate.is_gated(self.next_piece) {
            return false;
        }
        let rest = self.distance_to_stop(w.net);
        if rest < TURN_SEEN
            && let Some(o) = w.gate.turn_of_other(self.next_piece, self.id)
        {
            self.yields.0 = Some(o); // known early, so it rolls to a stop
            return true;
        }
        if rest > self.speed * self.speed / (2.0 * DECEL) + GATE_MARGIN {
            return false;
        }
        let try_now = (w.gate).try_enter(self.next_piece, self.id, w.now_ms, &self.past);
        self.yields.0 = try_now.err();
        if self.yields.0.is_none() {
            self.held = self.next_piece;
        }
        self.yields.0.is_some()
    }

    pub(super) fn brake_target(lead_gap: f64) -> f64 {
        (2.0 * DECEL * (lead_gap - MIN_GAP).max(0.0)).sqrt()
    }

    /// Inside a junction with people on the crossing right after it: room (m) to the
    /// point to wait at; `None` if the way is free.
    pub(super) fn yield_ahead(&self, w: &World) -> Option<f64> {
        let p = &w.net.pieces[self.piece as usize];
        if p.kind == Kind::Lane || self.next_piece < 0 {
            return None;
        }
        let np = &w.net.pieces[self.next_piece as usize];
        if !Self::occupied(w, np.cw_out) {
            return None;
        }
        let rest = p.length as f64 - self.s - 0.5 * self.length - YIELD_BACK;
        (rest > 0.0).then_some(rest)
    }

    /// Acceleration after the driver model and the hard speed cap: the car ahead (gap
    /// `lead`), a stop line or waiting point `halt` m ahead, the curve of the next piece.
    pub(super) fn wanted(
        &self,
        d: &Drive,
        lead: f64,
        closing: f64,
        halt: Option<f64>,
        net: &LaneNet,
    ) -> (f64, f64) {
        let v = self.speed;
        let (mut v0, mut cap) = (self.cruise, self.cruise);
        if self.next_piece >= 0 {
            let p = &net.pieces[self.piece as usize];
            let slow = net.pieces[self.next_piece as usize].speed * self.factor;
            let rest = (p.length as f64 - self.s - 0.5 * self.length).max(0.0);
            v0 = v0.min(driver_idm::curve(slow, rest, d));
            cap = cap.min((slow * slow + 2.0 * DECEL * rest).sqrt());
        }
        if !self.past.is_empty() {
            v0 = v0.min(knots::CREEP);
        }
        let mut a = driver_idm::accel(v, v0, f64::INFINITY, 0.0, d);
        if let Some(h) = halt {
            a = a.min(driver_idm::accel(v, v0, h + d.gap * 0.8, v, d));
            cap = cap.min((2.0 * DECEL * h).sqrt());
        }
        if lead < f64::INFINITY && !self.ghost {
            a = a.min(driver_idm::accel(v, v0, lead - MIN_GAP, closing, d));
            cap = cap.min(Self::brake_target(lead));
        }
        (a, cap)
    }
}
