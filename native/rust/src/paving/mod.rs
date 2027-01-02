//! Relief of the sidewalk slabs as a texture that fits `RoadTextures.slab_texture`: height of
//! every point, the slope there and how much each stone shines (`wet_ground.gdshaderinc`).

mod slabs;

use godot::prelude::*;

#[derive(GodotClass)]
#[class(no_init, base = RefCounted)]
pub struct PavingNative;

#[godot_api]
impl PavingNative {
    /// Edge of the square texture in pixels.
    #[constant]
    const SIZE: i64 = slabs::SIZE as i64;

    /// Four bytes per pixel: height (0 = joint, 255 = highest stone), direction the surface
    /// leans to along x and z (128 = flat), gloss of the stone.
    #[func]
    fn slabs() -> PackedByteArray {
        PackedByteArray::from(slabs::bake())
    }
}
