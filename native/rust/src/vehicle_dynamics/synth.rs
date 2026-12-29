//! Car sound made sample by sample: a combustion engine (firing pulses of its cylinders
//! through a virtual gearbox, rough under load) or an electric motor (whine rising with
//! speed), tyres rolling on the road, wind, brakes and skidding tyres. All oscillators
//! keep their phase and every control value glides per sample, so there are no clicks
//! and no loop seam.

use super::spec::Motor;
use std::f32::consts::TAU;

/// Engine speeds (rpm) for smooth gearless electric scaling.
const PETROL_RPM: (f32, f32) = (850.0, 6500.0);
const DIESEL_RPM: (f32, f32) = (750.0, 4300.0);
/// Control values glide over this time (s).
const GLIDE: f32 = 0.06;
/// Electric whine (Hz) per m/s, and the inverter tone's ratio to it.
const WHINE_PER_MS: f32 = 38.0;
const INVERTER: f32 = 3.7;

/// What the car does right now (set every frame).
#[derive(Clone, Copy, Debug, Default)]
pub struct Drive {
    /// Speed (m/s, positive), share of the top speed and throttle 0..1.
    pub speed: f32,
    pub top: f32,
    pub throttle: f32,
    pub braking: bool,
    /// Tyres sliding sideways (m/s) and drive wheels spinning (0..1).
    pub skid: f32,
    pub wheelspin: f32,
    pub airborne: bool,
}

/// A one-pole low-pass filter.
#[derive(Clone, Copy, Debug, Default)]
struct Lp(f32);

impl Lp {
    fn run(&mut self, x: f32, hz: f32, rate: f32) -> f32 {
        let a = 1.0 - (-TAU * hz / rate).exp();
        self.0 += a * (x - self.0);
        self.0
    }
}

#[derive(Clone, Debug)]
pub struct Synth {
    pub motor: Motor,
    pub cylinders: u32,
    rate: f32,
    want: Drive,
    // Gliding control values.
    rpm: f32,
    load: f32,
    speed: f32,
    brake: f32,
    skid: f32,
    // Phases and noise.
    whine: f32,
    squeal: f32,
    screech: f32,
    lfo: f32,
    seed: u32,
    lp: [Lp; 8],
}

impl Synth {
    pub fn new(motor: Motor, cylinders: u32, rate: f32) -> Self {
        Synth {
            motor,
            cylinders: cylinders.max(1),
            rate: rate.max(8000.0),
            want: Drive::default(),
            rpm: idle(motor),
            load: 0.0,
            speed: 0.0,
            brake: 0.0,
            skid: 0.0,
            whine: 0.0,
            squeal: 0.0,
            screech: 0.0,
            lfo: 0.0,
            seed: 0x1234_5678,
            lp: [Lp::default(); 8],
        }
    }

    pub fn set(&mut self, d: Drive) {
        self.want = d;
    }

    /// Smooth gearless electric motor speed (rpm equivalent): rises continuously with speed.
    pub fn target_rpm(&self) -> f32 {
        let (lo, hi) = band(self.motor);
        let d = self.want;
        let s = (d.speed / d.top.max(1.0)).clamp(0.0, 1.2);
        if d.airborne || d.wheelspin > 0.3 {
            return lerp(lo, hi * 0.95, d.throttle.max(d.wheelspin));
        }
        let rpm = lerp(lo, hi * 0.92, s);
        rpm.max(lo + (hi - lo) * 0.15 * d.throttle)
    }

    fn noise(&mut self) -> f32 {
        self.seed ^= self.seed << 13;
        self.seed ^= self.seed >> 17;
        self.seed ^= self.seed << 5;
        (self.seed as f32 / u32::MAX as f32) * 2.0 - 1.0
    }

