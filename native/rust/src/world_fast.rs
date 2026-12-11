//! Fast native world-building kernels:
//! 1. `TerrainGenNative`: multi-layer FBM terrain band generator for `TerrainGenerator`.
//! 2. `BlockFinderNative`: planar half-edge face extractor for `BlockFinder`.
//! 3. `FootprintGridNative`: spatial-hashed 2D polygon overlap & point-in-polygon grid for `FootprintGrid`.

use godot::prelude::*;
use std::collections::HashMap;
use std::f64::consts::{PI, TAU};

const HILL_AMP: f32 = 14.0;
const MOUNTAIN_AMP: f32 = 90.0;
const VALLEY_DEPTH: f32 = 18.0;
const SEA: f32 = -1.0;
const GRID_CELL: f32 = 32.0;

// ---------------------------------------------------------------------------
// 1. TerrainGenNative
// ---------------------------------------------------------------------------

#[derive(GodotClass)]
#[class(no_init, base = RefCounted)]
pub struct TerrainGenNative;

#[godot_api]
impl TerrainGenNative {
    /// Generates one band `[z0..z1)` × `[0..cols)` of heights, water and soil.
    #[func]
    #[allow(clippy::too_many_arguments)]
    fn generate_band(
        cols: i32,
        z0: i32,
        z1: i32,
        origin: Vector2,
        cell: f32,
        seed_value: i32,
        params: Vector3, // (hills, mountains, valleys)
        limits: Vector2, // (min_h, max_h)
    ) -> VarDictionary {
        let cols_u = cols.max(0) as usize;
        let rows_u = (z1 - z0).max(0) as usize;
        let n = cols_u * rows_u;
        let mut heights = vec![0.0f32; n];
        let mut water = vec![0u8; n];
        let mut soil = vec![0u8; n];

        let hills = params.x;
        let mountains = params.y;
        let valleys = params.z;
        let min_h = limits.x;
        let max_h = limits.y;

        let s_hill = seed_value.wrapping_mul(31).wrapping_add(1);
        let s_peak = seed_value.wrapping_mul(31).wrapping_add(2);
        let s_val = seed_value.wrapping_mul(31).wrapping_add(3);
        let s_det = seed_value.wrapping_mul(31).wrapping_add(4);
        let s_soil = seed_value.wrapping_mul(31).wrapping_add(5);

        let mut at = 0usize;
        for iz in z0..z1 {
            let wz = origin.y + (iz as f32 + 0.5) * cell;
            for ix in 0..cols {
                let wx = origin.x + (ix as f32 + 0.5) * cell;
                let mut y = fbm2(wx, wz, s_hill, 1.0 / 350.0, 4) * HILL_AMP * hills;
                let m = ((fbm2(wx, wz, s_peak, 1.0 / 900.0, 5) + 0.1) / 0.5).clamp(0.0, 1.3);
                y += m * m * MOUNTAIN_AMP * mountains;
                y += fbm2(wx, wz, s_det, 1.0 / 90.0, 2) * 1.5 * (hills + mountains);
                let ridge = 1.0 - fbm2(wx, wz, s_val, 1.0 / 1100.0, 3).abs() * 2.0;
                y -= ridge.max(0.0).powi(3) * VALLEY_DEPTH * valleys;
                y = y.clamp(min_h, max_h);

                heights[at] = y;
                water[at] = if y < SEA { 1 } else { 0 };
                let sn = fbm2(wx, wz, s_soil, 1.0 / 400.0, 2);
                soil[at] = if y > 55.0 {
                    3 // OEDLAND
                } else if y > 12.0 && sn > -0.1 {
                    2 // WALD
                } else if sn > 0.25 {
                    0 // FELD
                } else {
                    1 // WIESE
                };
                at += 1;
            }
        }

        let mut out = VarDictionary::new();
        let h_arr = PackedFloat32Array::from(heights.as_slice());
        let w_arr = PackedByteArray::from(water.as_slice());
        let s_arr = PackedByteArray::from(soil.as_slice());
        let _ = out.insert("heights", &h_arr);
        let _ = out.insert("water", &w_arr);
        let _ = out.insert("soil", &s_arr);
        out
    }
}

