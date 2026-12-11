//! Fast native editor kernels:
//! 1. `MapPreviewNative`: sub-millisecond RGBA8 map preview rasterizer for `MapPreview`.
//! 2. `TerrainBrushNative`: fast heightfield brush stamp kernel for `TerrainBrush`.

use godot::prelude::*;

const STEP: f32 = 0.6;
const LEVEL_CORE: f32 = 0.7;

#[derive(GodotClass)]
#[class(no_init, base = RefCounted)]
pub struct MapPreviewNative;

#[godot_api]
impl MapPreviewNative {
    /// Renders an RGBA8 pixel buffer of size `width * height * 4`.
    #[func]
    #[allow(clippy::too_many_arguments)]
    fn render_rgba(
        size: Vector2i,
        bg: Color,
        canal: PackedInt32Array,
        canal_col: Color,
        seg_pts: PackedInt32Array,
        seg_cols: PackedColorArray,
        seg_widths: PackedInt32Array,
        buildings: PackedInt32Array,
        building_col: Color,
        building_r: i32,
        start: Vector2i,
        start_col: Color,
        start_r: i32,
    ) -> PackedByteArray {
        let w = size.x.max(1) as usize;
        let h = size.y.max(1) as usize;
        let mut buf = vec![0u8; w * h * 4];
        fill_all(&mut buf, rgba(bg));

        let c_slice = canal.as_slice();
        if c_slice.len() == 4 {
            fill_rect(
                &mut buf,
                w,
                h,
                c_slice[0],
                c_slice[1],
                c_slice[2],
                c_slice[3],
                rgba(canal_col),
            );
        }

        let pts = seg_pts.as_slice();
        let cols = seg_cols.as_slice();
        let widths = seg_widths.as_slice();
        let n_segs = (pts.len() / 4).min(cols.len()).min(widths.len());
        for i in 0..n_segs {
            let b = i * 4;
            draw_line(
                &mut buf,
                w,
                h,
                pts[b],
                pts[b + 1],
                pts[b + 2],
                pts[b + 3],
                rgba(cols[i]),
                widths[i].max(1),
            );
        }

        let b_pts = buildings.as_slice();
        let b_col = rgba(building_col);
        for pair in b_pts.as_chunks::<2>().0 {
            draw_dot(&mut buf, w, h, pair[0], pair[1], b_col, building_r.max(1));
        }

        draw_dot(
            &mut buf,
            w,
            h,
            start.x,
            start.y,
            rgba(start_col),
            start_r.max(1),
        );
        PackedByteArray::from(buf.as_slice())
    }
}

#[derive(GodotClass)]
#[class(no_init, base = RefCounted)]
pub struct TerrainBrushNative;

#[godot_api]
impl TerrainBrushNative {
    /// Applies a height brush stamp (modes: 0=HEBEN, 1=SENKEN, 2=GLAETTEN, 3=EBNEN, 7=ANGLEICHEN).
    #[func]
    #[allow(clippy::too_many_arguments)]
    fn stamp_heights(
        heights: PackedFloat32Array,
        grid: Vector2i,
        origin: Vector2,
        cell: f32,
        pos: Vector2,
        radius: f32,
        mode: i32,
        strength: f32,
        target: f32,
        limits: Vector2,
        locked: PackedByteArray,
    ) -> PackedFloat32Array {
        let cols = grid.x;
        let rows = grid.y;
        let origin_x = origin.x;
        let origin_z = origin.y;
        let px = pos.x;
        let pz = pos.y;
        let min_h = limits.x;
        let max_h = limits.y;
        let mut out = heights.to_vec();
        let cols_u = cols.max(1) as usize;
        let rows_u = rows.max(1) as usize;
        if out.len() < cols_u * rows_u || radius <= 0.0 || cell <= 0.0 {
            return PackedFloat32Array::from(out.as_slice());
        }
        let cx = ((px - origin_x) / cell).floor() as i32;
        let cz = ((pz - origin_z) / cell).floor() as i32;
        let span = (radius / cell).ceil() as i32 + 1;
        let x0 = (cx - span).max(0);
        let x1 = (cx + span + 1).min(cols);
        let z0 = (cz - span).max(0);
        let z1 = (cz + span + 1).min(rows);
        let src = if mode == 2 { out.clone() } else { Vec::new() };
        let lock_slice = locked.as_slice();
        let level_denom = 1.0 - smoothstep(0.0, 1.0, LEVEL_CORE);

        for iz in z0..z1 {
            for ix in x0..x1 {
                let wx = origin_x + (ix as f32 + 0.5) * cell;
                let wz = origin_z + (iz as f32 + 0.5) * cell;
                let d = ((wx - px).powi(2) + (wz - pz).powi(2)).sqrt();
                if d > radius {
                    continue;
                }
                let idx = (iz as usize) * cols_u + (ix as usize);
                if idx < lock_slice.len() && lock_slice[idx] == 1 {
                    continue;
                }
                let w = 1.0 - smoothstep(0.0, radius, d);
                out[idx] = match mode {
                    0 => (out[idx] + STEP * strength * w).min(max_h),
                    1 => (out[idx] - STEP * strength * w).max(min_h),
                    2 => {
                        let mut avg = 0.0f32;
                        for dz in -1..=1 {
                            for dx in -1..=1 {
                                let nx = (ix + dx).clamp(0, cols - 1) as usize;
                                let nz = (iz + dz).clamp(0, rows - 1) as usize;
                                avg += src[nz * cols_u + nx];
                            }
                        }
                        lerp(out[idx], avg / 9.0, (w * strength).clamp(0.0, 1.0))
                    }
                    3 => lerp(out[idx], target, (w * strength * 1.5).clamp(0.0, 1.0)),
                    7 => lerp(out[idx], target, (w / level_denom).clamp(0.0, 1.0)),
                    _ => out[idx],
                };
            }
        }
        PackedFloat32Array::from(out.as_slice())
    }
}

