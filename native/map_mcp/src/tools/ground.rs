//! Terrain and water tools.

use super::*;
use crate::brush::{self, Brush};
use crate::catalog;
use crate::geo;
use crate::height_file::HeightFile;
use crate::sculpt;
use crate::water::river;

const OPS: [&str; 10] = [
    "raise", "lower", "flatten", "level", "smooth", "ramp", "plateau", "noise", "erosion", "soil",
];

pub fn specs() -> Vec<Value> {
    let soils = catalog::get().list_of(&["soils"]);
    vec![
        spec(
            "terrain_generate",
            "Generate the terrain with the game's landscape generator (same as the editor's 'Landschaft erzeugen'). Heights under existing streets and houses are kept. Templates: 0 Flach mit Kanal, 1 Flusstal, 2 Küstenstadt, 3 Hügelstadt (default), 4 Bergkessel. Sliders override the template values. Ground that ends up below -0.4 m becomes water, also with meer 0 and fluss 0; dry it with water_sea remove=true or lift it.",
            json!({
                "map": p_map(),
                "template": {"type": "integer", "minimum": 0, "maximum": 4},
                "seed": {"type": "integer"},
                "relief": p_num("Mountain height 0-1.5."), "rauheit": p_num("Ruggedness 0-1."),
                "huegel": p_num("Hills 0-1.5."), "taeler": p_num("Valleys 0-1.5."),
                "fluss": p_num("Rivers 0-1.5 (0 = none)."), "meer": p_num("Sea share 0-1."),
                "stadt": p_num("Radius of the flat town core in m (0-1500)."),
                "terrassen": p_num("Terraces 0-1."), "erosion": p_num("Erosion 0-1.5."),
            }),
            &["map"],
        ),
        spec(
            "terrain_from_file",
            "Replace the whole terrain by a height field from a file in the folder of the map (below the maps folder). The file is raw: little-endian 32-bit floats in m, row by row from north to south, each row from west to east. The first sample lies at (x0, z0), the next ones 'step' m apart; between samples the height is interpolated, outside the field its edge continues. Heights are limited to -8..300 m. Ground below -0.4 m becomes sea water, former rivers and lakes are removed. Heights under existing streets and houses are kept.",
            json!({
                "map": p_map(),
                "file": p_str("File name without folders, e.g. gelaende.f32."),
                "x0": p_num("x of the first sample."), "z0": p_num("z of the first sample."),
                "step": p_num("Distance of the samples in m (1-100)."),
                "cols": {"type": "integer", "minimum": 2, "description": "Samples per row."},
                "rows": {"type": "integer", "minimum": 2, "description": "Number of rows."},
            }),
            &["map", "file", "x0", "z0", "step", "cols", "rows"],
        ),
        spec(
            "terrain_brush",
            "Terrain brush along a stroke (one point = one dab). raise/lower by 'amount' m per dab (along a line the dabs overlap and add up to a multiple; one point gives exactly 'amount', plateau or ramp an exact height), flatten to 'height' (soft edge), level (like flatten, inner 70 % exactly at 'height'), smooth, ramp (even slope along the whole line, also with bends, 'height' to 'height_end', 'radius' = half width), plateau (only lifts, up to 'height'), noise (natural unevenness of 'amount' m), erosion (gullies, 'amount' = passes), soil (paint the ground type 'soil', see catalog limits). Cells under streets keep their height.",
            json!({
                "map": p_map(),
                "op": p_enum("Brush.", &OPS),
                "points": p_points("Stroke [[x, z], ...]."),
                "radius": p_num("Brush radius in m (4-400, default 40)."),
                "strength": p_num("0-1 (default 1; smooth: per dab)."),
                "amount": p_num("raise/lower: meters at the centre (default 5); noise: amplitude in m (default 4); erosion: passes (1-40, default 10)."),
                "height": p_num("flatten, level, plateau, ramp start: target height in m."),
                "height_end": p_num("ramp: height at the last point."),
                "soil": p_enum("soil: ground type.", &soils.iter().map(String::as_str).collect::<Vec<_>>()),
                "seed": {"type": "integer", "description": "noise, erosion: pattern."},
            }),
            &["map", "op", "points"],
        ),
        spec(
            "water_sea",
            "Paint sea inside a polygon: cells become sea water (level -0.4 m), ground lowered to 'depth' below.",
            json!({"map": p_map(), "polygon": p_points("Polygon [[x, z], ...]."), "depth": p_num("Ground below sea level in m (default 3)."),
                "remove": {"type": "boolean", "description": "Make the cells land again instead (ground at 0.5 m)."}}),
            &["map", "polygon"],
        ),
        spec(
            "water_river",
            "Add a river along a line (the game computes bed and banks; the level never rises downstream).",
            json!({"map": p_map(), "points": p_points("River line [[x, z], ...], at least 2."),
                "width": p_num("Width in m (2-200, default 12)."), "depth": p_num("Depth below the level in m (0.5-20, default 2.5).")}),
            &["map", "points"],
        ),
        spec(
            "water_lake",
            "Add a lake: the depression around (x, z) below 'level' fills with water (needs a hollow in the terrain; lower the ground first with terrain_brush).",
            json!({"map": p_map(), "x": p_num("x"), "z": p_num("z"), "level": p_num("Water level in m.")}),
            &["map", "x", "z", "level"],
        ),
    ]
}