fn hash2(ix: i32, iz: i32, seed: i32) -> f32 {
    let mut h = (ix as u32)
        .wrapping_mul(374_761_393)
        .wrapping_add((iz as u32).wrapping_mul(668_265_263))
        .wrapping_add((seed as u32).wrapping_mul(1_442_695_041));
    h = (h ^ (h >> 13)).wrapping_mul(1_274_126_177);
    h ^= h >> 16;
    ((h as f32) / (u32::MAX as f32)) * 2.0 - 1.0
}

fn value_noise2(x: f32, z: f32, seed: i32) -> f32 {
    let x0 = x.floor() as i32;
    let z0 = z.floor() as i32;
    let fx = x - x0 as f32;
    let fz = z - z0 as f32;
    let ux = fx * fx * (3.0 - 2.0 * fx);
    let uz = fz * fz * (3.0 - 2.0 * fz);
    let n00 = hash2(x0, z0, seed);
    let n10 = hash2(x0 + 1, z0, seed);
    let n01 = hash2(x0, z0 + 1, seed);
    let n11 = hash2(x0 + 1, z0 + 1, seed);
    let nx0 = n00 + (n10 - n00) * ux;
    let nx1 = n01 + (n11 - n01) * ux;
    nx0 + (nx1 - nx0) * uz
}

fn fbm2(x: f32, z: f32, seed: i32, freq: f32, octaves: i32) -> f32 {
    let mut sum = 0.0f32;
    let mut amp = 0.5f32;
    let mut norm = 0.0f32;
    let mut f = freq;
    for o in 0..octaves {
        sum += value_noise2(x * f, z * f, seed.wrapping_add(o * 1013)) * amp;
        norm += amp;
        f *= 2.0;
        amp *= 0.5;
    }
    if norm > 0.0 { sum / norm } else { 0.0 }
}

// ---------------------------------------------------------------------------
// 2. BlockFinderNative
// ---------------------------------------------------------------------------

#[derive(GodotClass)]
#[class(no_init, base = RefCounted)]
pub struct BlockFinderNative;

#[godot_api]
impl BlockFinderNative {
    /// Extracts all planar faces via half-edge walk. Returns Array of {"nodes", "edges", "signed"}.
    #[func]
    fn extract_faces(
        nodes_xz: PackedVector2Array,
        edges_ab: PackedInt32Array,
    ) -> Array<VarDictionary> {
        let nodes = nodes_xz.as_slice();
        let edges = edges_ab.as_slice();
        let edge_count = edges.len() / 2;
        let he_count = edge_count * 2;
        if he_count == 0 {
            return Array::new();
        }

        let mut he_from = vec![0usize; he_count];
        let mut he_edge = vec![0usize; he_count];
        let mut he_angle = vec![0.0f64; he_count];
        let mut out_he: Vec<Vec<usize>> = vec![Vec::new(); nodes.len()];

        for i in 0..edge_count {
            let ea = edges[i * 2] as usize;
            let eb = edges[i * 2 + 1] as usize;
            if ea >= nodes.len() || eb >= nodes.len() {
                continue;
            }
            for k in 0..2 {
                let id = i * 2 + k;
                let (a, b) = if k == 0 { (ea, eb) } else { (eb, ea) };
                he_from[id] = a;
                he_edge[id] = i;
                let dx = f64::from(nodes[b].x - nodes[a].x);
                let dz = f64::from(nodes[b].y - nodes[a].y);
                he_angle[id] = dz.atan2(dx);
                out_he[a].push(id);
            }
        }

        let mut visited = vec![false; he_count];
        let mut result: Array<VarDictionary> = Array::new();

        for start in 0..he_count {
            if visited[start] {
                continue;
            }
            let mut f_nodes: Vec<i32> = Vec::new();
            let mut f_edges: Vec<i32> = Vec::new();
            let mut cur = start;
            for _ in 0..=he_count {
                visited[cur] = true;
                f_nodes.push(he_from[cur] as i32);
                f_edges.push(he_edge[cur] as i32);
                cur = next_he(cur, &he_from, &he_angle, &out_he);
                if cur == start {
                    break;
                }
            }
            let signed = shoelace(&f_nodes, nodes);
            let mut d = VarDictionary::new();
            let n_arr = PackedInt32Array::from(f_nodes.as_slice());
            let e_arr = PackedInt32Array::from(f_edges.as_slice());
            let _ = d.insert("nodes", &n_arr);
            let _ = d.insert("edges", &e_arr);
            let _ = d.insert("signed", signed);
            result.push(&d);
        }
        result
    }
}

