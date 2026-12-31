//! Floor slicing for interiors (counterpart to `InteriorMesh._band_indices`
//! and `_compact` in `src/world/interiors/interior_mesh.gd`).
//!
//! Keeps all triangles that touch the height band and builds new,
//! renumbered surface arrays from them. Same order as GDScript, bit-identical.

use std::collections::HashMap;

use godot::prelude::*;

/// Indices into Godot's surface array (`Mesh.ArrayType`).
const VERTEX: usize = 0;
const TANGENT: usize = 2;
const INDEX: usize = 12;
const ARRAY_MAX: usize = 13;
/// Copied vertex attributes (like `InteriorMesh.ATTRS`).
const ATTRS: [usize; 6] = [0, 1, 2, 3, 4, 5];

/// Static interface for GDScript (`ClassDB.class_call_static`).
#[derive(GodotClass)]
#[class(no_init, base = RefCounted)]
pub struct InteriorSliceNative;

#[godot_api]
impl InteriorSliceNative {
    /// New surface arrays with the triangles in the band `lo..hi` (y);
    /// an empty array if none touches the band.
    #[func]
    fn slice(arrays: VarArray, lo: f64, hi: f64) -> VarArray {
        let verts = arrays.at(VERTEX).to::<PackedVector3Array>();
        let idx = arrays
            .at(INDEX)
            .try_to::<PackedInt32Array>()
            .unwrap_or_default();
        let keep = band_indices(verts.as_slice(), idx.as_slice(), lo, hi);
        if keep.is_empty() {
            return VarArray::new();
        }
        let (order, new_idx) = compact(&keep);
        let mut out = VarArray::new();
        out.resize(ARRAY_MAX, &Variant::nil());
        for a in ATTRS {
            let src = arrays.at(a);
            if !src.is_nil() {
                out.set(
                    a,
                    &pick_variant(&src, &order, if a == TANGENT { 4 } else { 1 }),
                );
            }
        }
        out.set(
            INDEX,
            &PackedInt32Array::from(new_idx.as_slice()).to_variant(),
        );
        out
    }

    /// `arrays` without the triangles whose middle lies in the box `lo..hi`: a sales room
    /// that is furnished anew loses the shelves baked into the model. What stands on `spare`
    /// (x and z) stays: the walls of the stairwell.
    #[func]
    fn clear(arrays: VarArray, lo: Vector3, hi: Vector3, spare: Rect2) -> VarArray {
        let verts = arrays.at(VERTEX).to::<PackedVector3Array>();
        let idx = arrays
            .at(INDEX)
            .try_to::<PackedInt32Array>()
            .unwrap_or_default();
        let keep = outside_indices(verts.as_slice(), idx.as_slice(), lo, hi, spare);
        let mut out = arrays.duplicate_shallow();
        out.set(INDEX, &PackedInt32Array::from(keep.as_slice()).to_variant());
        out
    }

    /// `arrays` cut off at height `top`, so one looks into the rooms from above; empty if
    /// nothing lies below.
    #[func]
    fn below(arrays: VarArray, top: f64) -> VarArray {
        let verts = arrays.at(VERTEX).to::<PackedVector3Array>();
        let idx = arrays
            .at(INDEX)
            .try_to::<PackedInt32Array>()
            .unwrap_or_default();
        let ys: Vec<f32> = verts.as_slice().iter().map(|v| v.y).collect();
        let cut = cut_below(&ys, idx.as_slice(), top as f32);
        if cut.is_empty() {
            return VarArray::new();
        }
        let mut out = VarArray::new();
        out.resize(ARRAY_MAX, &Variant::nil());
        for a in ATTRS {
            let src = arrays.at(a);
            if !src.is_nil() {
                out.set(
                    a,
                    &mix_variant(&src, &cut, if a == TANGENT { 4 } else { 1 }),
                );
            }
        }
        out
    }
}

/// A corner of a cut triangle: between two old vertices, share of the second.
type Corner = (usize, usize, f32);

/// The corners (three per triangle) of what lies below `top`.
fn cut_below(ys: &[f32], idx: &[i32], top: f32) -> Vec<Corner> {
    let all: Vec<i32>;
    let idx = if idx.is_empty() {
        all = (0..ys.len() as i32).collect();
        &all
    } else {
        idx
    };
    let mut out = Vec::new();
    for t in idx.as_chunks::<3>().0 {
        let t = t.map(|i| i as usize);
        let mut ring: Vec<Corner> = Vec::with_capacity(4);
        for k in 0..3 {
            let (a, b) = (t[k], t[(k + 1) % 3]);
            if ys[a] <= top {
                ring.push((a, a, 0.0));
            }
            if (ys[a] <= top) != (ys[b] <= top) {
                ring.push((a, b, (top - ys[a]) / (ys[b] - ys[a])));
            }
        }
        for k in 1..ring.len().saturating_sub(1) {
            out.extend([ring[0], ring[k], ring[k + 1]]);
        }
    }
    out
}

fn mix<T: Copy>(src: &[T], cut: &[Corner], stride: usize, f: impl Fn(T, T, f32) -> T) -> Vec<T> {
    cut.iter()
        .flat_map(|&(a, b, t)| {
            let f = &f;
            (0..stride).map(move |k| f(src[a * stride + k], src[b * stride + k], t))
        })
        .collect()
}

