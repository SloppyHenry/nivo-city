//! Signals of AI cars others see and hear: horn, hazard lights, blue light with siren.
//! Bits as in `TrafficCodec` (version 3).

use super::lanes::Kind;
use super::traffic::TrafficSim;

pub const HONK: u8 = 1;
pub const HAZARD: u8 = 2;
pub const SIREN: u8 = 4;
pub const POLICE: u8 = 8;
pub const AMBULANCE: u8 = 16;
/// Indicators and brake light.
pub const LEFT: u8 = 32;
pub const RIGHT: u8 = 64;
pub const BRAKE: u8 = 128;

/// An indicator goes on this far before the turn (m), for turns of more than this (rad).
const BEFORE: f64 = 28.0;
const TURN: f32 = 0.6;

/// Signal bits of car `i` right now.
pub fn flags(sim: &TrafficSim, i: usize) -> u8 {
    let Some(s) = sim.signals.get(i) else {
        return 0;
    };
    let unit = match super::traffic_services::unit_of(sim, i) {
        super::services::AMBULANCE => AMBULANCE,
        super::services::POLICE => POLICE,
        _ => 0,
    };
    ((s.honk > 0.0) as u8 * HONK)
        | (s.hazard as u8 * HAZARD)
        | (s.siren as u8 * SIREN)
        | unit
        | driving(sim, i)
}

/// Brake light and indicator of car `i`.
fn driving(sim: &TrafficSim, i: usize) -> u8 {
    let d = &sim.drivers[i];
    let brake = d.braking as u8 * BRAKE;
    let Some(here) = usize::try_from(d.piece)
        .ok()
        .and_then(|p| sim.net.pieces.get(p))
    else {
        return brake;
    };
    let next = usize::try_from(d.next_piece)
        .ok()
        .and_then(|p| sim.net.pieces.get(p));
    let ahead = next.filter(|_| f64::from(here.length) - d.s < BEFORE);
    let turn = match (here.kind, ahead) {
        (Kind::Link, _) => bend(&here.points),
        (_, Some(n)) if n.kind == Kind::Link => bend(&n.points),
        _ => 0.0,
    };
    brake
        | if turn > TURN {
            RIGHT
        } else if turn < -TURN {
            LEFT
        } else {
            0
        }
}

/// Change of heading along `points` (rad), to the right positive (x east, z south).
fn bend(points: &[[f32; 3]]) -> f32 {
    let way = |a: &[f32; 3], b: &[f32; 3]| [b[0] - a[0], b[2] - a[2]];
    let [first, second, .., before, last] = points else {
        return 0.0;
    };
    let (a, b) = (way(first, second), way(before, last));
    (a[0] * b[1] - a[1] * b[0]).atan2(a[0] * b[0] + a[1] * b[1])
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_turn_has_its_side() {
        // Heading north (-z), then east (+x): to the right.
        let p = [
            [0.0, 0.0, 0.0],
            [0.0, 0.0, -2.0],
            [2.0, 0.0, -4.0],
            [4.0, 0.0, -4.0],
        ];
        assert!(bend(&p) > TURN);
        let left = p.map(|[x, y, z]| [-x, y, z]);
        assert!(bend(&left) < -TURN);
        assert_eq!(bend(&p[..2]), 0.0);
    }
}