fn next_he(cur: usize, he_from: &[usize], he_angle: &[f64], out_he: &[Vec<usize>]) -> usize {
    let rev = cur ^ 1;
    let v = he_from[rev];
    let back = he_angle[cur] + PI;
    let mut best = rev;
    let mut best_turn = TAU + 1.0;
    for &cand in &out_he[v] {
        let mut turn = (back - he_angle[cand]).rem_euclid(TAU);
        if cand == rev || turn < 1e-9 {
            turn = TAU;
        }
        if turn < best_turn {
            best_turn = turn;
            best = cand;
        }
    }
    best
}

fn shoelace(face_nodes: &[i32], nodes: &[Vector2]) -> f64 {
    let n = face_nodes.len();
    if n < 3 {
        return 0.0;
    }
    let mut sum = 0.0f64;
    for i in 0..n {
        let a = nodes[face_nodes[i] as usize];
        let b = nodes[face_nodes[(i + 1) % n] as usize];
        sum += f64::from(a.x) * f64::from(b.y) - f64::from(b.x) * f64::from(a.y);
    }
    sum * 0.5
}

// ---------------------------------------------------------------------------
// 3. FootprintGridNative
// ---------------------------------------------------------------------------

struct PolyEntry {
    pts: Vec<Vector2>,
    min_x: f32,
    min_y: f32,
    max_x: f32,
    max_y: f32,
    top: f32,
}

#[derive(GodotClass)]
#[class(init, base = RefCounted)]
pub struct FootprintGridNative {
    polys: Vec<PolyEntry>,
    cells: HashMap<(i32, i32), Vec<usize>>,
}

#[godot_api]
impl FootprintGridNative {
    #[func]
    fn add(&mut self, poly: PackedVector2Array, top: f32) {
        let slice = poly.as_slice();
        if slice.len() < 3 {
            return;
        }
        let (min_x, min_y, max_x, max_y) = bounds(slice);
        let id = self.polys.len();
        self.polys.push(PolyEntry {
            pts: slice.to_vec(),
            min_x,
            min_y,
            max_x,
            max_y,
            top,
        });
        let cx0 = (min_x / GRID_CELL).floor() as i32;
        let cx1 = (max_x / GRID_CELL).floor() as i32;
        let cz0 = (min_y / GRID_CELL).floor() as i32;
        let cz1 = (max_y / GRID_CELL).floor() as i32;
        for cz in cz0..=cz1 {
            for cx in cx0..=cx1 {
                self.cells.entry((cx, cz)).or_default().push(id);
            }
        }
    }

    #[func]
    fn overlaps(&self, poly: PackedVector2Array) -> bool {
        let slice = poly.as_slice();
        if slice.len() < 3 {
            return false;
        }
        let (min_x, min_y, max_x, max_y) = bounds(slice);
        let cx0 = (min_x / GRID_CELL).floor() as i32;
        let cx1 = (max_x / GRID_CELL).floor() as i32;
        let cz0 = (min_y / GRID_CELL).floor() as i32;
        let cz1 = (max_y / GRID_CELL).floor() as i32;
        for cz in cz0..=cz1 {
            for cx in cx0..=cx1 {
                if let Some(ids) = self.cells.get(&(cx, cz)) {
                    for &id in ids {
                        let e = &self.polys[id];
                        if max_x < e.min_x || min_x > e.max_x || max_y < e.min_y || min_y > e.max_y
                        {
                            continue;
                        }
                        if polys_overlap(slice, &e.pts) {
                            return true;
                        }
                    }
                }
            }
        }
        false
    }

    #[func]
    fn blocks(&self, p: Vector3) -> bool {
        let q = Vector2::new(p.x, p.z);
        let cx = (q.x / GRID_CELL).floor() as i32;
        let cz = (q.y / GRID_CELL).floor() as i32;
        if let Some(ids) = self.cells.get(&(cx, cz)) {
            for &id in ids {
                let e = &self.polys[id];
                if p.y < e.top
                    && q.x >= e.min_x
                    && q.x <= e.max_x
                    && q.y >= e.min_y
                    && q.y <= e.max_y
                    && point_in_poly(q, &e.pts)
                {
                    return true;
                }
            }
        }
        false
    }
}

