//! Signals of AI cars others see and hear: horn, hazard lights, blue light with siren.
//! Bits as in `TrafficCodec` (version 3).

use super::traffic::TrafficSim;

pub const HONK: u8 = 1;
pub const HAZARD: u8 = 2;
pub const SIREN: u8 = 4;
pub const POLICE: u8 = 8;
pub const AMBULANCE: u8 = 16;

/// Signal bits of car `i` right now.
pub fn flags(sim: &TrafficSim, i: usize) -> u8 {
    let Some(s) = sim.signals.get(i) else {
        return 0;
    };
    let unit = match super::traffic_services::unit_of(sim.drivers[i].id) {
        super::services::AMBULANCE => AMBULANCE,
        super::services::POLICE => POLICE,
        _ => 0,
    };
    ((s.honk > 0.0) as u8 * HONK) | (s.hazard as u8 * HAZARD) | (s.siren as u8 * SIREN) | unit
}
