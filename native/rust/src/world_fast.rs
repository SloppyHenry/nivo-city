//! Fast native world-building kernels (the terrain generator moved to `landscape/`):
//! 2. `BlockFinderNative`: planar half-edge face extractor for `BlockFinder`.
//! 3. `FootprintGridNative`: spatial-hashed 2D polygon overlap & point-in-polygon grid for `FootprintGrid`.

use godot::prelude::*;
use std::collections::HashMap;
use std::f64::consts::{PI, TAU};

const GRID_CELL: f32 = 32.0;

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
