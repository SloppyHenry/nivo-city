//! Polygons into a cell raster (scanline over the cell centers): id of the last polygon
//! holding the center, -1 outside all.

/// Raster frame: size in cells, world position of the corner, cell edge in m.
pub struct Frame {
    pub cols: i32,
    pub rows: i32,
    pub ox: f32,
    pub oz: f32,
    pub cell: f32,
}

pub fn fill(f: &Frame, polys: &[Vec<(f32, f32)>], ids: &[i32]) -> Vec<i32> {
    let mut out = vec![-1i32; (f.cols.max(0) * f.rows.max(0)) as usize];
    if f.cell <= 0.0 {
        return out;
    }
    let mut xs: Vec<f32> = Vec::new();
    for (k, poly) in polys.iter().enumerate() {
        if poly.len() < 3 {
            continue;
        }
        let id = ids.get(k).copied().unwrap_or(k as i32);
        let (zmin, zmax) = poly
            .iter()
            .fold((f32::MAX, f32::MIN), |(a, b), p| (a.min(p.1), b.max(p.1)));
        let r0 = (((zmin - f.oz) / f.cell - 0.5).ceil() as i32).max(0);
        let r1 = (((zmax - f.oz) / f.cell - 0.5).floor() as i32).min(f.rows - 1);
        for row in r0..=r1 {
            let z = f.oz + (row as f32 + 0.5) * f.cell;
            crossings(poly, z, &mut xs);
            for pair in xs.chunks(2) {
                if pair.len() < 2 {
                    break;
                }
                let c0 = (((pair[0] - f.ox) / f.cell - 0.5).ceil() as i32).max(0);
                let c1 = (((pair[1] - f.ox) / f.cell - 0.5).floor() as i32).min(f.cols - 1);
                for col in c0..=c1 {
                    out[(row * f.cols + col) as usize] = id;
                }
            }
        }
    }
    out
}

/// Sorted x of the polygon edges crossing the line z (half-open rule, no double vertices).
fn crossings(poly: &[(f32, f32)], z: f32, xs: &mut Vec<f32>) {
    xs.clear();
    for i in 0..poly.len() {
        let a = poly[i];
        let b = poly[(i + 1) % poly.len()];
        if (a.1 <= z) != (b.1 <= z) {
            xs.push(a.0 + (z - a.1) / (b.1 - a.1) * (b.0 - a.0));
        }
    }
    xs.sort_unstable_by(|a, b| a.total_cmp(b));
}
