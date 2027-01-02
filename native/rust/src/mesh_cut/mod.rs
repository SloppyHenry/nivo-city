//! Openings in finished ground meshes (stairs of the subway): streets, pavements, lawns and
//! terrain keep their own meshers and are cut right before they are shown.

pub mod lining;
pub mod rooms;
pub mod soup;
#[cfg(test)]
mod tests;

use godot::classes::mesh::ArrayType;
use godot::obj::EngineEnum;
use godot::prelude::*;
use soup::{Corner, Soup};

fn slot(arrays: &VarArray, t: ArrayType) -> Variant {
    arrays.get(t.ord() as usize).unwrap_or_default()
}

fn get<T: FromGodot + Default>(arrays: &VarArray, t: ArrayType) -> T {
    slot(arrays, t).try_to().unwrap_or_default()
}

/// Reads mesh arrays; positions, normals, UVs and vertex colors are kept.
pub fn read(arrays: &VarArray) -> Soup {
    let points: PackedVector3Array = get(arrays, ArrayType::VERTEX);
    let normals: PackedVector3Array = get(arrays, ArrayType::NORMAL);
    let uvs: PackedVector2Array = get(arrays, ArrayType::TEX_UV);
    let colors: PackedColorArray = get(arrays, ArrayType::COLOR);
    let index: PackedInt32Array = get(arrays, ArrayType::INDEX);
    let corners = points.as_slice().iter().enumerate().map(|(i, p)| {
        let n = normals.get(i).unwrap_or(Vector3::UP);
        let uv = uvs.get(i).unwrap_or(Vector2::ZERO);
        let c = colors.get(i).unwrap_or(Color::WHITE);
        Corner {
            p: [p.x, p.y, p.z],
            n: [n.x, n.y, n.z],
            uv: [uv.x, uv.y],
            c: [c.r, c.g, c.b, c.a],
        }
    });
    let corners: Vec<Corner> = corners.collect();
    let index = if index.is_empty() {
        (0..corners.len() as i32).collect()
    } else {
        index.to_vec()
    };
    Soup { corners, index }
}

/// Mesh arrays of `s` with the same slots filled as in `like`.
pub fn write(s: &Soup, like: &VarArray) -> VarArray {
    let mut out = VarArray::new();
    out.resize(ArrayType::MAX.ord() as usize, &Variant::nil());
    let v3 = |a: [f32; 3]| Vector3::new(a[0], a[1], a[2]);
    let mut set = |t: ArrayType, v: Variant| out.set(t.ord() as usize, &v);
    let points: PackedVector3Array = s.corners.iter().map(|c| v3(c.p)).collect();
    set(ArrayType::VERTEX, points.to_variant());
    if !slot(like, ArrayType::NORMAL).is_nil() {
        let all: PackedVector3Array = s
            .corners
            .iter()
            .map(|c| v3(c.n).try_normalized().unwrap_or(Vector3::UP))
            .collect();
        set(ArrayType::NORMAL, all.to_variant());
    }
    if !slot(like, ArrayType::TEX_UV).is_nil() {
        let all: PackedVector2Array = s
            .corners
            .iter()
            .map(|c| Vector2::new(c.uv[0], c.uv[1]))
            .collect();
        set(ArrayType::TEX_UV, all.to_variant());
    }
    if !slot(like, ArrayType::COLOR).is_nil() {
        let all: PackedColorArray = s
            .corners
            .iter()
            .map(|c| Color::from_rgba(c.c[0], c.c[1], c.c[2], c.c[3]))
            .collect();
        set(ArrayType::COLOR, all.to_variant());
    }
    let index = PackedInt32Array::from(s.index.as_slice());
    set(ArrayType::INDEX, index.to_variant());
    out
}

/// Corners of what is left of a triangle without `cutters` (xz); it keeps its direction.
pub fn left_of(tri: [Vector3; 3], cutters: impl Iterator<Item = [Vector2; 3]>) -> Vec<Vector3> {
    let corner = |p: Vector3| Corner {
        p: [p.x, p.y, p.z],
        ..Default::default()
    };
    let holes: Vec<_> = cutters.map(|t| t.map(|p| [p.x, p.y])).collect();
    let left = Soup::left_of(tri.map(corner), &holes);
    let corners = left.triangles().flatten();
    corners
        .map(|c| Vector3::new(c.p[0], c.p[1], c.p[2]))
        .collect()
}

/// Static interface for GDScript.
#[derive(GodotClass)]
#[class(no_init, base = RefCounted)]
pub struct MeshCutNative;

