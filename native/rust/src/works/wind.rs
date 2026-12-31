//! A wind turbine: the rotor follows the wind of the weather, the nacelle turns into it. Server and
//! clients step the same few numbers, so everybody sees the same rotor.

use serde::Deserialize;

/// Wind (0 to 1) below which it stands still, and above which it stops for the storm.
const CUT_IN: f64 = 0.07;
const CUT_OUT: f64 = 0.92;
/// From this wind on it turns at full speed.
const FULL: f64 = 0.6;
/// Slowest and fastest turning (rad/s): 5 and 13 turns a minute.
const SPEED: [f64; 2] = [0.52, 1.36];
/// Changes of the speed (rad/s²): speeding up, blades out of the wind, brake.
const SPEED_UP: f64 = 0.05;
const COAST: f64 = 0.06;
const BRAKE: f64 = 0.3;
/// Blades turn this fast between their working place and out of the wind (degrees).
const PITCH_S: f64 = 7.0;
const FEATHER: f64 = 88.0;
/// The nacelle turns this fast (rad/s), starts at this much off the wind and stops at that.
const YAW_S: f64 = 0.05;
const YAW_FROM: f64 = 0.16;
const YAW_TO: f64 = 0.01;
/// Metres per second in a full storm, megawatts at full speed.
const STORM_MS: f64 = 27.0;
const POWER_MW: f64 = 2.0;
/// Longest step computed in one go (s).
const PART: f64 = 0.1;

/// Names of the machines of the site that steer it.
#[derive(Clone, Debug, Default, Deserialize)]
pub struct Names {
    #[serde(rename = "anlage")]
    pub main: String,
    #[serde(rename = "bremse")]
    pub brake: String,
    #[serde(rename = "blatt")]
    pub pitch: String,
    #[serde(rename = "gondel")]
    pub yaw: String,
}

/// Where the levers stand.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Levers {
    pub on: bool,
    pub brake: bool,
    pub feather: bool,
    /// 0 follows the wind, 1 turns left, 3 turns right, else it stays.
    pub yaw: i64,
}

#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct Rotor {
    pub angle: f64,
    pub speed: f64,
    pub yaw: f64,
    /// Degrees out of the working place.
    pub pitch: f64,
    pub turning: bool,
}

/// Where the wind comes from at game second `s`, as the turn of a nacelle that faces -z.
pub fn direction(s: f64) -> f64 {
    let s = if s.is_finite() { s } else { 0.0 };
    0.6 + 0.8 * (s / 700.0).sin() + 0.35 * (s / 290.0 + 1.0).sin()
}

fn wrap(a: f64) -> f64 {
    (a + std::f64::consts::PI).rem_euclid(std::f64::consts::TAU) - std::f64::consts::PI
}

fn toward(a: f64, b: f64, most: f64) -> f64 {
    a + (b - a).clamp(-most, most)
}

/// Speed the wind wants (rad/s).
fn wanted(wind: f64, levers: Levers) -> f64 {
    let still = !levers.on || levers.brake || levers.feather;
    if still || !(CUT_IN..=CUT_OUT).contains(&wind) {
        return 0.0;
    }
    let share = ((wind - CUT_IN) / (FULL - CUT_IN)).clamp(0.0, 1.0);
    SPEED[0] + (SPEED[1] - SPEED[0]) * share
}

impl Rotor {
    /// `into` is the turn that faces the wind.
    pub fn step(&mut self, dt: f64, wind: f64, into: f64, levers: Levers) {
        let mut left = if dt.is_finite() {
            dt.clamp(0.0, 60.0)
        } else {
            0.0
        };
        while left > 0.0 {
            let part = left.min(PART);
            self.part(part, wind, into, levers);
            left -= part;
        }
    }

    fn part(&mut self, dt: f64, wind: f64, into: f64, levers: Levers) {
        let goal = wanted(wind, levers);
        let rate = if goal > self.speed {
            SPEED_UP
        } else if levers.brake {
            BRAKE
        } else {
            COAST
        };
        self.speed = toward(self.speed, goal, rate * dt);
        self.angle = (self.angle + self.speed * dt).rem_euclid(std::f64::consts::TAU);
        let out = levers.feather || !levers.on || wind > CUT_OUT;
        self.pitch = toward(self.pitch, if out { FEATHER } else { 0.0 }, PITCH_S * dt);
        match levers.yaw {
            0 => {
                let off = wrap(into - self.yaw);
                self.turning = off.abs() > if self.turning { YAW_TO } else { YAW_FROM };
                if self.turning {
                    self.yaw = wrap(self.yaw + off.clamp(-YAW_S * dt, YAW_S * dt));
                }
            }
            1 => self.yaw = wrap(self.yaw + YAW_S * dt),
            3 => self.yaw = wrap(self.yaw - YAW_S * dt),
            _ => self.turning = false,
        }
    }

