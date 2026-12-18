//! A few 3D voices for the nearest AI cars: which car each voice follows.
//! A voice keeps its car while that car stays in reach and among the near ones, so voices
//! don't hop between cars every update.

/// Cars slower than this (m/s) stay silent (waiting at a light: the electric drive is quiet).
pub const MIN_SPEED: f32 = 0.8;

/// New assignment of `slots` voices (`current[i]` = car index or -1) to the cars at
/// `pos` (x, z pairs) with speeds `speed`, for a listener at `(lx, lz)` and the reach `reach`.
pub fn assign_voices(
    current: &[i32],
    pos: &[(f32, f32)],
    speed: &[f32],
    listener: (f32, f32),
    reach: f32,
) -> Vec<i32> {
    let slots = current.len();
    let dist2 = |i: usize| (pos[i].0 - listener.0).powi(2) + (pos[i].1 - listener.1).powi(2);
    let mut near: Vec<(f32, usize)> = (0..pos.len().min(speed.len()))
        .filter(|&i| speed[i].abs() >= MIN_SPEED && dist2(i) <= reach * reach)
        .map(|i| (dist2(i), i))
        .collect();
    near.sort_by(|a, b| a.0.total_cmp(&b.0));
    // Keep a car if it is still among the nearest `slots + 1` (a little slack = hysteresis).
    let keep: Vec<usize> = near.iter().take(slots + 1).map(|&(_, i)| i).collect();
    let mut out: Vec<i32> = current
        .iter()
        .map(|&c| {
            if c >= 0 && keep.contains(&(c as usize)) {
                c
            } else {
                -1
            }
        })
        .collect();
    for &(_, car) in near.iter().take(slots) {
        if out.contains(&(car as i32)) {
            continue;
        }
        if let Some(free) = out.iter().position(|&c| c < 0) {
            out[free] = car as i32;
        }
    }
    out
}
