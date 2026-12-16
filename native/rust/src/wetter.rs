//! Weather of the city as a pure function of the game clock: rain and fog
//! density follow from the game seconds alone, so server and every client
//! show the same weather without sending it. One game hour = 60 real seconds,
//! the clock starts at 21:00 (see `SaveGame.clock_hours`).

use godot::prelude::*;

/// Game seconds per game hour.
const HOUR: f64 = 60.0;
/// Hour of day at game second 0.
const START_HOUR: f64 = 21.0;
/// Length of one weather cell in game hours (fronts change about this often).
const FRONT_HOURS: f64 = 5.0;
/// Noise value from which it starts to rain, and from which it rains fully.
const RAIN_FROM: f64 = 0.6;
const RAIN_FULL: f64 = 0.82;

/// Weather at one moment: rain 0..1, fog factor around 1 (0.7 clear .. 1.6 dense).
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct Weather {
    pub rain: f64,
    pub fog: f64,
}

fn hash(n: i64, seed: u32) -> f64 {
    let mut x = (n as u64).wrapping_mul(0x9E37_79B9_7F4A_7C15)
        ^ u64::from(seed).wrapping_mul(0xBF58_476D_1CE4_E5B9);
    x ^= x >> 31;
    x = x.wrapping_mul(0x94D0_49BB_1331_11EB);
    x ^= x >> 29;
    (x >> 11) as f64 / (1u64 << 53) as f64
}

/// Smooth value noise over time (0..1).
fn noise(t: f64, seed: u32) -> f64 {
    let i = t.floor();
    let f = t - i;
    let u = f * f * (3.0 - 2.0 * f);
    let a = hash(i as i64, seed);
    let b = hash(i as i64 + 1, seed);
    a + (b - a) * u
}

fn smoothstep(a: f64, b: f64, x: f64) -> f64 {
    let t = ((x - a) / (b - a)).clamp(0.0, 1.0);
    t * t * (3.0 - 2.0 * t)
}

/// Hour of day (0..24) at [seconds].
pub fn hour_of(seconds: f64) -> f64 {
    (START_HOUR + seconds / HOUR).rem_euclid(24.0)
}

/// Weather at game second [seconds] for world seed [seed].
pub fn weather_at(seconds: f64, seed: u32) -> Weather {
    let fronts = seconds.max(0.0) / (HOUR * FRONT_HOURS);
    let n = noise(fronts, seed) * 0.75 + noise(fronts * 2.7 + 13.0, seed ^ 0x5A5A) * 0.25;
    let rain = smoothstep(RAIN_FROM, RAIN_FULL, n);
    // Fog: densest in the small hours (around 4:00), clearest in the afternoon.
    let h = hour_of(seconds);
    let night = 0.5 + 0.5 * ((h - 4.0) / 24.0 * std::f64::consts::TAU).cos();
    let drift = noise(fronts * 1.6 + 7.0, seed ^ 0xF00D);
    let fog = 0.7 + 0.5 * night + 0.25 * drift + 0.2 * rain;
    Weather {
        rain,
        fog: fog.clamp(0.7, 1.6),
    }
}

/// Static interface for GDScript (`ClassDB.class_call_static`).
#[derive(GodotClass)]
#[class(no_init, base = RefCounted)]
pub struct WeatherNative;

#[godot_api]
impl WeatherNative {
    /// x = rain 0..1, y = fog factor (0.7..1.6) at game second [seconds].
    #[func]
    fn at(seconds: f64, seed: i64) -> Vector2 {
        let w = weather_at(seconds, seed as u32);
        Vector2::new(w.rain as f32, w.fog as f32)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn same_time_same_weather() {
        assert_eq!(weather_at(1234.5, 7), weather_at(1234.5, 7));
    }

    #[test]
    fn values_stay_in_range() {
        for i in 0..20_000 {
            let w = weather_at(f64::from(i) * 7.3, 3);
            assert!((0.0..=1.0).contains(&w.rain));
            assert!((0.7..=1.6).contains(&w.fog));
        }
    }

    #[test]
    fn it_rains_sometimes_but_not_always() {
        let n: u32 = 5_000;
        let wet = (0..n)
            .filter(|i| weather_at(f64::from(*i) * 30.0, 1).rain > 0.5)
            .count();
        assert!(
            wet > (n / 50) as usize && wet < (n / 2) as usize,
            "rain share {wet}/{n}"
        );
    }

    #[test]
    fn rain_changes_smoothly() {
        let mut last = weather_at(0.0, 2).rain;
        for i in 1..10_000 {
            let r = weather_at(f64::from(i), 2).rain;
            assert!((r - last).abs() < 0.08, "jump at {i}");
            last = r;
        }
    }

    #[test]
    fn fog_densest_in_small_hours() {
        // Game second 420 = 04:00, 1080 = 15:00 (start 21:00).
        assert!((hour_of(420.0) - 4.0).abs() < 1e-9);
        let small: f64 = (0..50)
            .map(|d| weather_at(420.0 + f64::from(d) * 1440.0, 4).fog)
            .sum();
        let day: f64 = (0..50)
            .map(|d| weather_at(1080.0 + f64::from(d) * 1440.0, 4).fog)
            .sum();
        assert!(small > day);
    }
}