    /// Fills `out` with mono samples (-1..1).
    pub fn fill(&mut self, out: &mut [f32]) {
        let k = 1.0 - (-1.0 / (GLIDE * self.rate)).exp();
        let want_rpm = self.target_rpm();
        let w = self.want;
        let load_to = if w.airborne {
            0.2
        } else {
            w.throttle.max(w.wheelspin)
        };
        let brake_to = if w.braking && w.speed > 0.8 { 1.0 } else { 0.0 };
        let skid_to = ((w.skid - 1.2) / 4.0)
            .max(w.wheelspin * 0.8)
            .clamp(0.0, 1.0);
        for o in out.iter_mut() {
            self.rpm += (want_rpm - self.rpm) * k * 1.5;
            self.load += (load_to - self.load) * k;
            self.speed += (w.speed - self.speed) * k;
            self.brake += (brake_to - self.brake) * k * 0.6;
            self.skid += (skid_to - self.skid) * k;
            let motor = self.electric();
            *o = (motor + self.road() + self.brakes() + self.tyres()).clamp(-1.0, 1.0);
        }
    }

    /// Electric motor: smooth continuous hum rising with speed, warm sub-tone under load,
    /// silky inverter shimmer, no gear shifts.
    fn electric(&mut self) -> f32 {
        let tone_scale = 0.88 + 0.03 * (self.cylinders as f32).clamp(2.0, 8.0);
        let f = (48.0 + self.speed * WHINE_PER_MS) * tone_scale;
        self.whine = (self.whine + f / self.rate).fract();
        let p = self.whine * TAU;
        let sub = (0.5 * p).sin() * (0.20 + 0.35 * self.load);
        let raw = p.sin() + 0.28 * (2.0 * p).sin() + 0.08 * (INVERTER * p).sin();
        let body = self.lp[1].run(
            raw + sub,
            900.0 + 1400.0 * self.load + self.speed * 45.0,
            self.rate,
        );
        let level = 0.014 + 0.065 * self.load + 0.025 * (self.speed / 20.0).min(1.0);
        let n = self.noise();
        let air = self.lp[2].run(n, 260.0, self.rate) * 0.25 * self.load;
        level * body + air * 0.08
    }

    /// Tyres on the road and wind: rumbling noise that brightens with speed.
    fn road(&mut self) -> f32 {
        let s = self.speed;
        if s < 0.05 {
            return 0.0;
        }
        let n = self.noise();
        let rumble = self.lp[3].run(n, 120.0 + s * 18.0, self.rate);
        let low = self.lp[4].run(n, 1800.0, self.rate);
        let wind = (n - low) * ((s - 12.0) / 20.0).clamp(0.0, 1.0);
        let level = (s / 22.0).min(1.3).powf(1.2);
        level * (rumble * 0.35 + wind * 0.05)
    }

    /// Brake pads: a soft hiss while braking, a faint squeal in the last metres.
    fn brakes(&mut self) -> f32 {
        if self.brake < 1e-3 {
            return 0.0;
        }
        let n = self.noise();
        let hi = self.lp[5].run(n, 2600.0, self.rate);
        let lo = self.lp[6].run(n, 900.0, self.rate);
        let hiss = (hi - lo) * 0.18 * (self.speed / 15.0).min(1.0);
        self.squeal = (self.squeal + 2350.0 / self.rate).fract();
        let near_stop = (1.0 - self.speed / 2.5).clamp(0.0, 1.0) * (self.speed / 0.6).min(1.0);
        self.brake * (hiss + 0.012 * near_stop * (self.squeal * TAU).sin())
    }

    /// Skidding tyres: a wavering screech.
    fn tyres(&mut self) -> f32 {
        if self.skid < 1e-3 {
            return 0.0;
        }
        self.lfo = (self.lfo + 7.0 / self.rate).fract();
        let wobble = 1.0 + 0.04 * (self.lfo * TAU).sin();
        self.screech = (self.screech + 1050.0 * wobble / self.rate).fract();
        let n = self.noise();
        let band = self.lp[7].run(n, 1400.0, self.rate);
        self.skid * 0.12 * ((self.screech * TAU).sin() * 0.6 + band * 0.8)
    }
}

fn band(m: Motor) -> (f32, f32) {
    match m {
        Motor::Diesel => DIESEL_RPM,
        _ => PETROL_RPM,
    }
}

fn idle(m: Motor) -> f32 {
    band(m).0
}

fn lerp(a: f32, b: f32, t: f32) -> f32 {
    a + (b - a) * t.clamp(0.0, 1.2)
}
