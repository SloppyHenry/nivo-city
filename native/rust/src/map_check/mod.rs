//! Map check of the editor (counterpart of `MapCheck` in `src/build/maps/`): loose ends,
//! separate network parts, steep streets, tight curves, buildings without street or in the
//! water, streets in the water, player start, stops, tunnels, zones and no-go areas. Input comes packed from
//! `MapCheckPack`; the output is five floats per finding (kind, x, z, a, b), the German text
//! is made in GDScript (`MapCheckText`).

mod areas;
mod index;
mod input;
mod net;
mod place;
mod shape;
mod water;

#[cfg(test)]
mod areas_tests;
#[cfg(test)]
mod tests;

use crate::water::river::RiverPoint;
use godot::prelude::*;
use input::{House, Input, Out, Plaza, Seg, Start};

#[derive(GodotClass)]
#[class(no_init, base = RefCounted)]
pub struct MapCheckNative;

#[godot_api]
impl MapCheckNative {
    /// All findings of the packed map `d` (keys see `MapCheckPack`).
    #[func]
    fn run(d: VarDictionary) -> PackedFloat32Array {
        let inp = unpack(&d);
        let v: Vec<f32> = check(&inp)
            .iter()
            .flat_map(|f| [f.kind as i32 as f32, f.x, f.z, f.a, f.b])
            .collect();
        PackedFloat32Array::from(v.as_slice())
    }
}

/// Runs every rule.
pub fn check(inp: &Input) -> Vec<input::Finding> {
    let idx = index::EdgeIndex::build(inp);
    let deg = net::degrees(inp);
    let mut out = Out::default();
    place::start(inp, &idx, &mut out);
    net::islands(inp, &idx, &mut out);
    net::loose_ends(inp, &idx, &deg, &mut out);
    shape::grades(inp, &mut out);
    shape::curves(inp, &mut out);
    place::streets_in_water(inp, &mut out);
    place::houses(inp, &idx, &mut out);
    place::stops(inp, &idx, &mut out);
    place::tunnels(inp, &deg, &mut out);
    areas::starts(inp, &mut out);
    areas::zone_streets(inp, &idx, &mut out);
    areas::zone_overlaps(inp, &mut out);
    out.list
}

fn floats(d: &VarDictionary, key: &str) -> Vec<f32> {
    d.get(key)
        .and_then(|v| v.try_to::<PackedFloat32Array>().ok())
        .map(|a| a.as_slice().to_vec())
        .unwrap_or_default()
}

fn ints(d: &VarDictionary, key: &str) -> Vec<i32> {
    d.get(key)
        .and_then(|v| v.try_to::<PackedInt32Array>().ok())
        .map(|a| a.as_slice().to_vec())
        .unwrap_or_default()
}

fn unpack(d: &VarDictionary) -> Input {
    let pts: Vec<[f32; 3]> = floats(d, "pts")
        .as_chunks::<3>()
        .0
        .iter()
        .map(|c| [c[0], c[1], c[2]])
        .collect();
    let node_count = d
        .get("nodes")
        .and_then(|v| v.try_to::<i64>().ok())
        .unwrap_or(0)
        .max(0) as usize;
    let segs = ints(d, "segs")
        .as_chunks::<6>()
        .0
        .iter()
        .map(|c| [0, 1, 2, 3, 4, 5].map(|i| c[i].max(0) as usize))
        .zip(ints(d, "segs").as_chunks::<6>().0.iter().map(|c| c[3]))
        .filter(|(c, _)| c[0] + c[1] <= pts.len() && c[4] < node_count && c[5] < node_count)
        .map(|(c, flags)| Seg {
            start: c[0],
            count: c[1],
            cls: c[2],
            flags,
            a: c[4],
            b: c[5],
        })
        .collect();
    let plazas = floats(d, "plazas")
        .as_chunks::<5>()
        .0
        .iter()
        .map(|c| Plaza {
            x: c[0],
            z: c[1],
            rx: c[2],
            rz: c[3],
            angle: c[4],
        })
        .collect();
    let houses = floats(d, "houses")
        .as_chunks::<5>()
        .0
        .iter()
        .map(|c| House {
            x: c[0],
            z: c[1],
            rot: c[2],
            hx: c[3],
            hz: c[4],
        })
        .collect();
    let st = floats(d, "start");
    let start = if st.len() >= 4 {
        Start {
            x: st[0],
            z: st[1],
            rot: st[2],
            set: st[3] > 0.5,
        }
    } else {
        Start::default()
    };
    Input {
        pts,
        segs,
        node_count,
        grades: floats(d, "grades"),
        radii: floats(d, "radii"),
        anchors: floats(d, "anchors")
            .as_chunks::<3>()
            .0
            .iter()
            .map(|c| [c[0], c[1], c[2]])
            .collect(),
        plazas,
        houses,
        stops: floats(d, "stops")
            .as_chunks::<2>()
            .0
            .iter()
            .map(|c| [c[0], c[1]])
            .collect(),
        start,
        water: unpack_water(d),
        tunnels: d
            .get("tunnels")
            .and_then(|v| v.try_to::<bool>().ok())
            .unwrap_or(false),
        zones: areas::unpack(&floats(d, "zones"), &ints(d, "zone_counts")),
        blocked: areas::unpack(&floats(d, "blocked"), &ints(d, "blocked_counts")),
        starts: floats(d, "starts")
            .as_chunks::<2>()
            .0
            .iter()
            .map(|c| [c[0], c[1]])
            .collect(),
    }
}

fn unpack_water(d: &VarDictionary) -> water::Water {
    let info = floats(d, "w_info");
    let mut w = water::Water::default();
    if info.len() >= 5 {
        w.ox = info[0];
        w.oz = info[1];
        w.cell = info[2];
        w.cols = info[3].max(0.0) as usize;
        w.rows = info[4].max(0.0) as usize;
    }
    let n = w.cols * w.rows;
    w.heights = floats(d, "w_heights");
    let mask = d
        .get("w_mask")
        .and_then(|v| v.try_to::<PackedByteArray>().ok())
        .map(|a| a.as_slice().to_vec())
        .unwrap_or_default();
    w.levels = vec![f32::NAN; n];
    for (i, m) in mask.iter().enumerate().take(n) {
        if *m != 0 {
            w.levels[i] = water::SEA_LEVEL;
        }
    }
    for c in floats(d, "w_lakes").as_chunks::<2>().0 {
        let i = c[0].max(0.0) as usize;
        if i < n {
            w.levels[i] = c[1];
        }
    }
    let rivers: Array<PackedFloat32Array> = d
        .get("w_rivers")
        .and_then(|v| v.try_to::<Array<PackedFloat32Array>>().ok())
        .unwrap_or_default();
    w.rivers = rivers
        .iter_shared()
        .map(|r| rivers_unpack(r.as_slice()))
        .collect();
    w.index();
    let canal = floats(d, "canal");
    if canal.len() == 4 {
        w.canal = Some([canal[0], canal[1], canal[2], canal[3]]);
    }
    w
}

fn rivers_unpack(v: &[f32]) -> Vec<RiverPoint> {
    v.as_chunks::<5>()
        .0
        .iter()
        .map(|c| RiverPoint {
            x: c[0],
            z: c[1],
            width: c[2],
            depth: c[3],
            level: c[4],
        })
        .collect()
}