pub fn call(s: &mut Session, name: &str, a: &Value) -> Option<Out> {
    let id = match id_arg(a) {
        Ok(id) => id.to_string(),
        Err(e) => {
            return matches!(
                name,
                "terrain_generate"
                    | "terrain_from_file"
                    | "terrain_brush"
                    | "water_sea"
                    | "water_river"
                    | "water_lake"
            )
            .then_some(Err(e));
        }
    };
    Some(match name {
        "terrain_generate" => {
            let mut d = a.clone();
            if let Some(t) = a.get("template") {
                d["vorlage"] = t.clone();
            }
            s.edit(&id, |m| sculpt::generate(m, &d)).and_then(text)
        }
        "terrain_from_file" => from_file(s, &id, a),
        "terrain_brush" => brush(s, &id, a),
        "water_sea" => sea(s, &id, a),
        "water_river" => river_add(s, &id, a),
        "water_lake" => lake(s, &id, a),
        _ => return None,
    })
}

fn from_file(s: &mut Session, id: &str, a: &Value) -> Out {
    let name = self::s(a, "file")?;
    let plain = |c: char| c.is_ascii_alphanumeric() || matches!(c, '_' | '-' | '.');
    if name.is_empty() || name.starts_with('.') || !name.chars().all(plain) {
        return Err("file: a plain file name in the folder of the map".into());
    }
    let size = |k: &str| a.get(k).and_then(Value::as_u64).unwrap_or(0) as usize;
    let path = s.cfg.user_dir(id)?.join(name);
    let field = HeightFile::read(
        &path,
        [f(a, "x0")?, f(a, "z0")?],
        f(a, "step")?,
        [size("cols"), size("rows")],
    )?;
    s.edit(id, |m| field.apply(m)).and_then(text)
}

fn brush(s: &mut Session, id: &str, a: &Value) -> Out {
    let pts = points(a, "points", 1)?;
    let radius = f_or(a, "radius", 40.0)?.clamp(4.0, 400.0);
    let strength = f_or(a, "strength", 1.0)?.clamp(0.0, 1.0);
    let seed = a.get("seed").and_then(Value::as_u64).unwrap_or(1) as u32;
    let op = match super::s(a, "op")? {
        "raise" => Brush::Raise(f_or(a, "amount", 5.0)?.abs()),
        "lower" => Brush::Raise(-f_or(a, "amount", 5.0)?.abs()),
        "flatten" => Brush::Flatten(f(a, "height")?),
        "level" => Brush::Level(f(a, "height")?),
        "plateau" => Brush::Plateau(f(a, "height")?),
        "noise" => Brush::Noise(f_or(a, "amount", 4.0)?.clamp(0.0, 40.0), seed),
        "erosion" => Brush::Erosion(f_or(a, "amount", 10.0)?.clamp(1.0, 40.0) as u32, seed),
        "soil" => {
            let name = super::s(a, "soil")?;
            let k = catalog::get().list_of(&["soils"]);
            let k = k.iter().position(|n| n == name);
            Brush::Soil(k.ok_or(format!("unknown soil {name}"))? as u8)
        }
        "smooth" => Brush::Smooth,
        "ramp" => {
            if pts.len() < 2 {
                return Err("ramp needs two points".into());
            }
            Brush::Ramp {
                from: f(a, "height")?,
                to: f(a, "height_end")?,
            }
        }
        o => return Err(format!("unknown op {o}")),
    };
    let n = s.edit(id, |m| brush::brush(m, &pts, radius, strength, op))?;
    text(json!({"ok": true, "cells_changed": n}))
}

fn sea(s: &mut Session, id: &str, a: &Value) -> Out {
    let poly = points(a, "polygon", 3)?;
    let depth = f_or(a, "depth", 3.0)?.clamp(0.5, 8.0);
    let remove = b_or(a, "remove", false);
    let n = s.edit(id, |m| {
        let t = m.terrain_mut(sculpt::margin())?;
        let mut n = 0;
        for i in 0..t.cols * t.rows {
            let c = t.center(i);
            if geo::inside(&poly, [c.0, c.1]) {
                if remove {
                    t.water[i] = 0;
                    t.heights[i] = t.heights[i].max(0.5);
                } else {
                    t.water[i] = 1;
                    t.heights[i] = t.heights[i].min(-0.4 - depth);
                }
                n += 1;
            }
        }
        sculpt::refit_streets(m);
        Ok(n)
    })?;
    text(json!({"ok": true, "cells": n}))
}

fn river_add(s: &mut Session, id: &str, a: &Value) -> Out {
    let pts = points(a, "points", 2)?;
    let width = f_or(a, "width", 12.0)?.clamp(2.0, 200.0);
    let depth = f_or(a, "depth", 2.5)?.clamp(0.5, 20.0);
    let n = s.edit(id, |m| {
        let t = m.terrain_mut(sculpt::margin())?;
        let line: Vec<(f32, f32)> = pts.iter().map(|p| (p[0], p[1])).collect();
        let r = river::build(&t.grid(), &line, width, depth, 6.0);
        if r.len() < 2 {
            return Err("river could not be built (line too short or outside the terrain)".into());
        }
        if t.rivers.len() + t.lakes.len() >= 256 {
            return Err("at most 256 rivers and lakes".into());
        }
        let n = r.len();
        t.rivers.push(r);
        Ok(n)
    })?;
    text(json!({"ok": true, "river_points": n}))
}

fn lake(s: &mut Session, id: &str, a: &Value) -> Out {
    let (x, z, level) = (f(a, "x")?, f(a, "z")?, f(a, "level")?);
    let cells = s.edit(id, |m| {
        let t = m.terrain_mut(sculpt::margin())?;
        t.lakes.push(([x, z], level));
        let (cells, lv) = t.lake_cells().pop().unwrap_or_default();
        if cells.is_empty() {
            return Err(format!(
                "no hollow below {level} m at ({x}, {z}); ground there is {:.1} m",
                t.height_at(x, z)
            ));
        }
        Ok((cells.len(), lv))
    })?;
    text(json!({"ok": true, "cells": cells.0, "level": cells.1}))
}