fn rgba(c: Color) -> [u8; 4] {
    [
        (c.r.clamp(0.0, 1.0) * 255.0).round() as u8,
        (c.g.clamp(0.0, 1.0) * 255.0).round() as u8,
        (c.b.clamp(0.0, 1.0) * 255.0).round() as u8,
        (c.a.clamp(0.0, 1.0) * 255.0).round() as u8,
    ]
}

fn fill_all(buf: &mut [u8], col: [u8; 4]) {
    for px in buf.as_chunks_mut::<4>().0 {
        px.copy_from_slice(&col);
    }
}

#[allow(clippy::too_many_arguments)]
fn fill_rect(buf: &mut [u8], w: usize, h: usize, x0: i32, y0: i32, x1: i32, y1: i32, col: [u8; 4]) {
    let xa = x0.min(x1).clamp(0, w as i32 - 1) as usize;
    let xb = x0.max(x1).clamp(0, w as i32 - 1) as usize;
    let ya = y0.min(y1).clamp(0, h as i32 - 1) as usize;
    let yb = y0.max(y1).clamp(0, h as i32 - 1) as usize;
    for y in ya..=yb {
        for x in xa..=xb {
            let off = (y * w + x) * 4;
            buf[off..off + 4].copy_from_slice(&col);
        }
    }
}

#[allow(clippy::too_many_arguments)]
fn draw_line(
    buf: &mut [u8],
    w: usize,
    h: usize,
    mut x0: i32,
    mut y0: i32,
    x1: i32,
    y1: i32,
    col: [u8; 4],
    radius: i32,
) {
    let dx = (x1 - x0).abs();
    let dy = -(y1 - y0).abs();
    let sx = if x0 < x1 { 1 } else { -1 };
    let sy = if y0 < y1 { 1 } else { -1 };
    let mut err = dx + dy;
    for _ in 0..8192 {
        draw_dot(buf, w, h, x0, y0, col, radius);
        if x0 == x1 && y0 == y1 {
            return;
        }
        let e2 = 2 * err;
        if e2 >= dy {
            err += dy;
            x0 += sx;
        }
        if e2 <= dx {
            err += dx;
            y0 += sy;
        }
    }
}

fn draw_dot(buf: &mut [u8], w: usize, h: usize, cx: i32, cy: i32, col: [u8; 4], r: i32) {
    let r2 = r * r;
    for dy in -r..=r {
        for dx in -r..=r {
            if dx * dx + dy * dy > r2 {
                continue;
            }
            let x = cx + dx;
            let y = cy + dy;
            if x >= 0 && y >= 0 && (x as usize) < w && (y as usize) < h {
                let off = (y as usize * w + x as usize) * 4;
                buf[off..off + 4].copy_from_slice(&col);
            }
        }
    }
}

fn smoothstep(edge0: f32, edge1: f32, x: f32) -> f32 {
    let t = ((x - edge0) / (edge1 - edge0)).clamp(0.0, 1.0);
    t * t * (3.0 - 2.0 * t)
}

fn lerp(a: f32, b: f32, t: f32) -> f32 {
    a + (b - a) * t
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn smoothstep_bounds() {
        assert_eq!(smoothstep(0.0, 1.0, -0.5), 0.0);
        assert_eq!(smoothstep(0.0, 1.0, 0.5), 0.5);
        assert_eq!(smoothstep(0.0, 1.0, 1.5), 1.0);
    }

    #[test]
    fn draw_dot_writes_pixel() {
        let mut buf = vec![0u8; 8 * 8 * 4];
        draw_dot(&mut buf, 8, 8, 4, 4, [255, 0, 128, 255], 1);
        let off = (4 * 8 + 4) * 4;
        assert_eq!(&buf[off..off + 4], &[255, 0, 128, 255]);
    }
}
