//! Car sound made sample by sample: tyres on the road and wind, and under them the warm, low
//! hum of an electric motor that swells with the throttle and steps back at a steady speed.
//! No whistling tones: nothing the motor makes lies far above 1 kHz. All oscillators keep
//! their phase and every control value glides per sample, so there are no clicks and no loop
//! seam.

use super::spec::Motor;
use std::f32::consts::TAU;

/// Speed and tyres glide over this time (s), the hum of the motor more slowly.
const GLIDE: f32 = 0.06;
const SWELL: f32 = 0.16;
/// Pitch of the hum: at walking pace (Hz), what is added at most, and the speed (m/s) at which
/// it has taken 63 % of that. It flattens out, so fast driving stays low as well.
const HUM_HZ: f32 = 52.0;
const HUM_RISE: f32 = 230.0;
const HUM_SPEED: f32 = 28.0;
/// Loudness of the hum and the share left at a steady speed.
const HUM: f32 = 0.066;
const HUM_REST: f32 = 0.12;
/// Loudness of the bands of [`Bands`] on the road.
const ROLL: [f32; 3] = [0.047, 0.029, 0.008];
const WIND: f32 = 0.013;
const RUB: f32 = 0.006;
const SKID: f32 = 0.075;

/// What the car does right now (set every frame).
#[derive(Clone, Copy, Debug, Default)]
pub struct Drive {
    /// Speed (m/s, positive) and throttle 0..1.
    pub speed: f32,
    pub throttle: f32,
    pub braking: bool,
    /// Tyres sliding sideways (m/s) and drive wheels spinning (0..1).
    pub skid: f32,
    pub wheelspin: f32,
    pub airborne: bool,
}

/// White noise cut to a band, with the effective value 1.
#[derive(Clone, Copy, Debug)]
struct Band {
    seed: u32,
    /// Shares of the two low-passes (upper edge) and of the high-pass (lower edge).
    hi: f32,
    lo: f32,
    state: [f32; 3],
    gain: f32,
}

impl Band {
    fn new(seed: u32, lo: f32, hi: f32, rate: f32) -> Self {
        let part = |hz: f32| 1.0 - (-TAU * hz / rate).exp();
        let mut b = Band {
            seed,
            hi: part(hi),
            lo: part(lo),
            state: [0.0; 3],
            gain: 1.0,
        };
        // Measured once instead of derived, so it holds for every rate.
        let n = rate as usize;
        let power: f32 = (0..n).map(|_| b.next().powi(2)).sum::<f32>() / n as f32;
        b.gain = power.max(1e-12).sqrt().recip();
        b
    }

    fn next(&mut self) -> f32 {
        self.seed ^= self.seed << 13;
        self.seed ^= self.seed >> 17;
        self.seed ^= self.seed << 5;
        let white = (self.seed as f32 / u32::MAX as f32) * 2.0 - 1.0;
        let [a, b, low] = &mut self.state;
        *a += self.hi * (white - *a);
        *b += self.hi * (*a - *b);
        *low += self.lo * (*b - *low);
        (*b - *low) * self.gain
    }
}

/// The noises of one side; both sides also share a pair, so the car stays in the middle.
#[derive(Clone, Debug)]
struct Bands {
    roll: [Band; 3],
    wind: Band,
    rub: Band,
    skid: Band,
}

impl Bands {
    fn new(seed: u32, rate: f32) -> Self {
        let band = |k: u32, lo, hi| Band::new(seed.wrapping_mul(2 * k + 3) | 1, lo, hi, rate);
        Bands {
            roll: [
                band(0, 45.0, 130.0),
                band(1, 150.0, 380.0),
                band(2, 400.0, 900.0),
            ],
            wind: band(3, 220.0, 600.0),
            rub: band(4, 300.0, 1000.0),
            skid: band(5, 220.0, 700.0),
        }
    }
}

#[derive(Clone, Debug)]
pub struct Synth {
    pub motor: Motor,
    rate: f32,
    /// Pitch of this car: small and light ones hum a little higher.
    voice: f32,
    want: Drive,
    // Gliding control values.
    load: f32,
    speed: f32,
    brake: f32,
    skid: f32,
    ground: f32,
    /// Phases of the hum: two voices slightly apart and a shimmer (0..1).
    phase: [f32; 3],
    /// Seconds since the start, for the slow swaying of the noises.
    time: f32,
    shared: [Band; 2],
    sides: [Bands; 2],
}