/// Like [`pick_variant`] with values between two entries.
fn mix_variant(src: &Variant, cut: &[Corner], stride: usize) -> Variant {
    match src.get_type() {
        VariantType::PACKED_VECTOR3_ARRAY => {
            let a = src.to::<PackedVector3Array>();
            let m = mix(a.as_slice(), cut, stride, |a, b, t| a + (b - a) * t);
            PackedVector3Array::from(m.as_slice()).to_variant()
        }
        VariantType::PACKED_VECTOR2_ARRAY => {
            let a = src.to::<PackedVector2Array>();
            let m = mix(a.as_slice(), cut, stride, |a, b, t| a + (b - a) * t);
            PackedVector2Array::from(m.as_slice()).to_variant()
        }
        VariantType::PACKED_FLOAT32_ARRAY => {
            let a = src.to::<PackedFloat32Array>();
            let m = mix(a.as_slice(), cut, stride, |a, b, t| a + (b - a) * t);
            PackedFloat32Array::from(m.as_slice()).to_variant()
        }
        _ => {
            // Colours do not change within a triangle of these models.
            let order: Vec<usize> = cut.iter().map(|c| c.0).collect();
            pick_variant(src, &order, stride)
        }
    }
}

/// Indices of all triangles whose middle lies outside the box or on the ground `spare`.
fn outside_indices(
    verts: &[Vector3],
    idx: &[i32],
    lo: Vector3,
    hi: Vector3,
    spare: Rect2,
) -> Vec<i32> {
    let all: Vec<i32>;
    let idx = if idx.is_empty() {
        all = (0..verts.len() as i32).collect();
        &all
    } else {
        idx
    };
    let mut keep = Vec::with_capacity(idx.len());
    for t in idx.as_chunks::<3>().0 {
        let [a, b, c] = t.map(|i| verts[i as usize]);
        let m = (a + b + c) / 3.0;
        let inside = m.x > lo.x && m.x < hi.x && m.y > lo.y && m.y < hi.y;
        let spared = spare.contains_point(Vector2::new(m.x, m.z));
        if spared || !(inside && m.z > lo.z && m.z < hi.z) {
            keep.extend_from_slice(t);
        }
    }
    keep
}

/// Indices (three per triangle) of all triangles that touch the band.
fn band_indices(verts: &[Vector3], idx: &[i32], lo: f64, hi: f64) -> Vec<i32> {
    let all: Vec<i32>;
    let idx = if idx.is_empty() {
        all = (0..verts.len() as i32).collect();
        &all
    } else {
        idx
    };
    let mut keep = Vec::new();
    for t in idx.as_chunks::<3>().0 {
        let ys = t.map(|i| f64::from(verts[i as usize].y));
        let (min, max) = (ys[0].min(ys[1]).min(ys[2]), ys[0].max(ys[1]).max(ys[2]));
        if min <= hi && max >= lo {
            keep.extend_from_slice(t);
        }
    }
    keep
}

/// Old vertices in order of first appearance, and the new indices.
fn compact(keep: &[i32]) -> (Vec<usize>, Vec<i32>) {
    let mut remap: HashMap<i32, i32> = HashMap::new();
    let mut order = Vec::new();
    let new_idx = keep
        .iter()
        .map(|&old| {
            *remap.entry(old).or_insert_with(|| {
                order.push(old as usize);
                order.len() as i32 - 1
            })
        })
        .collect();
    (order, new_idx)
}

fn pick<T: Copy>(src: &[T], order: &[usize], stride: usize) -> Vec<T> {
    order
        .iter()
        .flat_map(|&o| src[o * stride..o * stride + stride].iter().copied())
        .collect()
}

/// Picks entries from a packed array of any type (the type is kept).
/// Decides by the real Variant type: `try_to` would convert as well.
fn pick_variant(src: &Variant, order: &[usize], stride: usize) -> Variant {
    match src.get_type() {
        VariantType::PACKED_VECTOR3_ARRAY => {
            let a = src.to::<PackedVector3Array>();
            PackedVector3Array::from(pick(a.as_slice(), order, stride).as_slice()).to_variant()
        }
        VariantType::PACKED_VECTOR2_ARRAY => {
            let a = src.to::<PackedVector2Array>();
            PackedVector2Array::from(pick(a.as_slice(), order, stride).as_slice()).to_variant()
        }
        VariantType::PACKED_FLOAT32_ARRAY => {
            let a = src.to::<PackedFloat32Array>();
            PackedFloat32Array::from(pick(a.as_slice(), order, stride).as_slice()).to_variant()
        }
        VariantType::PACKED_COLOR_ARRAY => {
            let a = src.to::<PackedColorArray>();
            PackedColorArray::from(pick(a.as_slice(), order, stride).as_slice()).to_variant()
        }
        other => {
            godot_error!("InteriorSliceNative: unbekannter Array-Typ {other:?}");
            src.clone()
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_wall_is_cut_at_the_height() {
        // A wall of two triangles from 0 to 2, and a ceiling above the cut.
        let ys = [0.0, 0.0, 2.0, 2.0, 3.0, 3.0, 3.0];
        let cut = cut_below(&ys, &[0, 1, 2, 0, 2, 3, 4, 5, 6], 1.0);
        assert_eq!(cut.len(), 9, "a quad and a triangle");
        let y = |c: &Corner| ys[c.0] + (ys[c.1] - ys[c.0]) * c.2;
        assert!(cut.iter().all(|c| y(c) <= 1.0));
    }
}
