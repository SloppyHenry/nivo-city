//! Vectors, turns and rays in Godot axes, and how Godot wants a transform in a buffer.

use super::rig::{Basis, Hall, Vec3};

pub fn dot(a: Vec3, b: Vec3) -> f32 {
    a[0] * b[0] + a[1] * b[1] + a[2] * b[2]
}

pub fn mul(b: &Basis, v: Vec3) -> Vec3 {
    std::array::from_fn(|i| b[0][i] * v[0] + b[1][i] * v[1] + b[2][i] * v[2])
}

pub fn add(a: Vec3, b: Vec3, k: f32) -> Vec3 {
    std::array::from_fn(|i| a[i] + b[i] * k)
}

pub fn scale(a: Vec3, k: f32) -> Vec3 {
    a.map(|v| v * k)
}

pub fn cross(a: Vec3, b: Vec3) -> Vec3 {
    std::array::from_fn(|i| {
        let (j, k) = ((i + 1) % 3, (i + 2) % 3);
        a[j] * b[k] - a[k] * b[j]
    })
}

pub fn unit(a: Vec3) -> Vec3 {
    scale(a, 1.0 / dot(a, a).sqrt().max(1e-6))
}

pub fn turned(b: &Basis, pan: f32) -> Basis {
    let (s, c) = pan.sin_cos();
    [mul(b, [c, 0.0, -s]), b[1], mul(b, [s, 0.0, c])]
}

pub fn tilted(b: &Basis, tilt: f32) -> Basis {
    let (s, c) = tilt.sin_cos();
    [b[0], mul(b, [0.0, c, s]), mul(b, [0.0, -s, c])]
}

/// Appends a transform the way a `MultiMesh` buffer wants it: three rows of four.
pub fn push(out: &mut Vec<f32>, b: &Basis, at: Vec3) {
    for i in 0..3 {
        out.extend([b[0][i], b[1][i], b[2][i], at[i]]);
    }
}

/// Where a ray from inside `h` meets its walls: distance and inward normal.
pub fn hit(h: &Hall, from: Vec3, dir: Vec3) -> (f32, Vec3) {
    let mut best = (60.0, [0.0, 1.0, 0.0]);
    for i in 0..3 {
        if dir[i].abs() < 1e-5 {
            continue;
        }
        let wall = if dir[i] > 0.0 { h.max[i] } else { h.min[i] };
        let far = ((wall - from[i]) / dir[i]).max(0.0);
        if far < best.0 {
            let mut n = [0.0; 3];
            n[i] = -dir[i].signum();
            best = (far, n);
        }
    }
    best
}
