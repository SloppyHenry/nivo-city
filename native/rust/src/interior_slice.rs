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
    /// that is furnished anew loses the shelves baked into the model.
    #[func]
    fn clear(arrays: VarArray, lo: Vector3, hi: Vector3) -> VarArray {
        let verts = arrays.at(VERTEX).to::<PackedVector3Array>();
        let idx = arrays
            .at(INDEX)
            .try_to::<PackedInt32Array>()
            .unwrap_or_default();
        let keep = outside_indices(verts.as_slice(), idx.as_slice(), lo, hi);
        let mut out = arrays.duplicate_shallow();
        out.set(INDEX, &PackedInt32Array::from(keep.as_slice()).to_variant());
        out
    }
}

/// Indices of all triangles whose middle lies outside the box.
fn outside_indices(verts: &[Vector3], idx: &[i32], lo: Vector3, hi: Vector3) -> Vec<i32> {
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
        if !(inside && m.z > lo.z && m.z < hi.z) {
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
