//! `MeshStagesNative`: coarser copies of meshes built at load time (`src/world/assets/mesh_lods.gd`).

mod snap;

use godot::prelude::*;

#[derive(GodotClass)]
#[class(no_init, base = RefCounted)]
pub struct MeshStagesNative;

fn pick<T: Copy>(all: &[T], from: &[i32], per: usize) -> Vec<T> {
    from.iter()
        .flat_map(|&i| {
            all[i as usize * per..(i as usize + 1) * per]
                .iter()
                .copied()
        })
        .collect()
}

#[godot_api]
impl MeshStagesNative {
    /// The triangles `index` with their corners on a grid of `step` m: `from` (the corner each new
    /// one copies), `points`, `index`. Corners marked in `fixed` (may be empty) do not move.
    #[func]
    fn snap(
        points: PackedVector3Array,
        index: PackedInt32Array,
        fixed: PackedByteArray,
        step: f32,
    ) -> VarDictionary {
        let all: Vec<snap::V3> = points.as_slice().iter().map(|p| [p.x, p.y, p.z]).collect();
        let good = |&i: &i32| usize::try_from(i).is_ok_and(|i| i < all.len());
        if step <= 0.0 || !index.as_slice().iter().all(good) {
            return VarDictionary::new();
        }
        let s = snap::snap(&all, index.as_slice(), fixed.as_slice(), step);
        let moved: PackedVector3Array = s
            .points
            .iter()
            .map(|p| Vector3::new(p[0], p[1], p[2]))
            .collect();
        let mut out = VarDictionary::new();
        out.set("from", &PackedInt32Array::from(s.from));
        out.set("points", &moved);
        out.set("index", &PackedInt32Array::from(s.index));
        out
    }

    /// The entries of the corners `from` in the vertex array `all` of `count` corners; nil stays.
    #[func]
    fn pick(all: Variant, from: PackedInt32Array, count: i64) -> Variant {
        let from = from.as_slice();
        let count = count.max(1) as usize;
        // By type first: a conversion alone would also turn floats into points.
        macro_rules! by_type {
            ($($kind:ident => $t:ty),*) => {
                match all.get_type() {
                    $(VariantType::$kind => {
                        let a = all.to::<$t>();
                        let a = a.as_slice();
                        <$t>::from(pick(a, from, a.len() / count)).to_variant()
                    })*
                    _ => Variant::nil(),
                }
            };
        }
        by_type!(
            PACKED_VECTOR3_ARRAY => PackedVector3Array,
            PACKED_VECTOR2_ARRAY => PackedVector2Array,
            PACKED_COLOR_ARRAY => PackedColorArray,
            PACKED_FLOAT32_ARRAY => PackedFloat32Array,
            PACKED_INT32_ARRAY => PackedInt32Array,
            PACKED_BYTE_ARRAY => PackedByteArray
        )
    }
}
