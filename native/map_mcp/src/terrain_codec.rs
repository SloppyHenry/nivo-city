//! `gelaende` of `karte.json` <-> [`Terrain`] (`TerrainCodec` in the game): heights as
//! float32, water and soil as bytes, each zlib-packed (Godot's `COMPRESSION_DEFLATE`) and
//! base64. Rivers and lakes are the plain list `gewaesser`.

use crate::streets::r3;
use crate::terrain::{MAX_CELLS, Terrain};
use crate::water::river::RiverPoint;
use base64::Engine;
use base64::engine::general_purpose::STANDARD;
use flate2::Compression;
use flate2::read::ZlibDecoder;
use flate2::write::ZlibEncoder;
use serde_json::{Map as JMap, Value, json};
use std::io::{Read, Write};

impl Terrain {
    pub fn decode(v: &Value) -> Result<Terrain, String> {
        let num = |k: &str| {
            v.get(k)
                .and_then(Value::as_f64)
                .ok_or(format!("gelaende.{k} missing"))
        };
        let (cols, rows, cell) = (
            num("breite")? as usize,
            num("tiefe")? as usize,
            num("zelle")? as f32,
        );
        if cols < 2 || rows < 2 || cols * rows > MAX_CELLS || !(2.0..=64.0).contains(&cell) {
            return Err("gelaende: bad grid size".into());
        }
        let o = v
            .get("ursprung")
            .and_then(Value::as_array)
            .ok_or("gelaende.ursprung missing")?;
        let n = cols * rows;
        let hb = unpack(v.get("hoehe"), n * 4)?;
        let heights = hb
            .as_chunks::<4>()
            .0
            .iter()
            .map(|c| f32::from_le_bytes(*c))
            .collect();
        let mut t = Terrain {
            ox: o.first().and_then(Value::as_f64).unwrap_or(0.0) as f32,
            oz: o.get(1).and_then(Value::as_f64).unwrap_or(0.0) as f32,
            cell,
            cols,
            rows,
            heights,
            water: unpack(v.get("wasser"), n)?,
            soil: unpack(v.get("boden"), n)?,
            rivers: Vec::new(),
            lakes: Vec::new(),
            rest: JMap::new(),
        };
        for w in v
            .get("gewaesser")
            .and_then(Value::as_array)
            .into_iter()
            .flatten()
        {
            match w.get("art").and_then(Value::as_str) {
                Some("fluss") => t.rivers.push(river_points(w)),
                Some("see") => {
                    let p = w
                        .get("punkt")
                        .and_then(Value::as_array)
                        .ok_or("see.punkt")?;
                    let f = |i: usize| p.get(i).and_then(Value::as_f64).unwrap_or(0.0) as f32;
                    let lv = w.get("pegel").and_then(Value::as_f64).unwrap_or(0.0) as f32;
                    t.lakes.push(([f(0), f(1)], lv));
                }
                _ => return Err("gewaesser: unknown kind".into()),
            }
        }
        for (k, val) in v.as_object().into_iter().flatten() {
            if !matches!(
                k.as_str(),
                "ursprung"
                    | "zelle"
                    | "breite"
                    | "tiefe"
                    | "hoehe"
                    | "wasser"
                    | "boden"
                    | "gewaesser"
            ) {
                t.rest.insert(k.clone(), val.clone());
            }
        }
        Ok(t)
    }

    pub fn encode(&self) -> Value {
        let hb: Vec<u8> = self.heights.iter().flat_map(|h| h.to_le_bytes()).collect();
        let mut out = json!({
            "ursprung": [self.ox, self.oz],
            "zelle": self.cell,
            "breite": self.cols,
            "tiefe": self.rows,
            "hoehe": pack(&hb),
            "wasser": pack(&self.water),
            "boden": pack(&self.soil),
        });
        let mut list: Vec<Value> = self
            .rivers
            .iter()
            .map(|r| {
                let pts: Vec<Value> = r
                    .iter()
                    .map(|p| json!([r3(p.x), r3(p.z), r3(p.width), r3(p.depth), r3(p.level)]))
                    .collect();
                json!({"art": "fluss", "punkte": pts})
            })
            .collect();
        for (p, lv) in &self.lakes {
            list.push(json!({"art": "see", "punkt": [r3(p[0]), r3(p[1])], "pegel": r3(*lv)}));
        }
        let o = out.as_object_mut().expect("object");
        if !list.is_empty() {
            o.insert("gewaesser".into(), Value::Array(list));
        }
        for (k, v) in &self.rest {
            o.insert(k.clone(), v.clone());
        }
        out
    }
}

fn river_points(w: &Value) -> Vec<RiverPoint> {
    let mut out = Vec::new();
    for p in w
        .get("punkte")
        .and_then(Value::as_array)
        .into_iter()
        .flatten()
    {
        let f = |i: usize| p.get(i).and_then(Value::as_f64).unwrap_or(0.0) as f32;
        out.push(RiverPoint {
            x: f(0),
            z: f(1),
            width: f(2),
            depth: f(3),
            level: f(4),
        });
    }
    let mut levels: Vec<f32> = out.iter().map(|p| p.level).collect();
    crate::water::river::monotone(&mut levels);
    for (p, l) in out.iter_mut().zip(levels) {
        p.level = l;
    }
    out
}

fn pack(b: &[u8]) -> String {
    let mut e = ZlibEncoder::new(Vec::new(), Compression::default());
    e.write_all(b).expect("memory write");
    STANDARD.encode(e.finish().expect("memory write"))
}

fn unpack(v: Option<&Value>, size: usize) -> Result<Vec<u8>, String> {
    let s = v
        .and_then(Value::as_str)
        .ok_or("gelaende: packed field missing")?;
    let raw = STANDARD.decode(s).map_err(|_| "gelaende: bad base64")?;
    let mut out = Vec::with_capacity(size);
    ZlibDecoder::new(raw.as_slice())
        .take(size as u64 + 1)
        .read_to_end(&mut out)
        .map_err(|_| "gelaende: bad deflate data")?;
    if out.len() != size {
        return Err("gelaende: wrong field size".into());
    }
    Ok(out)
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::terrain::CELL;

    #[test]
    fn codec_round_trip() {
        let mut t = Terrain::create([-100.0, -80.0, 100.0, 80.0], CELL).unwrap();
        t.heights[5] = 3.5;
        t.water[7] = 1;
        t.lakes.push(([1.0, 2.0], 4.0));
        let back = Terrain::decode(&t.encode()).unwrap();
        assert_eq!(back.cols, 25);
        assert_eq!(back.rows, 20);
        assert_eq!(back.heights[5], 3.5);
        assert_eq!(back.water[7], 1);
        assert_eq!(back.lakes.len(), 1);
    }
}
