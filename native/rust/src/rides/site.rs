//! One big wheel on the map: runs by itself and stops for people, or as its operator wants.

use serde_json::{Value, json};

use super::plan::Plan;
use super::wheel::Wheel;

/// The desk is worked from this close (m).
const REACH: f64 = 3.0;
/// The doors stay open at least so long, and at most so long while somebody is in them (s).
const DWELL_S: f64 = 9.0;
const DWELL_MAX_S: f64 = 25.0;
/// After its last hand the desk keeps the wheel so long (s), then it runs by itself again.
const HAND_S: f64 = 150.0;
/// The announcement (s).
const TALK_S: f64 = 6.0;
/// Light programs.
const LIGHTS: u8 = 8;
/// After a stop the wheel turns on by at least this share of a cabin before it stops again.
const TURN_ON: f64 = 0.6;
const FAR: &str = "Dafür bist du zu weit weg";
const UNKNOWN: &str = "Das gibt es hier nicht";
const LATCHED: &str = "Der Not-Halt ist noch gedrückt";
const NOT_YET: &str = "Dafür muss eine Kabine am Steig stehen";

pub struct Site {
    pub plan: Plan,
    pub wheel: Wheel,
    /// Lever, 0 = slowest.
    pub lever: usize,
    pub barriers: bool,
    pub light: u8,
    pub music: bool,
    talk: f64,
    /// Seconds the desk still has the say, and whether it wants the wheel to stand.
    hand: f64,
    held: bool,
    /// Seconds the doors have been open.
    open_for: f64,
    last_stop: f64,
    changed: bool,
}

impl Site {
    pub fn new(plan: Plan) -> Self {
        let lever = 1.min(plan.speeds.len().saturating_sub(1));
        let mut out = Self {
            plan,
            wheel: Wheel::default(),
            lever,
            barriers: true,
            light: 0,
            music: true,
            talk: 0.0,
            hand: 0.0,
            held: false,
            open_for: 0.0,
            last_stop: 0.0,
            changed: true,
        };
        out.wheel.run(out.speed());
        out
    }

    fn speed(&self) -> f64 {
        self.plan.speeds.get(self.lever).copied().unwrap_or(0.0)
    }

    pub fn take_changed(&mut self) -> bool {
        std::mem::take(&mut self.changed)
    }

    /// Steps the ride; `people` are on foot, in model space.
    pub fn step(&mut self, dt: f64, people: &[[f64; 3]]) {
        let before = (self.wheel.stands(), self.wheel.stop, self.wheel.doors_open);
        self.wheel.advance(&self.plan, dt);
        let talking = self.talk > 0.0;
        self.talk = (self.talk - dt).max(0.0);
        let by_hand = self.hand > 0.0;
        self.hand = (self.hand - dt).max(0.0);
        if by_hand && self.hand == 0.0 {
            self.held = false;
            self.wheel.emergency = false;
            self.barriers = true;
            self.changed = true;
        }
        self.decide(dt, people);
        let after = (self.wheel.stands(), self.wheel.stop, self.wheel.doors_open);
        self.changed |= before != after || talking != (self.talk > 0.0);
    }

    fn decide(&mut self, dt: f64, people: &[[f64; 3]]) {
        if self.wheel.emergency {
            return;
        }
        if self.wheel.stands() && self.wheel.stop.is_none() {
            self.at_rest(dt, people);
        } else if self.wheel.stop.is_none() && !self.held {
            let (at, cabin) = self.wheel.next_stop(&self.plan);
            let fresh = at - self.last_stop > self.plan.step() * TURN_ON;
            if fresh && self.wanted(cabin, people) {
                self.wheel.halt_at(at);
            }
        }
    }

    /// Does somebody want on, or sit in the cabin that comes next?
    fn wanted(&self, cabin: u32, people: &[[f64; 3]]) -> bool {
        people.iter().any(|&p| {
            self.barriers && self.plan.waits(p)
                || self.plan.cabin_at(p, self.wheel.angle) == Some(cabin)
        })
    }

