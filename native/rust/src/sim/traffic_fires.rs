//! Written-off cars smoke until the fire brigade has been there: every such wreck is a call
//! for [`super::traffic_services`], if some building has a fire engine that can leave.

use super::services::FIRE;
use super::station_runs::free_unit;
use super::traffic::TrafficSim;
use super::traffic_services::{assign, units};

/// Extinguishing takes this long (s); nobody waits longer than this for the engine (s).
const WORK: f32 = 9.0;
const WAIT: f32 = 100.0;
/// The wreck stays at least this much longer (s) while somebody is on the way.
const STAY: f32 = 3.0;

/// A wreck on fire: number of the car, place, seconds since the call and at work.
#[derive(Clone, Copy, Debug)]
pub struct Fire {
    pub id: i64,
    pub at: [f32; 2],
    age: f32,
    work: f32,
}

/// New wrecks call, extinguished ones are done.
pub fn step(sim: &mut TrafficSim, dt: f32) {
    let mut fires = std::mem::take(&mut sim.services.fires);
    let before = fires.len();
    let there = units(sim).iter().any(|u| u.0 == FIRE && u.2);
    for (k, f) in fires.iter_mut().enumerate() {
        f.age += dt;
        f.work += if there && k == 0 { dt } else { 0.0 }; // one after the other
    }
    fires.retain_mut(|f| {
        let Some(i) = sim.drivers.iter().position(|d| d.id == f.id) else {
            return false;
        };
        let open = f.work < WORK && f.age < WAIT;
        match sim.wrecks[i].as_mut() {
            Some(w) if open => {
                w.hold(STAY);
                f.at = w.pos;
                true
            }
            _ => false,
        }
    });
    let mut changed = fires.len() != before;
    for i in 0..sim.drivers.len() {
        let Some(w) = &sim.wrecks[i] else { continue };
        let id = sim.drivers[i].id;
        let known = fires.iter().any(|f| f.id == id);
        if known || !sim.damage[i].written_off() || w.flying() || w.waited_long() {
            continue;
        }
        if !fires.is_empty() || free_unit(sim, FIRE, w.pos).is_some() {
            let at = w.pos;
            fires.push(Fire {
                id,
                at,
                age: 0.0,
                work: 0.0,
            });
            changed = true;
        }
    }
    sim.services.fires = fires;
    if changed {
        assign(sim);
    }
}

#[cfg(test)]
#[path = "traffic_fires_tests.rs"]
mod tests;