#[godot_api]
impl MeshCutNative {
    /// Mesh arrays `arrays` without the openings `holes` (four corners in xz each); the very
    /// same arrays if none of them touches a triangle.
    #[func]
    fn holes(arrays: VarArray, holes: PackedVector2Array) -> VarArray {
        let holes: Vec<[[f32; 2]; 4]> = holes
            .as_slice()
            .as_chunks::<4>()
            .0
            .iter()
            .map(|q| q.map(|v| [v.x, v.y]))
            .collect();
        let points: PackedVector3Array = get(&arrays, ArrayType::VERTEX);
        let all = soup::bounds(points.as_slice().iter().map(|p| [p.x, p.z]));
        let near = |h: &&[[f32; 2]; 4]| {
            let b = soup::bounds(h.iter().copied());
            all[0] < b[2] && all[2] > b[0] && all[1] < b[3] && all[3] > b[1]
        };
        let near: Vec<&[[f32; 2]; 4]> = holes.iter().filter(near).collect();
        if near.is_empty() {
            return arrays;
        }
        let mut s = read(&arrays);
        let hit: Vec<_> = near.into_iter().filter(|h| s.touches(*h)).collect();
        if hit.is_empty() {
            return arrays;
        }
        hit.into_iter().for_each(|h| s.cut(h));
        write(&s, &arrays)
    }

    /// Mesh arrays `arrays` of the terrain without the rooms `outlines` (four corners in xz each)
    /// it reaches into, `floors` are their heights; the very same arrays if there are none.
    /// Corners keep their numbers, new ones follow behind.
    #[func]
    fn rooms(
        arrays: VarArray,
        outlines: PackedVector2Array,
        floors: PackedFloat32Array,
    ) -> VarArray {
        let quads = outlines.as_slice().as_chunks::<4>().0.iter();
        let rooms: Vec<rooms::Room> = quads
            .zip(floors.as_slice())
            .map(|(q, &floor)| rooms::Room {
                outline: q.map(|v| [v.x, v.y]),
                floor,
            })
            .collect();
        let mut s = read(&arrays);
        if rooms::open(&mut s, &rooms) {
            write(&s, &arrays)
        } else {
            arrays
        }
    }

    /// The upright triangle `points` without the triangles `cutters` (three points each, xz).
    #[func]
    fn left_of(points: PackedVector3Array, cutters: PackedVector2Array) -> PackedVector3Array {
        let &[a, b, c] = points.as_slice() else {
            return points;
        };
        let holes = cutters.as_slice().as_chunks::<3>().0;
        left_of([a, b, c], holes.iter().copied())
            .into_iter()
            .collect()
    }

    /// The triangle `points` with its `uvs` inside `rect` (xz) or outside of it, as
    /// [points, uvs] of triangles turned like the given one. For faces that stand upright:
    /// seen from above they have no area, so cutting outlines there would lose them.
    #[func]
    fn by_rect(
        points: PackedVector3Array,
        uvs: PackedVector2Array,
        rect: Rect2,
        inside: bool,
    ) -> VarArray {
        let corner = |i: usize| {
            let (p, uv) = (points[i], uvs[i]);
            Corner {
                p: [p.x, p.y, p.z],
                uv: [uv.x, uv.y],
                ..Default::default()
            }
        };
        let mut out = Soup::default();
        if points.len() == 3 && uvs.len() == 3 {
            let tri = [corner(0), corner(1), corner(2)];
            let (a, b) = (rect.position, rect.end());
            soup::by_rect(&mut out, &tri, [a.x, a.y, b.x, b.y], inside);
        }
        let all: Vec<Corner> = out.triangles().flatten().collect();
        let p: PackedVector3Array = (all.iter())
            .map(|c| Vector3::new(c.p[0], c.p[1], c.p[2]))
            .collect();
        let uv: PackedVector2Array = (all.iter())
            .map(|c| Vector2::new(c.uv[0], c.uv[1]))
            .collect();
        varray![&p, &uv]
    }

    /// Mesh arrays of a wall below `rim` down to height `low`, seen from `middle`; empty if
    /// there is nothing to close.
    #[func]
    fn lining(rim: PackedVector3Array, low: f32, middle: Vector3) -> VarArray {
        let rim: Vec<[f32; 3]> = rim.as_slice().iter().map(|p| [p.x, p.y, p.z]).collect();
        let (points, normals) = lining::wall(&rim, low, [middle.x, middle.y, middle.z]);
        let mut out = VarArray::new();
        if points.is_empty() {
            return out;
        }
        let v3 = |a: &[f32; 3]| Vector3::new(a[0], a[1], a[2]);
        out.resize(ArrayType::MAX.ord() as usize, &Variant::nil());
        let mut set = |t: ArrayType, v: Variant| out.set(t.ord() as usize, &v);
        let all: PackedVector3Array = points.iter().map(v3).collect();
        set(ArrayType::VERTEX, all.to_variant());
        let all: PackedVector3Array = normals.iter().map(v3).collect();
        set(ArrayType::NORMAL, all.to_variant());
        let index = PackedInt32Array::from(lining::index(points.len()).as_slice());
        set(ArrayType::INDEX, index.to_variant());
        out
    }
}
