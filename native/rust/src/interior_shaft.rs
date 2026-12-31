//! Cuts the stairwell out of a house of which only one floor is drawn: everything inside an
//! upright box, clipped at its sides, so no wall that reaches further sticks out of it.

use godot::prelude::*;

const VERTEX: usize = 0;
const TANGENT: usize = 2;
const NORMAL: usize = 1;
const UV: usize = 4;
const INDEX: usize = 12;
const ARRAY_MAX: usize = 13;
/// Vertex, normal, tangent, colour and both texture coordinates.
const ATTRS: usize = 6;

/// A corner of a clipped triangle: its three old vertices and their shares.
#[derive(Clone, Copy, Debug)]
struct Corner {
    of: [usize; 3],
    share: [f32; 3],
}

/// Static interface for GDScript (`ClassDB.class_call_static`).
#[derive(GodotClass)]
#[class(no_init, base = RefCounted)]
pub struct InteriorShaftNative;

#[godot_api]
impl InteriorShaftNative {
    /// What of the surface `arrays` lies between `lo` and `hi` (x and z; every height counts);
    /// empty if nothing does.
    #[func]
    fn column(arrays: VarArray, lo: Vector3, hi: Vector3) -> VarArray {
        let verts = arrays.at(VERTEX).to::<PackedVector3Array>();
        let idx = arrays
            .at(INDEX)
            .try_to::<PackedInt32Array>()
            .unwrap_or_default();
        let cut = column(verts.as_slice(), idx.as_slice(), lo, hi);
        let mut out = VarArray::new();
        if cut.is_empty() {
            return out;
        }
        out.resize(ARRAY_MAX, &Variant::nil());
        for a in 0..ATTRS {
            let src = arrays.at(a);
            if !src.is_nil() {
                out.set(a, &mixed(&src, &cut, if a == TANGENT { 4 } else { 1 }));
            }
        }
        let all: Vec<i32> = (0..cut.len() as i32).collect();
        out.set(INDEX, &PackedInt32Array::from(all.as_slice()).to_variant());
        out
    }

    /// How many triangles of `arrays` lie wholly between `lo` and `hi`.
    #[func]
    fn count(arrays: VarArray, lo: Vector3, hi: Vector3) -> i64 {
        let verts = arrays.at(VERTEX).to::<PackedVector3Array>();
        (split(verts.as_slice(), &indices(&arrays, verts.len()), lo, hi)
            .0
            .len()
            / 3) as i64
    }

    /// `[inside, rest]`: the triangles of `arrays` wholly between `lo` and `hi`, laid out for
    /// tiles of one metre, and the others. Either is empty if it has none.
    #[func]
    fn tiled(arrays: VarArray, lo: Vector3, hi: Vector3) -> VarArray {
        let verts = arrays.at(VERTEX).to::<PackedVector3Array>();
        let (inside, rest) = split(verts.as_slice(), &indices(&arrays, verts.len()), lo, hi);
        let mut taken = VarArray::new();
        let mut left = VarArray::new();
        if !rest.is_empty() {
            left = arrays.duplicate_shallow();
            left.set(INDEX, &PackedInt32Array::from(rest.as_slice()).to_variant());
        }
        if !inside.is_empty() {
            let v = verts.as_slice();
            let points: Vec<Vector3> = inside.iter().map(|&i| v[i as usize]).collect();
            let (normals, uvs) = laid_out(&points);
            let all: Vec<i32> = (0..points.len() as i32).collect();
            taken.resize(ARRAY_MAX, &Variant::nil());
            taken.set(
                VERTEX,
                &PackedVector3Array::from(points.as_slice()).to_variant(),
            );
            taken.set(
                NORMAL,
                &PackedVector3Array::from(normals.as_slice()).to_variant(),
            );
            taken.set(UV, &PackedVector2Array::from(uvs.as_slice()).to_variant());
            taken.set(INDEX, &PackedInt32Array::from(all.as_slice()).to_variant());
        }
        varray![&taken, &left]
    }
}

