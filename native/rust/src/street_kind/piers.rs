//! Where the piers of a bridge stand: about every [`SPACING`] m, but not in water or on
//! another street as long as the span stays below [`MAX_SPAN`].

/// Regular pier spacing in m.
pub const SPACING: f32 = 26.0;
/// Longest span without a pier in m; beyond it a pier goes into the water if it must.
pub const MAX_SPAN: f32 = 64.0;

/// Pier stations (m from the bridge start) for a bridge of length `len` whose places every
/// `step` m (index i at `i * step`) are `blocked` (water, street below).
pub fn place(len: f32, step: f32, blocked: &[bool]) -> Vec<f32> {
    let mut out = Vec::new();
    if step <= 0.0 || len <= 0.0 {
        return out;
    }
    let free = |s: f32| {
        let i = (s / step).round() as usize;
        !blocked.get(i).copied().unwrap_or(false)
    };
    let mut last = 0.0f32;
    loop {
        let want = last + SPACING;
        if want > len - SPACING * 0.3 {
            break;
        }
        let hi = (last + MAX_SPAN).min(len - step);
        match nearest_free(want, last + SPACING * 0.4, hi, step, &free) {
            Some(s) => {
                out.push(s);
                last = s;
            }
            None if len - last <= MAX_SPAN => break,
            None => {
                out.push(want);
                last = want;
            }
        }
    }
    out
}

/// Free station nearest to `want` within [lo, hi] on the `step` grid.
fn nearest_free(want: f32, lo: f32, hi: f32, step: f32, free: &dyn Fn(f32) -> bool) -> Option<f32> {
    let n = ((hi - lo) / step).ceil().max(0.0) as i32;
    let base = (want / step).round();
    for k in 0..=n * 2 {
        let off = if k % 2 == 0 { k / 2 } else { -(k / 2 + 1) };
        let s = (base + off as f32) * step;
        if s >= lo && s <= hi && free(s) {
            return Some(s);
        }
    }
    None
}
