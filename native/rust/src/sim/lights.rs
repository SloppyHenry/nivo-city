//! Traffic light state for vehicles like `TrafficPhaseModel.vehicle_light` (src/world/traffic/
//! traffic_phase_model.gd). The cycle time per junction is still kept by the
//! `TrafficLightController` (pedestrians, visuals); Rust receives it every step.

/// `TrafficPhaseModel.Light`.
#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum Light {
    Red = 0,
    Yellow = 1,
    Green = 2,
}

/// Ampelzeiten (`TrafficTiming`).
#[derive(Clone, Copy, Debug)]
pub struct Timing {
    pub green: f64,
    pub yellow: f64,
    pub all_red: f64,
}

impl Default for Timing {
    fn default() -> Self {
        Self {
            green: 12.0,
            yellow: 2.5,
            all_red: 2.0,
        }
    }
}

#[derive(Default, Clone, Debug)]
pub struct Lights {
    pub timing: Timing,
    /// Per vehicle light: junction and axis (0 = NS, 1 = EW).
    pub approach_intersection: Vec<i32>,
    pub approach_axis: Vec<i32>,
    /// Cycle time per junction.
    pub times: Vec<f64>,
}

impl Lights {
    /// Light state of vehicle light `approach`.
    pub fn vehicle(&self, approach: i32) -> Light {
        let a = approach as usize;
        if a >= self.approach_intersection.len() {
            return Light::Green; // without light control nobody stops (as with traffic == null)
        }
        let time = self.times[self.approach_intersection[a] as usize];
        vehicle_light(&self.timing, time, self.approach_axis[a])
    }
}

/// Light state of axis `axis` at cycle time `time`.
pub fn vehicle_light(t: &Timing, time: f64, axis: i32) -> Light {
    let half = t.green + t.yellow + t.all_red;
    let first = time < half;
    let tin = if first { time } else { time - half };
    let step = if tin < t.green {
        0
    } else if tin < t.green + t.yellow {
        1
    } else {
        2
    };
    // NS has green in the first half, EW in the second.
    if (axis == 0) != first {
        return Light::Red;
    }
    match step {
        0 => Light::Green,
        1 => Light::Yellow,
        _ => Light::Red,
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn cycle_order() {
        let t = Timing::default();
        assert_eq!(vehicle_light(&t, 0.0, 0), Light::Green);
        assert_eq!(vehicle_light(&t, 0.0, 1), Light::Red);
        assert_eq!(vehicle_light(&t, 13.0, 0), Light::Yellow);
        assert_eq!(vehicle_light(&t, 15.0, 0), Light::Red);
        assert_eq!(vehicle_light(&t, 16.5, 1), Light::Green);
        assert_eq!(vehicle_light(&t, 29.0, 1), Light::Yellow);
        assert_eq!(vehicle_light(&t, 31.0, 1), Light::Red);
    }
}
