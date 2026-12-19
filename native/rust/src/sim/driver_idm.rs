//! Car following after the Intelligent Driver Model (Treiber 2000): each driver
//! accelerates smoothly toward their wanted speed and brakes smoothly for the car ahead
//! or a stop line, depending on the gap, their own speed and how fast they close in.
//! The driver's character ([`super::crowd_traits::driver`]) sets wanted speed, time gap,
//! standstill gap, acceleration and braking. Hard limits (minimum gap, stop line) stay
//! with [`super::driver`], so the model can only make driving gentler, never unsafe.

use super::crowd_traits::Drive;

/// Exponent of the free-road term.
const DELTA: i32 = 4;
/// Strongest braking the model may ask for (m/s²); the hard limits brake harder.
pub const MAX_BRAKE: f64 = 6.0;
/// Gap changes bigger than this (m) in one step mean a different car ahead.
const NEW_LEAD: f64 = 2.5;

/// Acceleration (m/s²) at speed `v` toward wanted speed `v0`, with a free `gap` (m,
/// infinite = nothing ahead) to something closing in at `dv` (m/s, positive = closer).
pub fn accel(v: f64, v0: f64, gap: f64, dv: f64, d: &Drive) -> f64 {
    let free = if v0 > 0.05 {
        1.0 - (v / v0).powi(DELTA)
    } else {
        -1.0
    };
    let mut a = d.accel * free;
    if gap.is_finite() {
        let want = d.gap + (v * d.headway + v * dv / (2.0 * (d.accel * d.brake).sqrt())).max(0.0);
        let s = gap.max(0.05);
        a -= d.accel * (want / s).powi(2);
    }
    a.clamp(-MAX_BRAKE, d.accel)
}

/// How fast (m/s) the car closes in on the one ahead, from the gap now and before.
pub fn closing(gap: f64, last: f64, v: f64, delta: f64) -> f64 {
    if !gap.is_finite() || !last.is_finite() || (gap - last).abs() > NEW_LEAD || delta <= 0.0 {
        return 0.0;
    }
    ((last - gap) / delta).clamp(-v.max(0.0) - 20.0, v.max(0.0))
}

/// Speed the curve of the next piece allows at `rest` m before it, braking comfortably.
pub fn curve(slow: f64, rest: f64, d: &Drive) -> f64 {
    (slow * slow + 2.0 * d.brake * rest.max(0.0)).sqrt()
}

#[cfg(test)]
mod tests {
    use super::super::crowd_traits::driver;
    use super::*;

    /// Following a car that stops: approach without overshooting into it, and stand at
    /// about the standstill gap.
    #[test]
    fn closes_up_to_a_standing_car_gently() {
        let d = driver(3);
        let (mut x, mut v, lead) = (0.0, 12.0, 80.0);
        let dt = 1.0 / 30.0;
        let mut worst: f64 = 0.0;
        for _ in 0..30 * 40 {
            let a = accel(v, 13.0, lead - x, v, &d);
            worst = worst.min(a);
            v = (v + a * dt).max(0.0);
            x += v * dt;
        }
        assert!(
            lead - x > d.gap * 0.8 && lead - x < d.gap + 1.0,
            "gap {}",
            lead - x
        );
        assert!(worst > -MAX_BRAKE, "braked at the limit: {worst}");
    }

    #[test]
    fn free_road_reaches_wanted_speed_smoothly() {
        let d = driver(8);
        let (mut v, dt) = (0.0, 0.1);
        let mut jerk: f64 = 0.0;
        let mut last = accel(v, 10.0, f64::INFINITY, 0.0, &d);
        for _ in 0..400 {
            let a = accel(v, 10.0, f64::INFINITY, 0.0, &d);
            jerk = jerk.max((a - last).abs() / dt);
            last = a;
            v += a * dt;
        }
        assert!((v - 10.0).abs() < 0.2, "{v}");
        assert!(jerk < 3.0, "jerk {jerk}");
    }
}
