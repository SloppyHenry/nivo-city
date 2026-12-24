//! Reads what surrounds the subway from a dictionary of GDScript.

use super::site::{Road, Site};
use godot::prelude::*;

/// Numbers per street in `road_info`.
const INFO: usize = 5;

/// `map` has the keys of `MapCheckPack` for houses and water (missing ones: none) and
/// `roads`: one `PackedVector3Array` per street as the game builds it, with `road_info`: half
/// roadway, half width with sidewalks, kind it was built as (0, 2 bridge, 3 tunnel), 1 if
/// vehicles drive there, 1 if stations may snap to it.
pub fn site_of(map: &VarDictionary) -> Site {
    let lines: Array<PackedVector3Array> = map
        .get("roads")
        .and_then(|v| v.try_to().ok())
        .unwrap_or_default();
    let info: PackedFloat32Array = map
        .get("road_info")
        .and_then(|v| v.try_to().ok())
        .unwrap_or_default();
    let info = info.as_slice().as_chunks::<INFO>().0;
    let road = |(line, i): (PackedVector3Array, &[f32; INFO])| Road {
        line: line.as_slice().iter().map(|p| [p.x, p.y, p.z]).collect(),
        half: i[0],
        band: i[1].max(i[0]),
        forced: i[2] as u8,
        driven: i[3] > 0.5,
        main: i[4] > 0.5,
    };
    let roads: Vec<Road> = lines.iter_shared().zip(info).map(road).collect();
    let input = crate::map_check::unpack(map);
    Site::new(input.water, &roads, &input.houses)
}
