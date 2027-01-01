//! Light of lamps, signs, shop windows and entrances on ground, walls and vehicles: the shaders
//! compute it from a grid (`street_light.gdshaderinc`), which is put together here.

mod grid;

use godot::prelude::*;
use grid::{Grid, Kind, Light, WIDTH};

/// Street lamps: height of the head, reach (m).
const LAMP: [f32; 2] = [4.6, 7.5];
/// Lamps above the entrances: height, reach, strength.
const DOOR: [f32; 3] = [2.45, 4.0, 0.35];
/// Signs: height above the ground when unknown, reach (m).
const SIGN: [f32; 2] = [3.1, 7.0];
/// Reach of the light through a pane (m).
const PANE: f32 = 6.0;

#[derive(GodotClass)]
#[class(no_init, base = RefCounted)]
pub struct StreetLightNative;

#[godot_api]
impl StreetLightNative {
    /// `lamps`: feet of the street lamps; `signs`: middle of the lower edge above the ground, x =
    /// along with its length, z = out of the wall; `doors`: feet of the entrance lamps; `panes`:
    /// middle of the foot of the wall, x = along with its length, y = from lower to upper edge
    /// (length) with the lower one in `sills`, z = out of the wall. Colors as shown.
    /// Result: `grid` (corner x, z, columns, rows), `width`, `height`, `data` (four floats each).
    #[func]
    #[allow(clippy::too_many_arguments)]
    fn grid(
        lamps: PackedVector3Array,
        lamp_colors: PackedColorArray,
        signs: Array<Transform3D>,
        sign_colors: PackedColorArray,
        doors: PackedVector3Array,
        panes: Array<Transform3D>,
        sills: PackedFloat32Array,
        warm: Color,
    ) -> VarDictionary {
        let mut all: Vec<Light> = Vec::new();
        for (at, color) in lamps.as_slice().iter().zip(lamp_colors.as_slice()) {
            all.push(lamp(*at, *color, LAMP, 1.0));
        }
        for at in doors.as_slice() {
            all.push(lamp(*at, warm, [DOOR[0], DOOR[1]], DOOR[2]));
        }
        for (t, color) in signs.iter_shared().zip(sign_colors.as_slice()) {
            all.push(on_wall(Kind::Tube, t, *color, [SIGN[0]; 2], SIGN[1]));
        }
        for (t, sill) in panes.iter_shared().zip(sills.as_slice()) {
            let y = [*sill, sill + t.basis.col_b().length()];
            all.push(on_wall(Kind::Opening, t, warm, y, PANE));
        }
        let g = Grid::of(&all);
        let bytes: Vec<u8> = g.data.iter().flat_map(|v| v.to_le_bytes()).collect();
        let mut out = VarDictionary::new();
        let place = Vector4::new(g.corner[0], g.corner[1], g.size[0] as f32, g.size[1] as f32);
        out.set("grid", place);
        out.set("width", WIDTH as i64);
        out.set("height", g.rows() as i64);
        out.set("data", &PackedByteArray::from(bytes));
        out
    }
}

fn bits(c: Color) -> u32 {
    let part = |v: f32| (v.clamp(0.0, 1.0) * 255.0).round() as u32;
    part(c.r) << 16 | part(c.g) << 8 | part(c.b)
}

fn lamp(at: Vector3, color: Color, [high, reach]: [f32; 2], strength: f32) -> Light {
    Light {
        kind: Kind::Lamp,
        at: [at.x, at.y, at.z],
        color: bits(color),
        face: [0.0; 2],
        strength,
        half: 0.0,
        y: [high; 2],
        reach,
    }
}

fn on_wall(kind: Kind, t: Transform3D, color: Color, y: [f32; 2], reach: f32) -> Light {
    let out = t.basis.col_c().normalized_or_zero();
    Light {
        kind,
        at: [t.origin.x, t.origin.y, t.origin.z],
        color: bits(color),
        face: [out.x, out.z],
        strength: 1.0,
        half: t.basis.col_a().length() * 0.5,
        y,
        reach,
    }
}
