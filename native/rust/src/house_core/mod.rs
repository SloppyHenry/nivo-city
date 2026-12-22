//! Solid cores of building models: boxes that lie completely inside the shell. The renderer
//! uses them as occluders, so whatever stands behind a house is not drawn. Called by
//! `BuildingAssets` (`src/world/assets/building_assets.gd`).

mod boxes;
#[cfg(test)]
mod tests;
mod voxels;

use godot::prelude::*;

type V = [f32; 3];

/// Boxes inside all of `shells` (triangle corners, three points each), at most `max` of them,
/// as pairs of lowest and highest corner. A shell with a gap wider than a voxel has no inside.
pub fn cores(shells: &[Vec<V>], max: usize) -> Vec<[V; 2]> {
    let Some(grid) = voxels::Grid::around(shells) else {
        return Vec::new();
    };
    let mut solid = vec![true; grid.len()];
    for shell in shells {
        for (all, one) in solid.iter_mut().zip(grid.inside(shell)) {
            *all &= one;
        }
    }
    boxes::pick(&grid, &solid, max)
}

/// Static interface for GDScript.
#[derive(GodotClass)]
#[class(no_init, base = RefCounted)]
pub struct HouseCoreNative;

#[godot_api]
impl HouseCoreNative {
    /// Boxes inside every mesh of `shells` (each from `Mesh.get_faces`): low corner, high
    /// corner, low corner and so on.
    #[func]
    fn boxes(shells: Array<PackedVector3Array>, max: i64) -> PackedVector3Array {
        let shells: Vec<Vec<V>> = shells
            .iter_shared()
            .map(|s| s.as_slice().iter().map(|v| [v.x, v.y, v.z]).collect())
            .collect();
        cores(&shells, max.max(0) as usize)
            .iter()
            .flatten()
            .map(|c| Vector3::new(c[0], c[1], c[2]))
            .collect()
    }
}