    pub fn list(&self) -> [f64; 5] {
        let turning = f64::from(u8::from(self.turning));
        [self.angle, self.speed, self.yaw, self.pitch, turning]
    }

    pub fn from_list(l: &[f64]) -> Rotor {
        let at = |i: usize| l.get(i).copied().filter(|v| v.is_finite()).unwrap_or(0.0);
        Rotor {
            angle: at(0),
            speed: at(1).clamp(0.0, SPEED[1]),
            yaw: wrap(at(2)),
            pitch: at(3).clamp(0.0, FEATHER),
            turning: at(4) > 0.5,
        }
    }
}

/// What the display says: wind (m/s), power (MW), turns a minute.
pub fn values(speed: f64, wind: f64) -> [f64; 3] {
    let share = (speed / SPEED[1]).clamp(0.0, 1.0);
    let turns = speed * 60.0 / std::f64::consts::TAU;
    [wind * STORM_MS, POWER_MW * share.powi(3), turns]
}

#[cfg(test)]
mod tests {
    use super::*;

    const RUN: Levers = Levers {
        on: true,
        brake: false,
        feather: false,
        yaw: 0,
    };

    fn after(s: f64, wind: f64, levers: Levers, mut r: Rotor) -> Rotor {
        for _ in 0..(s * 10.0) as usize {
            r.step(0.1, wind, 0.5, levers);
        }
        r
    }

    #[test]
    fn turns_faster_in_stronger_wind_and_rests_in_calm_and_storm() {
        let speed = |wind| after(120.0, wind, RUN, Rotor::default()).speed;
        assert_eq!(speed(0.05), 0.0);
        assert!(speed(0.1) > 0.5 && speed(0.1) < speed(0.3) && speed(0.3) < speed(0.7));
        assert_eq!(speed(1.0), 0.0);
        assert_eq!(after(60.0, 1.0, RUN, Rotor::default()).pitch, FEATHER);
    }

    #[test]
    fn brake_and_switch_let_it_run_out() {
        let running = after(120.0, 0.6, RUN, Rotor::default());
        let brake = Levers { brake: true, ..RUN };
        assert!(after(2.0, 0.6, brake, running).speed > 0.0, "not at once");
        assert_eq!(after(6.0, 0.6, brake, running).speed, 0.0);
        let off = Levers { on: false, ..RUN };
        assert!(after(6.0, 0.6, off, running).speed > 0.0);
        assert_eq!(after(40.0, 0.6, off, running).speed, 0.0);
    }

    #[test]
    fn the_nacelle_follows_the_wind_or_the_hand() {
        let auto = after(60.0, 0.3, RUN, Rotor::default());
        assert!((auto.yaw - 0.5).abs() < 0.02);
        let hold = after(60.0, 0.3, Levers { yaw: 2, ..RUN }, Rotor::default());
        assert_eq!(hold.yaw, 0.0);
        let left = after(10.0, 0.3, Levers { yaw: 1, ..RUN }, Rotor::default());
        let right = after(10.0, 0.3, Levers { yaw: 3, ..RUN }, Rotor::default());
        assert!((left.yaw - 0.5).abs() < 1e-6 && (right.yaw + 0.5).abs() < 1e-6);
    }

    #[test]
    fn one_long_step_equals_many_short_ones_and_lists_go_there_and_back() {
        let mut long = Rotor::default();
        long.step(30.0, 0.4, 0.5, RUN);
        let short = after(30.0, 0.4, RUN, Rotor::default());
        assert!((long.angle - short.angle).abs() < 1e-6);
        assert_eq!(Rotor::from_list(&long.list()), long);
        assert_eq!(Rotor::from_list(&[f64::NAN]).angle, 0.0);
        assert!((0..9000).all(|s| direction(f64::from(s)).abs() < 1.8));
    }
}
