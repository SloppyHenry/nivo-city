//! Small vector and angle helpers of the walkers (f32 positions, f64 like GDScript).

pub(super) fn norm(v: [f32; 2]) -> [f32; 2] {
    let l2 = v[0] * v[0] + v[1] * v[1];
    if l2 != 0.0 {
        let l = l2.sqrt();
        [v[0] / l, v[1] / l]
    } else {
        v
    }
}

pub(super) fn len(v: [f32; 2]) -> f32 {
    (v[0] * v[0] + v[1] * v[1]).sqrt()
}

pub(super) fn move_toward(from: f64, to: f64, delta: f64) -> f64 {
    if (to - from).abs() <= delta {
        to
    } else {
        from + (to - from).signum() * delta
    }
}

/// `lerp_angle` as in Godot (f64), result as f32 (node rotation).
pub(super) fn lerp_angle(from: f64, to: f64, w: f64) -> f32 {
    let tau = std::f64::consts::TAU;
    let diff = (to - from) % tau;
    let dist = (2.0 * diff) % tau - diff;
    (from + dist * w) as f32
}
