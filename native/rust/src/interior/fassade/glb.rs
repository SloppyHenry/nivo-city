//! Minimal reader for the project's GLB models: triangles per mesh node, material names and
//! the metadata (extras) of the root nodes. No textures, skins or compressed meshes.

use serde_json::{Map, Value};

use super::{V3, kreuz, mal, plus};

/// One surface of a mesh node.
pub struct Teil {
    pub name: String,
    pub material: String,
    pub dreiecke: Vec<[V3; 3]>,
}

#[derive(Default)]
pub struct Modell {
    pub extras: Map<String, Value>,
    pub teile: Vec<Teil>,
}

/// Rotation, scale and translation applied to points.
#[derive(Clone, Copy)]
struct Lage {
    achsen: [V3; 3],
    ort: V3,
}

impl Lage {
    const NULL: Lage = Lage {
        achsen: [[1.0, 0.0, 0.0], [0.0, 1.0, 0.0], [0.0, 0.0, 1.0]],
        ort: [0.0; 3],
    };

    fn drehen(&self, p: V3) -> V3 {
        let [a, b, c] = self.achsen;
        plus(plus(mal(a, p[0]), b, p[1]), c, p[2])
    }

    fn punkt(&self, p: V3) -> V3 {
        plus(self.drehen(p), self.ort, 1.0)
    }

    fn mit(&self, kind: &Lage) -> Lage {
        Lage {
            achsen: kind.achsen.map(|a| self.drehen(a)),
            ort: self.punkt(kind.ort),
        }
    }

    fn von_knoten(n: &Value) -> Lage {
        if let Some(m) = zahlen::<16>(&n["matrix"]) {
            return Lage {
                achsen: [[m[0], m[1], m[2]], [m[4], m[5], m[6]], [m[8], m[9], m[10]]],
                ort: [m[12], m[13], m[14]],
            };
        }
        let [x, y, z, w] = zahlen::<4>(&n["rotation"]).unwrap_or([0.0, 0.0, 0.0, 1.0]);
        let s = zahlen::<3>(&n["scale"]).unwrap_or([1.0; 3]);
        let drehen = |p: V3| {
            let q = [x, y, z];
            let t = mal(kreuz(q, p), 2.0);
            plus(plus(p, t, w), kreuz(q, t), 1.0)
        };
        Lage {
            achsen: [
                drehen([s[0], 0.0, 0.0]),
                drehen([0.0, s[1], 0.0]),
                drehen([0.0, 0.0, s[2]]),
            ],
            ort: zahlen::<3>(&n["translation"]).unwrap_or([0.0; 3]),
        }
    }
}

fn zahlen<const N: usize>(v: &Value) -> Option<[f64; N]> {
    let list: Vec<f64> = v.as_array()?.iter().filter_map(Value::as_f64).collect();
    list.try_into().ok()
}

struct Datei<'a> {
    json: Value,
    bin: &'a [u8],
}

/// The model in `bytes` (binary glTF 2).
pub fn lesen(bytes: &[u8]) -> Result<Modell, String> {
    let u32_an = |at: usize| -> Option<usize> {
        let b = bytes.get(at..at + 4)?;
        Some(u32::from_le_bytes(b.try_into().ok()?) as usize)
    };
    if bytes.get(..4) != Some(b"glTF") {
        return Err("no GLB file".into());
    }
    let kurz = || "cut off".to_string();
    let laenge = u32_an(12).ok_or_else(kurz)?;
    let json = bytes.get(20..20 + laenge).ok_or_else(kurz)?;
    let start = 28 + laenge;
    let bin = u32_an(20 + laenge).map_or(&[][..], |l| bytes.get(start..start + l).unwrap_or(&[]));
    let datei = Datei {
        json: serde_json::from_slice(json).map_err(|e| e.to_string())?,
        bin,
    };
    let mut out = Modell::default();
    let szene = datei.json["scene"].as_u64().unwrap_or(0) as usize;
    for w in liste(&datei.json["scenes"][szene]["nodes"]) {
        let knoten = &datei.json["nodes"][w];
        for (k, v) in knoten["extras"].as_object().into_iter().flatten() {
            out.extras.entry(k.clone()).or_insert_with(|| v.clone());
        }
        datei.knoten(w, &Lage::NULL, &mut out.teile)?;
    }
    Ok(out)
}

