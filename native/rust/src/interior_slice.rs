//! Etagenschnitt für Innenräume (Gegenstück zu `InteriorMesh._band_indices`
//! und `_compact` in `src/world/interiors/interior_mesh.gd`).
//!
//! Behält alle Dreiecke, die das Höhenband berühren, und baut daraus neue,
//! umnummerierte Flächen-Arrays. Gleiche Reihenfolge wie GDScript, bitgleich.

use std::collections::HashMap;

use godot::prelude::*;

/// Indizes in Godots Flächen-Array (`Mesh.ArrayType`).
const VERTEX: usize = 0;
const TANGENT: usize = 2;
const INDEX: usize = 12;
const ARRAY_MAX: usize = 13;
/// Übernommene Scheitel-Attribute (wie `InteriorMesh.ATTRS`).
const ATTRS: [usize; 6] = [0, 1, 2, 3, 4, 5];

/// Statische Schnittstelle für GDScript (`ClassDB.class_call_static`).
#[derive(GodotClass)]
#[class(no_init, base = RefCounted)]
pub struct InteriorSliceNative;

#[godot_api]
impl InteriorSliceNative {
    /// Neue Flächen-Arrays mit den Dreiecken im Band `lo..hi` (y);
    /// leeres Array, wenn keines das Band berührt.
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
}

/// Indizes (je drei ein Dreieck) aller Dreiecke, die das Band berühren.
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

/// Alte Scheitel in Reihenfolge des ersten Auftretens und neue Indizes.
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

/// Wählt Einträge aus einem Packed-Array beliebigen Typs (Typ bleibt erhalten).
/// Entscheidet nach dem echten Variant-Typ: `try_to` würde auch umwandeln.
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