impl Synth {
    pub fn new(motor: Motor, cylinders: u32, rate: f32) -> Self {
        let rate = rate.max(8000.0);
        Synth {
            motor,
            rate,
            voice: 1.09 - 0.018 * (cylinders as f32).clamp(2.0, 8.0),
            want: Drive::default(),
            load: 0.0,
            speed: 0.0,
            brake: 0.0,
            skid: 0.0,
            ground: 1.0,
            phase: [0.0; 3],
            time: 0.0,
            shared: [
                Band::new(0x1234_5671, 45.0, 130.0, rate),
                Band::new(0x2345_6781, 150.0, 380.0, rate),
            ],
            sides: [Bands::new(0x3456_7891, rate), Bands::new(0x4567_8911, rate)],
        }
    }

    pub fn set(&mut self, d: Drive) {
        self.want = d;
    }

    /// Pitch of the hum (Hz) at `speed` m/s: rises all the way, without gears.
    pub fn hum_hz(&self, speed: f32) -> f32 {
        (HUM_HZ + HUM_RISE * (1.0 - (-speed / HUM_SPEED).exp())) * self.voice
    }

    /// Fills `out` with frames (left, right), each -1..1.
    pub fn fill(&mut self, out: &mut [[f32; 2]]) {
        let share = |s: f32, rate: f32| 1.0 - (-1.0 / (s * rate)).exp();
        let (k, swell) = (share(GLIDE, self.rate), share(SWELL, self.rate));
        let w = self.want;
        let load_to = w.throttle.max(w.wheelspin).clamp(0.0, 1.0);
        let load_to = if w.airborne { 0.3 * load_to } else { load_to };
        let brake_to = if w.braking { 1.0 } else { 0.0 };
        let skid_to = ((w.skid - 1.2) / 4.0)
            .max(w.wheelspin * 0.8)
            .clamp(0.0, 1.0);
        let ground_to = if w.airborne { 0.0 } else { 1.0 };
        for o in out.iter_mut() {
            self.load += (load_to - self.load) * swell;
            self.brake += (brake_to - self.brake) * swell;
            self.speed += (w.speed - self.speed) * k;
            self.skid += (skid_to - self.skid) * k;
            self.ground += (ground_to - self.ground) * k;
            self.time = (self.time + 1.0 / self.rate) % 3600.0;
            let hum = self.hum();
            let road = self.road();
            *o = road.map(|v| (hum + v).clamp(-1.0, 1.0));
        }
    }

    /// The motor: low tones that follow throttle and recuperation, silent at a standstill.
    fn hum(&mut self) -> f32 {
        let s = self.speed;
        let f = self.hum_hz(s);
        for (p, by) in self.phase.iter_mut().zip([1.0, 1.006, 4.02]) {
            *p = (*p + f * by / self.rate).fract();
        }
        let [a, b, c] = self.phase.map(|p| p * TAU);
        let body = 0.8 * a.sin() + 0.3 * (2.0 * a).sin() + 0.1 * (3.0 * a).sin();
        let second = 0.32 * b.sin() + 0.1 * (2.0 * b).sin();
        let shimmer = 0.05 * c.sin() * (1.0 - s / 26.0).max(0.0);
        let work = self.load.max(0.45 * self.brake * (s / 12.0).min(1.0));
        let moving = (s / 0.8).clamp(0.0, 1.0);
        HUM * moving * (HUM_REST + (1.0 - HUM_REST) * work) * (body + second + shimmer)
    }

    /// Tyres, wind, brake pads and sliding tyres for both sides.
    fn road(&mut self) -> [f32; 2] {
        let s = self.speed;
        if s < 0.02 && self.skid < 1e-3 {
            return [0.0; 2];
        }
        let t = self.time;
        let sway = |a: f32, b: f32| 0.5 * ((TAU * a * t).sin() + (TAU * b * t).sin());
        let level = (s / 22.0).min(1.35) * self.ground;
        let low = level * ROLL[0] * (1.0 + 0.2 * sway(0.83, 0.31));
        let mid = level * ROLL[1] * (1.0 + 0.2 * sway(0.47, 0.19));
        let high = level * level * ROLL[2];
        let gust = ((s - 13.0) / 18.0).clamp(0.0, 1.0) * WIND * (1.0 + 0.4 * sway(0.23, 0.09));
        let rub = self.brake * RUB * (s / 15.0).min(1.0) * self.ground;
        // Rubber that grips and lets go: a rough, low scrape instead of a tone.
        let rough = 0.75 + 0.25 * (TAU * 13.0 * t).sin() * (TAU * 1.7 * t).sin();
        let slide = self.skid * SKID * rough * self.ground;
        let common = self.shared.each_mut().map(Band::next);
        self.sides.each_mut().map(|b| {
            low * (0.75 * common[0] + 0.65 * b.roll[0].next())
                + mid * (0.75 * common[1] + 0.65 * b.roll[1].next())
                + high * b.roll[2].next()
                + gust * b.wind.next()
                + rub * b.rub.next()
                + slide * b.skid.next()
        })
    }
}
