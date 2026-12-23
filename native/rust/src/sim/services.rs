//! Emergency calls from the street: an ambulance for somebody knocked out (they stay down
//! until it has come), the police for players racing again and again
//! ([`super::speeding`]). The cars are the traffic's ([`super::traffic_services`]); the host
//! carries the open calls over ([`Services::calls`]) and the cars back
//! ([`Services::set_units`]).

use super::crowd::Crowd;
use super::crowd_hit::Phase;
use super::street_events::dist;
use super::wishes::{Outcome, State};

/// Kinds of units, as bits in `TrafficCodec`: ambulance and police.
pub const AMBULANCE: u8 = 1;
pub const POLICE: u8 = 2;
/// Fire brigade, called by the traffic itself ([`super::traffic_fires`]).
pub const FIRE: u8 = 3;

#[derive(Clone, Debug)]
pub struct Call {
    pub unit: u8,
    pub at: [f32; 2],
    /// Walker indices waiting for the ambulance; player the police is after.
    pub victims: Vec<usize>,
    pub player: String,
    /// Seconds since the call, at the scene, and with the player stopped.
    pub age: f32,
    pub there: f32,
}

/// A car on its way: unit, place, arrived.
pub type Unit = (u8, [f32; 2], bool);

#[derive(Default, Clone, Debug)]
pub struct Services {
    pub calls: Vec<Call>,
    pub units: Vec<Unit>,
}

/// Further victims this near (m) belong to the same call.
const SAME: f32 = 30.0;
/// Without a car on the way after this long (s) nobody comes.
const ANSWER: f32 = 4.0;
/// Longest wait for the ambulance (s), and treatment on the spot (s).
const WAIT: f32 = 75.0;
const TREAT: f32 = 6.0;
/// The chase ends after this long (s).
const CHASE: f32 = 120.0;
/// Caught: police this near (m), slower than this (m/s), for this long (s).
const CATCH: f32 = 20.0;
const SLOW: f32 = 2.5;
const CATCH_TIME: f32 = 1.5;
/// Fine: from, plus per offence.
const FINE: (i64, i64) = (60, 30);

impl Services {
    fn unit(&self, kind: u8) -> Option<Unit> {
        self.units.iter().copied().find(|u| u.0 == kind)
    }

    /// Cars the traffic has on the way (one per kind).
    pub fn set_units(&mut self, units: Vec<Unit>) {
        self.units = units;
    }
}

/// Person `i` was knocked out; an ambulance comes if anybody plays here at all.
pub fn down(c: &mut Crowd, i: usize) {
    if c.wishes.players.is_empty() {
        return;
    }
    let at = c.walkers[i].pos;
    let calls = &mut c.services.calls;
    match calls.iter_mut().find(|k| k.unit == AMBULANCE) {
        Some(k) if dist(k.at, at) < SAME => k.victims.push(i),
        Some(_) => {}
        None => calls.push(call(AMBULANCE, at, vec![i], String::new())),
    }
}

fn call(unit: u8, at: [f32; 2], victims: Vec<usize>, player: String) -> Call {
    Call {
        unit,
        at,
        victims,
        player,
        age: 0.0,
        there: 0.0,
    }
}

/// One step: new offences, victims wait, the police catches up.
pub fn step(c: &mut Crowd, dt: f32) {
    let chased = c.services.calls.iter().any(|k| k.unit == POLICE);
    for p in &mut c.wishes.players {
        let speed = if p.mode == super::wishes::DRIVING {
            p.speed
        } else {
            0.0
        };
        if p.speeding.step(speed, dt) && !chased {
            let k = call(POLICE, p.at, Vec::new(), p.id.clone());
            c.services.calls.push(k);
            let text = "Die Polizei ist hinter dir her. Halt an!";
            tell(&mut c.wishes.out, &p.id, State::Taken, (0, 0, 0), text);
            break;
        }
    }
    let mut calls = std::mem::take(&mut c.services.calls);
    calls.retain_mut(|k| {
        k.age += dt;
        let unit = c.services.unit(k.unit);
        if unit.is_none() && k.age > ANSWER {
            return false;
        }
        if k.unit == AMBULANCE {
            treat(c, k, unit, dt)
        } else {
            chase(c, k, unit, dt)
        }
    });
    c.services.calls = calls;
}

/// Victims stay down until the ambulance has looked after them.
fn treat(c: &mut Crowd, k: &mut Call, unit: Option<Unit>, dt: f32) -> bool {
    if unit.is_some_and(|u| u.2) {
        k.there += dt;
    }
    k.victims
        .retain(|&i| matches!(c.walkers[i].hit.phase, Phase::Out(_)));
    if k.there > TREAT || k.age > WAIT || k.victims.is_empty() {
        return false;
    }
    for &i in &k.victims {
        c.walkers[i].hit.stay_down();
    }
    true
}

/// The police follows the player until they stop or got away.
fn chase(c: &mut Crowd, k: &mut Call, unit: Option<Unit>, dt: f32) -> bool {
    let out = &mut c.wishes.out;
    let Some(p) = c.wishes.players.iter_mut().find(|p| p.id == k.player) else {
        return k.age < CHASE;
    };
    k.at = p.at;
    let near = unit.is_some_and(|u| dist(u.1, p.at) < CATCH);
    k.there = if near && p.speed < SLOW {
        k.there + dt
    } else {
        0.0
    };
    if k.there > CATCH_TIME {
        let fine = FINE.0 + FINE.1 * p.speeding.count() as i64;
        p.speeding.clear();
        let text = format!("Polizei: Viel zu schnell unterwegs. Das macht {fine} Gelt.");
        tell(out, &k.player, State::Done, (-fine, -4, 1), &text);
        return false;
    }
    if k.age > CHASE {
        p.speeding.clear();
        let text = "Du hast die Polizei abgehängt.";
        tell(out, &k.player, State::Failed, (0, -2, 4), text);
        return false;
    }
    true
}

/// `what`: money, standing, street cred.
fn tell(out: &mut Vec<Outcome>, player: &str, state: State, what: (i64, i64, i64), text: &str) {
    out.push(Outcome {
        player: player.into(),
        person: -1,
        kind: "polizei",
        state,
        money: what.0,
        regard: 0,
        standing: what.1,
        cred: what.2,
        text: text.into(),
        to: None,
    });
}

#[cfg(test)]
#[path = "services_tests.rs"]
mod tests;
