//! Signed distance to the shore: one small picture draws water, bank and glow at any scale.

/// Longer than any map (cells).
const FAR: f32 = 1e6;

/// See [`super::CityMapNative::shore`].
pub fn distance(mask: &[u8], cols: usize, rows: usize, cell: f32, reach: f32) -> Vec<u8> {
    if cols == 0 || rows == 0 || mask.len() != cols * rows {
        return Vec::new();
    }
    let land = sweep(mask, cols, rows, false);
    let water = sweep(mask, cols, rows, true);
    let mut d: Vec<f32> = land.iter().zip(&water).map(|(l, w)| l - w).collect();
    // Cells count from their middle: the shore lies between the last wet and the first dry one.
    for v in &mut d {
        *v = (*v - 0.5 * v.signum()).clamp(-FAR, FAR) * cell;
        *v = v.clamp(-reach, reach);
    }
    for _ in 0..3 {
        d = blur(&d, cols, rows);
    }
    d.iter()
        .map(|v| (128.0 + v / reach * 127.0).round().clamp(0.0, 255.0) as u8)
        .collect()
}

/// Distance (cells) of every cell to the next one that is dry (`wet` false) or wet.
fn sweep(mask: &[u8], cols: usize, rows: usize, wet: bool) -> Vec<f32> {
    let diag = std::f32::consts::SQRT_2;
    let mut d: Vec<f32> = mask
        .iter()
        .map(|m| if (*m != 0) == wet { 0.0 } else { FAR })
        .collect();
    let (w, h) = (cols as isize, rows as isize);
    let steps = [(-1, 0, 1.0), (0, -1, 1.0), (-1, -1, diag), (1, -1, diag)];
    for back in [false, true] {
        for n in 0..cols * rows {
            let i = if back { cols * rows - 1 - n } else { n };
            let (x, y) = ((i % cols) as isize, (i / cols) as isize);
            for (dx, dy, cost) in steps {
                let (dx, dy) = if back { (-dx, -dy) } else { (dx, dy) };
                let (nx, ny) = (x + dx, y + dy);
                if nx >= 0 && ny >= 0 && nx < w && ny < h {
                    d[i] = d[i].min(d[(ny * w + nx) as usize] + cost);
                }
            }
        }
    }
    d
}

fn blur(d: &[f32], cols: usize, rows: usize) -> Vec<f32> {
    let line = |d: &[f32], step: usize, along: usize, i: usize, at: usize| {
        let a = if at > 0 { d[i - step] } else { d[i] };
        let b = if at + 1 < along { d[i + step] } else { d[i] };
        (a + d[i] * 2.0 + b) * 0.25
    };
    let across: Vec<f32> = (0..d.len())
        .map(|i| line(d, 1, cols, i, i % cols))
        .collect();
    (0..d.len())
        .map(|i| line(&across, cols, rows, i, i / cols))
        .collect()
}