fn indices(arrays: &VarArray, verts: usize) -> Vec<i32> {
    let idx = arrays
        .at(INDEX)
        .try_to::<PackedInt32Array>()
        .unwrap_or_default();
    if idx.is_empty() {
        (0..verts as i32).collect()
    } else {
        idx.to_vec()
    }
}

/// Indices of the triangles wholly between `lo` and `hi`, and of the others.
fn split(verts: &[Vector3], idx: &[i32], lo: Vector3, hi: Vector3) -> (Vec<i32>, Vec<i32>) {
    let holds = |v: Vector3| {
        (lo.x..=hi.x).contains(&v.x) && (lo.y..=hi.y).contains(&v.y) && (lo.z..=hi.z).contains(&v.z)
    };
    let (mut inside, mut rest) = (Vec::new(), Vec::new());
    for t in idx.as_chunks::<3>().0 {
        if t.iter().all(|&i| holds(verts[i as usize])) {
            inside.extend_from_slice(t);
        } else {
            rest.extend_from_slice(t);
        }
    }
    (inside, rest)
}

/// Flat normals (Godot winds its triangles clockwise) and places on tiles of one metre.
fn laid_out(points: &[Vector3]) -> (Vec<Vector3>, Vec<Vector2>) {
    let mut normals = Vec::with_capacity(points.len());
    let mut uvs = Vec::with_capacity(points.len());
    for t in points.as_chunks::<3>().0 {
        let cross = (t[2] - t[0]).cross(t[1] - t[0]);
        let n = cross / cross.length().max(1e-9);
        for &p in t {
            normals.push(n);
            uvs.push(if n.y.abs() > 0.7 {
                Vector2::new(p.x, p.z)
            } else if n.x.abs() > n.z.abs() {
                Vector2::new(p.z * n.x.signum(), -p.y)
            } else {
                Vector2::new(-p.x * n.z.signum(), -p.y)
            });
        }
    }
    (normals, uvs)
}

/// Corners (three per triangle) of what lies in the column.
fn column(verts: &[Vector3], idx: &[i32], lo: Vector3, hi: Vector3) -> Vec<Corner> {
    let all: Vec<i32>;
    let idx = if idx.is_empty() {
        all = (0..verts.len() as i32).collect();
        &all
    } else {
        idx
    };
    let sides: [&dyn Fn(Vector3) -> f32; 4] =
        [&|v| v.x - lo.x, &|v| hi.x - v.x, &|v| v.z - lo.z, &|v| {
            hi.z - v.z
        }];
    let mut out = Vec::new();
    for t in idx.as_chunks::<3>().0 {
        let of = t.map(|i| i as usize);
        let at = of.map(|i| verts[i]);
        if sides.iter().any(|s| at.iter().all(|&v| s(v) <= 0.0)) {
            continue;
        }
        let mut ring: Vec<[f32; 3]> = vec![[1.0, 0.0, 0.0], [0.0, 1.0, 0.0], [0.0, 0.0, 1.0]];
        for side in sides {
            ring = clip(&ring, |s| side(at[0] * s[0] + at[1] * s[1] + at[2] * s[2]));
        }
        for k in 1..ring.len().saturating_sub(1) {
            out.extend([ring[0], ring[k], ring[k + 1]].map(|share| Corner { of, share }));
        }
    }
    out
}

/// The part of the polygon `ring` where `inside` is not negative.
fn clip(ring: &[[f32; 3]], inside: impl Fn([f32; 3]) -> f32) -> Vec<[f32; 3]> {
    let mut out = Vec::with_capacity(ring.len() + 1);
    for (k, &a) in ring.iter().enumerate() {
        let b = ring[(k + 1) % ring.len()];
        let (da, db) = (inside(a), inside(b));
        if da >= 0.0 {
            out.push(a);
        }
        if (da >= 0.0) != (db >= 0.0) {
            let t = da / (da - db);
            out.push([0, 1, 2].map(|i| a[i] + (b[i] - a[i]) * t));
        }
    }
    out
}

fn mix<T: Copy>(
    src: &[T],
    cut: &[Corner],
    stride: usize,
    sum: impl Fn([T; 3], [f32; 3]) -> T,
) -> Vec<T> {
    cut.iter()
        .flat_map(|c| (0..stride).map(move |k| (c, k)))
        .map(|(c, k)| sum(c.of.map(|i| src[i * stride + k]), c.share))
        .collect()
}