    fn at_rest(&mut self, dt: f64, people: &[[f64; 3]]) {
        if self.held || self.wheel.goal > 0.0 {
            return; // the desk opens, shuts and starts, or it is about to turn on
        }
        if !self.wheel.at_platform(&self.plan) {
            self.leave();
        } else if self.wheel.doors_open {
            self.open_for += dt;
            let between = people.iter().any(|&p| self.in_door(p));
            if self.open_for >= if between { DWELL_MAX_S } else { DWELL_S } {
                self.leave();
            }
        } else if self.wheel.shut() {
            self.wheel.doors_open = true;
            self.open_for = 0.0;
        }
    }

    /// Between cabin and platform.
    fn in_door(&self, p: [f64; 3]) -> bool {
        let z = (p[2] - self.plan.hub[2]).abs();
        (p[0] - self.plan.hub[0]).abs() < 1.3
            && (self.plan.cabin_r - 0.5..self.plan.cabin_r + 1.2).contains(&z)
            && (p[1] - self.plan.platform_y).abs() < 1.2
    }

    /// Shuts the doors and turns on.
    fn leave(&mut self) {
        self.wheel.doors_open = false;
        self.last_stop = self.wheel.angle;
        self.wheel.run(self.speed());
    }

    /// Somebody at `at` works the switch `name`; "" or the reason why not.
    pub fn work(&mut self, name: &str, at: [f64; 3]) -> &'static str {
        let Some(switch) = self.plan.switches.iter().find(|s| s.name == name) else {
            return UNKNOWN;
        };
        let way = [0, 1, 2].map(|i| at[i] - switch.at[i]);
        if way[0].hypot(way[2]) > REACH || way[1].abs() > REACH {
            return FAR;
        }
        let refused = self.switch(name);
        if refused.is_empty() {
            self.hand = HAND_S;
            self.changed = true;
        }
        refused
    }

    fn switch(&mut self, name: &str) -> &'static str {
        let moves = matches!(name, "start" | "stopp" | "sicherung");
        if moves && self.wheel.emergency {
            return LATCHED;
        }
        match name {
            "start" => {
                self.held = false;
                self.leave();
            }
            "stopp" => {
                self.held = true;
                if !self.wheel.stands() {
                    let (at, _) = self.wheel.next_stop(&self.plan);
                    self.wheel.halt_at(at);
                } else {
                    self.wheel.run(0.0);
                }
            }
            "tempo" => {
                self.lever = (self.lever + 1) % self.plan.speeds.len().max(1);
                if self.wheel.goal > 0.0 {
                    self.wheel.goal = self.speed();
                }
            }
            "nothalt" => self.emergency(),
            "sicherung" => {
                if !self.wheel.at_platform(&self.plan) || self.wheel.stop.is_some() {
                    return NOT_YET;
                }
                self.held = true;
                self.wheel.run(0.0);
                self.open_for = 0.0;
                self.wheel.doors_open = !self.wheel.doors_open;
            }
            "schranke" => self.barriers = !self.barriers,
            "licht" => self.light = (self.light + 1) % LIGHTS,
            "musik" => self.music = !self.music,
            "durchsage" => self.talk = TALK_S,
            _ => return UNKNOWN,
        }
        ""
    }

    /// Pressed it brakes at once wherever the wheel is; released it waits for the start.
    fn emergency(&mut self) {
        self.wheel.emergency = !self.wheel.emergency;
        self.wheel.run(0.0);
        self.held = true;
    }

    pub fn view(&self) -> Value {
        json!({
            "rad": self.wheel, "stufe": self.lever, "schranken": self.barriers,
            "licht": self.light, "musik": self.music, "durchsage": self.talk > 0.0,
            "angehalten": self.held,
        })
    }
}