fn bounds(pts: &[Vector2]) -> (f32, f32, f32, f32) {
    let mut min_x = f32::INFINITY;
    let mut min_y = f32::INFINITY;
    let mut max_x = f32::NEG_INFINITY;
    let mut max_y = f32::NEG_INFINITY;
    for p in pts {
        min_x = min_x.min(p.x);
        min_y = min_y.min(p.y);
        max_x = max_x.max(p.x);
        max_y = max_y.max(p.y);
    }
    (min_x, min_y, max_x, max_y)
}

fn point_in_poly(q: Vector2, poly: &[Vector2]) -> bool {
    let n = poly.len();
    let mut inside = false;
    let mut j = n - 1;
    for i in 0..n {
        let a = poly[i];
        let b = poly[j];
        if ((a.y > q.y) != (b.y > q.y))
            && (q.x < (b.x - a.x) * (q.y - a.y) / (b.y - a.y + 1e-12) + a.x)
        {
            inside = !inside;
        }
        j = i;
    }
    inside
}

fn segs_intersect(a: Vector2, b: Vector2, c: Vector2, d: Vector2) -> bool {
    let ccw = |p1: Vector2, p2: Vector2, p3: Vector2| -> f32 {
        (p3.y - p1.y) * (p2.x - p1.x) - (p2.y - p1.y) * (p3.x - p1.x)
    };
    let d1 = ccw(a, b, c);
    let d2 = ccw(a, b, d);
    let d3 = ccw(c, d, a);
    let d4 = ccw(c, d, b);
    ((d1 > 0.0 && d2 < 0.0) || (d1 < 0.0 && d2 > 0.0))
        && ((d3 > 0.0 && d4 < 0.0) || (d3 < 0.0 && d4 > 0.0))
}

fn polys_overlap(a: &[Vector2], b: &[Vector2]) -> bool {
    for &p in a {
        if point_in_poly(p, b) {
            return true;
        }
    }
    for &p in b {
        if point_in_poly(p, a) {
            return true;
        }
    }
    for i in 0..a.len() {
        let a0 = a[i];
        let a1 = a[(i + 1) % a.len()];
        for j in 0..b.len() {
            let b0 = b[j];
            let b1 = b[(j + 1) % b.len()];
            if segs_intersect(a0, a1, b0, b1) {
                return true;
            }
        }
    }
    false
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn fbm_is_deterministic_and_bounded() {
        let a = fbm2(120.0, -45.0, 32, 1.0 / 350.0, 4);
        let b = fbm2(120.0, -45.0, 32, 1.0 / 350.0, 4);
        assert_eq!(a, b);
        assert!((-1.0..=1.0).contains(&a));
    }

    #[test]
    fn footprint_overlap_detects_hit_and_miss() {
        let sq1 = [
            Vector2::new(0.0, 0.0),
            Vector2::new(10.0, 0.0),
            Vector2::new(10.0, 10.0),
            Vector2::new(0.0, 10.0),
        ];
        let sq2 = [
            Vector2::new(5.0, 5.0),
            Vector2::new(15.0, 5.0),
            Vector2::new(15.0, 15.0),
            Vector2::new(5.0, 15.0),
        ];
        let sq3 = [
            Vector2::new(20.0, 20.0),
            Vector2::new(30.0, 20.0),
            Vector2::new(30.0, 30.0),
            Vector2::new(20.0, 30.0),
        ];
        assert!(polys_overlap(&sq1, &sq2));
        assert!(!polys_overlap(&sq1, &sq3));
    }

    #[test]
    fn shoelace_square_area() {
        let nodes = [
            Vector2::new(0.0, 0.0),
            Vector2::new(10.0, 0.0),
            Vector2::new(10.0, 10.0),
            Vector2::new(0.0, 10.0),
        ];
        assert!((shoelace(&[0, 1, 2, 3], &nodes) - 100.0).abs() < 1e-6);
    }
}