fn liste(v: &Value) -> impl Iterator<Item = usize> + '_ {
    v.as_array()
        .into_iter()
        .flatten()
        .filter_map(|i| i.as_u64().map(|i| i as usize))
}

impl Datei<'_> {
    fn knoten(&self, i: usize, eltern: &Lage, out: &mut Vec<Teil>) -> Result<(), String> {
        let n = &self.json["nodes"][i];
        let lage = eltern.mit(&Lage::von_knoten(n));
        if let Some(m) = n["mesh"].as_u64() {
            let mesh = &self.json["meshes"][m as usize];
            let name = n["name"].as_str().or(mesh["name"].as_str()).unwrap_or("");
            for p in mesh["primitives"].as_array().into_iter().flatten() {
                if p["mode"].as_u64().unwrap_or(4) != 4 {
                    continue;
                }
                let material = p["material"]
                    .as_u64()
                    .and_then(|m| self.json["materials"][m as usize]["name"].as_str());
                out.push(Teil {
                    name: name.to_string(),
                    material: material.unwrap_or("").to_string(),
                    dreiecke: self.dreiecke(p, &lage)?,
                });
            }
        }
        for k in liste(&n["children"]) {
            self.knoten(k, &lage, out)?;
        }
        Ok(())
    }

    fn dreiecke(&self, p: &Value, lage: &Lage) -> Result<Vec<[V3; 3]>, String> {
        let punkte: Vec<V3> = self
            .werte(&p["attributes"]["POSITION"], 3)?
            .as_chunks::<3>()
            .0
            .iter()
            .map(|c| lage.punkt(*c))
            .collect();
        let folge: Vec<usize> = if p["indices"].is_null() {
            (0..punkte.len()).collect()
        } else {
            let zahlen = self.werte(&p["indices"], 1)?;
            zahlen.into_iter().map(|i| i as usize).collect()
        };
        if folge.iter().any(|&i| i >= punkte.len()) {
            return Err("bad index".into());
        }
        Ok(folge
            .as_chunks::<3>()
            .0
            .iter()
            .map(|c| c.map(|i| punkte[i]))
            .collect())
    }

    /// Accessor `v` with `breite` numbers per element, flat.
    fn werte(&self, v: &Value, breite: usize) -> Result<Vec<f64>, String> {
        let zu = |v: &Value, k: &str| v[k].as_u64().unwrap_or(0) as usize;
        let i = v.as_u64().ok_or("no accessor")? as usize;
        let a = &self.json["accessors"][i];
        let art = zu(a, "componentType");
        let groesse = match art {
            5121 => 1,
            5123 => 2,
            5125 | 5126 => 4,
            _ => return Err(format!("component type {art}")),
        };
        let sicht = &self.json["bufferViews"][zu(a, "bufferView")];
        if a["bufferView"].is_null() || !a["sparse"].is_null() {
            return Err("sparse or empty accessor".into());
        }
        let start = zu(sicht, "byteOffset") + zu(a, "byteOffset");
        let schritt = match zu(sicht, "byteStride") {
            0 => groesse * breite,
            s => s,
        };
        let mut out = Vec::with_capacity(zu(a, "count") * breite);
        for e in 0..zu(a, "count") {
            for k in 0..breite {
                let at = start + e * schritt + k * groesse;
                let b = self.bin.get(at..at + groesse).ok_or("cut off")?;
                out.push(match art {
                    5121 => f64::from(b[0]),
                    5123 => f64::from(u16::from_le_bytes([b[0], b[1]])),
                    5125 => f64::from(u32::from_le_bytes([b[0], b[1], b[2], b[3]])),
                    _ => f64::from(f32::from_le_bytes([b[0], b[1], b[2], b[3]])),
                });
            }
        }
        Ok(out)
    }
}