/// The values of one vertex attribute at the corners `cut`.
fn mixed(src: &Variant, cut: &[Corner], stride: usize) -> Variant {
    match src.get_type() {
        VariantType::PACKED_VECTOR3_ARRAY => {
            let a = src.to::<PackedVector3Array>();
            let m = mix(a.as_slice(), cut, stride, |v, s| {
                v[0] * s[0] + v[1] * s[1] + v[2] * s[2]
            });
            PackedVector3Array::from(m.as_slice()).to_variant()
        }
        VariantType::PACKED_VECTOR2_ARRAY => {
            let a = src.to::<PackedVector2Array>();
            let m = mix(a.as_slice(), cut, stride, |v, s| {
                v[0] * s[0] + v[1] * s[1] + v[2] * s[2]
            });
            PackedVector2Array::from(m.as_slice()).to_variant()
        }
        VariantType::PACKED_FLOAT32_ARRAY => {
            let a = src.to::<PackedFloat32Array>();
            // The sign in the fourth place of a tangent is the same all over a triangle.
            let m = mix(a.as_slice(), cut, stride, |v, s| {
                v[0] * s[0] + v[1] * s[1] + v[2] * s[2]
            });
            PackedFloat32Array::from(m.as_slice()).to_variant()
        }
        VariantType::PACKED_COLOR_ARRAY => {
            let a = src.to::<PackedColorArray>();
            // Colours do not change within a triangle of these models.
            let m = mix(a.as_slice(), cut, stride, |v, _| v[0]);
            PackedColorArray::from(m.as_slice()).to_variant()
        }
        other => {
            godot_error!("InteriorShaftNative: unknown array type {other:?}");
            Variant::nil()
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn area(verts: &[Vector3], cut: &[Corner]) -> f32 {
        let at = |c: &Corner| {
            verts[c.of[0]] * c.share[0] + verts[c.of[1]] * c.share[1] + verts[c.of[2]] * c.share[2]
        };
        let tri = |t: &[Corner; 3]| {
            let [a, b, c] = [at(&t[0]), at(&t[1]), at(&t[2])];
            (b - a).cross(c - a).length() * 0.5
        };
        cut.as_chunks::<3>().0.iter().map(tri).sum()
    }

    #[test]
    fn a_long_wall_is_cut_at_the_sides_of_the_shaft() {
        let v = |x: f32, y: f32| Vector3::new(x, y, 1.0);
        let verts = [v(-9.0, 0.0), v(9.0, 0.0), v(9.0, 3.0), v(-9.0, 3.0)];
        let (lo, hi) = (Vector3::new(-2.0, 0.0, 0.0), Vector3::new(1.0, 0.0, 5.0));
        let cut = column(&verts, &[0, 1, 2, 0, 2, 3], lo, hi);
        assert!((area(&verts, &cut) - 9.0).abs() < 1e-3);
        let beside = column(&verts, &[0, 1, 2], Vector3::new(-2.0, 0.0, 2.0), hi);
        assert!(beside.is_empty());
    }

    #[test]
    fn only_whole_triangles_are_tiled_and_a_metre_is_a_tile() {
        let v = Vector3::new;
        let verts = [
            v(0.0, 0.0, 0.0),
            v(0.0, 2.0, 0.0),
            v(0.0, 0.0, 3.0),
            v(9.0, 0.0, 0.0),
        ];
        let (lo, hi) = (v(-1.0, -1.0, -1.0), v(1.0, 5.0, 5.0));
        let (inside, rest) = split(&verts, &[0, 1, 2, 0, 1, 3], lo, hi);
        assert_eq!((inside, rest), (vec![0, 1, 2], vec![0, 1, 3]));
        let (normals, uvs) = laid_out(&verts[..3]);
        assert!((normals[0].x.abs() - 1.0).abs() < 1e-6);
        assert!(((uvs[1] - uvs[0]).length() - 2.0).abs() < 1e-6);
        assert!(((uvs[2] - uvs[0]).length() - 3.0).abs() < 1e-6);
    }
}
