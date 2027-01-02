//! Light of cars on everything around them: the shaders compute it (`car_light.gdshaderinc`)
//! from a small texture with the cars near the camera, which is put together here every frame.

mod pack;
pub mod row;
mod shade;

use godot::prelude::*;

#[derive(GodotClass)]
#[class(no_init, base = RefCounted)]
pub struct CarLightNative;

#[godot_api]
impl CarLightNative {
    /// Numbers per car in the rows ([`row::Row`]).
    #[constant]
    const ROW: i32 = row::LEN as i32;
    #[constant]
    const WIDTH: i32 = pack::WIDTH as i32;
    #[constant]
    const HEIGHT: i32 = pack::HEIGHT as i32;
    /// Cars with light at the same time.
    #[constant]
    const CARS: i32 = pack::CARS as i32;

    /// The texture (four floats per texel) for the cars `rows` seen from `eye` at `time` (s);
    /// `colors`: tail light, indicator, blue light; `figures`: people, who cast shadows too.
    #[func]
    fn pack(
        rows: PackedFloat32Array,
        eye: Vector3,
        colors: PackedColorArray,
        figures: PackedVector3Array,
        time: f64,
    ) -> PackedByteArray {
        let mut lit = [[0.0; 3]; 3];
        for (to, c) in lit.iter_mut().zip(colors.as_slice()) {
            let c = c.srgb_to_linear();
            *to = [c.r, c.g, c.b];
        }
        let cars = row::read(rows.as_slice());
        let figures: Vec<[f32; 3]> = (figures.as_slice().iter())
            .map(|p| [p.x, p.y, p.z])
            .collect();
        let data = pack::pack(&cars, &figures, [eye.x, eye.z], lit, time);
        let mut bytes = Vec::with_capacity(data.len() * 4);
        for v in &data {
            bytes.extend_from_slice(&v.to_le_bytes());
        }
        PackedByteArray::from(bytes)
    }

    /// Corner (x, z) and cells per side of the grid around `eye`.
    #[func]
    fn grid(eye: Vector3) -> Vector3 {
        let [x, z] = pack::corner([eye.x, eye.z]);
        Vector3::new(x, z, pack::CELLS as f32)
    }
}
