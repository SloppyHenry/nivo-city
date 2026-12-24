//! What a desk changes takes time, like on real lamps: heads turn at a limited speed, dimmers,
//! haze and trusses glide. So nobody at a desk can make the light flicker or jump.

use super::desk::Desk;
use super::lamp::State;

/// Turning speed (rad/s); the automatic show stays below it.
const TURN: f32 = 12.0;
/// Changes per second of dimmer and haze, and of the trusses.
const DIM: f32 = 1.2;
const HAZE: f32 = 0.5;
const LIFT: f32 = 0.12;
/// Longer pauses (s) than this between two pictures are a jump anyway.
const PAUSE_S: f32 = 0.5;

#[derive(Clone, Debug)]
pub struct Slew {
    pub bright: f32,
    pub fog: f32,
    pub rig: f32,
    passed: f32,
    heads: Vec<[f32; 2]>,
}

fn toward(from: f32, to: f32, most: f32) -> f32 {
    from + (to - from).clamp(-most, most)
}

impl Slew {
    pub fn new(desk: &Desk) -> Slew {
        Slew {
            bright: desk.hell.unwrap_or(1.0),
            fog: desk.nebel.unwrap_or(0.5),
            rig: desk.rig.unwrap_or(0.0),
            passed: 0.0,
            heads: Vec::new(),
        }
    }

    /// `passed` seconds after the last picture.
    pub fn follow(&mut self, desk: &Desk, passed: f32) {
        let s = passed.clamp(0.0, PAUSE_S);
        let to = Slew::new(desk);
        self.bright = toward(self.bright, to.bright, DIM * s);
        self.fog = toward(self.fog, to.fog, HAZE * s);
        self.rig = toward(self.rig, to.rig, LIFT * s);
        self.passed = passed;
    }

    /// Strength of the beams in the haze, 1 = automatic.
    pub fn haze(&self) -> f32 {
        0.4 + 1.2 * self.fog
    }

    pub fn turn(&mut self, states: &mut [State]) {
        if self.heads.len() == states.len() && self.passed > 0.0 && self.passed < PAUSE_S {
            let most = TURN * self.passed;
            for (s, old) in states.iter_mut().zip(&self.heads) {
                s.pan = toward(old[0], s.pan, most);
                s.tilt = toward(old[1], s.tilt, most);
            }
        }
        self.heads = states.iter().map(|s| [s.pan, s.tilt]).collect();
    }
}
