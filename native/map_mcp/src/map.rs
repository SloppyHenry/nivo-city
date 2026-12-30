//! One map in memory: the `karte.json` object (unknown keys are kept as read) plus the
//! decoded terrain. Writing derives `version` and `braucht` from the content like
//! `MapCodec.to_dict` / `MapFeatures.used` (checked against the game by `test_map_mcp.gd`).

use crate::terrain::{CELL, Terrain};
use serde_json::{Map as JMap, Value, json};

/// Every list key the game requires (`MapValidator`), with its default.
const REQUIRED_LISTS: [&str; 9] = [
    "max_steigung",
    "knoten",
    "segmente",
    "gebiete",
    "kanal",
    "plaetze",
    "tore",
    "wendehammer",
    "props",
];

pub struct Map {
    pub doc: JMap<String, Value>,
    pub terrain: Option<Terrain>,
}

impl Map {
    /// Empty map like `MapTemplates._blank`: `size` in m (width, depth), centred on 0.
    pub fn blank(name: &str, size: [f32; 2], seed: i64, half_max: f32) -> Map {
        let (hx, hz) = (size[0] * 0.5, size[1] * 0.5);
        let doc = json!({
            "version": 1,
            "name": name,
            "groesse": {"breite": size[0], "tiefe": size[1]},
            "grenzen": [-hx, -hz, hx, hz],
            "kern_halb": half_max.min(hx - 40.0),
            "startwert": seed,
            "spieler_start": {"x": 0.0, "z": 0.0, "rot": 0.0, "gesetzt": true},
            "max_steigung": [],
            "knoten": [],
            "segmente": [],
            "gebiete": [],
            "kanal": [],
            "plaetze": [],
            "tore": [],
            "wendehammer": [],
            "gebaeude": {"gesetzt": [], "entfernt": [], "startwert": 0},
            "gruen": {"flaechen": [], "objekte": []},
            "props": [],
            "haltepunkte": [],
            "viertel": [],
        });
        Map {
            doc: doc.as_object().cloned().unwrap_or_default(),
            terrain: None,
        }
    }

    pub fn from_value(v: Value) -> Result<Map, String> {
        let Value::Object(mut doc) = v else {
            return Err("not a JSON object".into());
        };
        let ver = doc
            .get("version")
            .and_then(Value::as_f64)
            .ok_or("version missing")?;
        if !(1.0..=3.0).contains(&ver) {
            return Err(format!("map format {ver} is not supported (1-3)"));
        }
        let terrain = match doc.remove("gelaende") {
            Some(t) if t.as_object().is_some_and(|o| !o.is_empty()) => Some(Terrain::decode(&t)?),
            _ => None,
        };
        let mut m = Map { doc, terrain };
        m.fill_defaults();
        Ok(m)
    }

    fn fill_defaults(&mut self) {
        for k in REQUIRED_LISTS {
            self.doc.entry(k).or_insert_with(|| json!([]));
        }
        self.doc
            .entry("gebaeude")
            .or_insert_with(|| json!({"gesetzt": [], "entfernt": [], "startwert": 0}));
        self.doc
            .entry("gruen")
            .or_insert_with(|| json!({"flaechen": [], "objekte": []}));
        for k in ["haltepunkte", "viertel"] {
            self.doc.entry(k).or_insert_with(|| json!([]));
        }
    }

    /// The `karte.json` value with `version`/`braucht` derived from the content.
    pub fn to_value(&self) -> Value {
        let mut d = self.doc.clone();
        d.remove("braucht");
        match &self.terrain {
            Some(t) if !t.is_flat() => {
                d.insert("gelaende".into(), t.encode());
            }
            _ => {
                d.remove("gelaende");
            }
        }
        for k in ["zonen", "orte", "starts"] {
            if d.get(k)
                .and_then(Value::as_array)
                .is_some_and(Vec::is_empty)
            {
                d.remove(k);
            }
        }
        let used = features(&d);
        let version = if !used.is_empty() {
            3
        } else if d.contains_key("gelaende") {
            2
        } else {
            1
        };
        d.insert("version".into(), json!(version));
        if version >= 3 {
            d.insert("braucht".into(), json!(used));
        }
        Value::Object(d)
    }

    pub fn list(&self, key: &str) -> &[Value] {
        self.doc
            .get(key)
            .and_then(Value::as_array)
            .map(Vec::as_slice)
            .unwrap_or(&[])
    }

    pub fn list_mut(&mut self, key: &str) -> &mut Vec<Value> {
        let v = self.doc.entry(key).or_insert_with(|| json!([]));
        if !v.is_array() {
            *v = json!([]);
        }
        v.as_array_mut().expect("array")
    }

    /// List inside an object key, e.g. `gebaeude.gesetzt`, `gruen.objekte`.
    pub fn sub(&self, key: &str, sub: &str) -> &[Value] {
        self.doc
            .get(key)
            .and_then(|o| o.get(sub))
            .and_then(Value::as_array)
            .map(Vec::as_slice)
            .unwrap_or(&[])
    }

    pub fn sub_mut(&mut self, key: &str, sub: &str) -> &mut Vec<Value> {
        let o = self.doc.entry(key).or_insert_with(|| json!({}));
        if !o.is_object() {
            *o = json!({});
        }
        let v = o
            .as_object_mut()
            .expect("object")
            .entry(sub)
            .or_insert_with(|| json!([]));
        if !v.is_array() {
            *v = json!([]);
        }
        v.as_array_mut().expect("array")
    }

    pub fn name(&self) -> &str {
        self.doc.get("name").and_then(Value::as_str).unwrap_or("")
    }

    /// Built-up area (x0, z0, x1, z1).
    pub fn bounds(&self) -> [f32; 4] {
        let b = self.list("grenzen");
        let f = |i: usize| b.get(i).and_then(Value::as_f64).unwrap_or(0.0) as f32;
        [f(0), f(1), f(2), f(3)]
    }

    pub fn canal(&self) -> Option<[f32; 4]> {
        let c = self.list("kanal");
        (c.len() == 4).then(|| [0, 1, 2, 3].map(|i| c[i].as_f64().unwrap_or(0.0) as f32))
    }

    /// Terrain, created flat (bounds plus `margin`) on first use, like the build mode.
    pub fn terrain_mut(&mut self, margin: f32) -> Result<&mut Terrain, String> {
        if self.terrain.is_none() {
            let b = self.bounds();
            let r = [b[0] - margin, b[1] - margin, b[2] + margin, b[3] + margin];
            self.terrain = Some(Terrain::create(r, CELL)?);
        }
        Ok(self.terrain.as_mut().expect("terrain"))
    }

    /// Ground height at (x, z); 0 on a flat map.
    pub fn ground(&self, x: f32, z: f32) -> f32 {
        self.terrain.as_ref().map_or(0.0, |t| t.height_at(x, z))
    }
}

/// Largest seed older games and servers accept.
const MAX_OLD_SEED: f64 = 20_000.0;

/// `MapFeatures.used`: sorted feature names the content needs.
pub fn features(d: &JMap<String, Value>) -> Vec<&'static str> {
    let segs = d.get("segmente").and_then(Value::as_array);
    let any_seg = |f: &dyn Fn(&Value) -> bool| segs.is_some_and(|s| s.iter().any(f));
    let filled = |k: &str| {
        d.get(k)
            .and_then(Value::as_array)
            .is_some_and(|a| !a.is_empty())
    };
    let ground = d.get("gelaende");
    let mut out = Vec::new();
    if any_seg(&|s| s.get("bauart").is_some()) {
        out.push("bauart");
    }
    if ground
        .and_then(|g| g.get("gewaesser"))
        .and_then(Value::as_array)
        .is_some_and(|a| !a.is_empty())
    {
        out.push("gewaesser");
    }
    if ground
        .and_then(|g| g.get("hafenbecken"))
        .and_then(Value::as_array)
        .is_some_and(|a| !a.is_empty())
    {
        out.push("hafenbecken");
    }
    let berth = |p: &Value| p.get("art").and_then(Value::as_str) == Some("liegeplatz");
    let places = d.get("orte").and_then(Value::as_array);
    if places.is_some_and(|l| l.iter().any(berth)) {
        out.push("liegeplatz");
    }
    if filled("orte") {
        out.push("orte");
    }
    if any_seg(&|s| {
        s.get("profil")
            .and_then(Value::as_array)
            .is_some_and(|p| !p.is_empty())
    }) {
        out.push("profil");
    }
    if d.get("rand").is_some_and(Value::is_object) {
        out.push("rand");
    }
    let ps = d.get("spieler_start");
    let start_extra = ps.is_some_and(|p| p.get("modus").is_some() || p.get("name").is_some());
    if filled("starts") || start_extra {
        out.push("starts");
    }
    // Same rule as `MapFeatures` in the game: older versions refuse larger seeds.
    let big = |v: Option<&Value>| {
        v.and_then(Value::as_f64)
            .is_some_and(|x| x.abs() > MAX_OLD_SEED)
    };
    if big(d.get("startwert")) || big(d.get("gebaeude").and_then(|g| g.get("startwert"))) {
        out.push("startwert");
    }
    if any_seg(&|s| s.get("trasse").is_some()) {
        out.push("trasse");
    }
    // Same rule as `MapMetro.used` in the game.
    let metro = |k: &str| {
        let list = d.get("ubahn").and_then(|u| u.get(k));
        list.and_then(Value::as_array)
            .is_some_and(|a| !a.is_empty())
    };
    if ["linien", "bahnhoefe", "strecken"].into_iter().any(metro) {
        out.push("ubahn");
    }
    if d.get("umgebung").is_some_and(Value::is_object) {
        out.push("umgebung");
    }
    if ground
        .and_then(|g| g.get("wasserbau"))
        .is_some_and(|w| w.as_object().is_some_and(|o| !o.is_empty()))
    {
        out.push("wasserbau");
    }
    if filled("zonen") {
        out.push("zonen");
    }
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_subway_is_kept_and_needs_its_feature() {
        let used = |v: Value| features(v.as_object().unwrap());
        let metro = json!({"linien": [], "bahnhoefe": [{"id": 1}], "strecken": []});
        assert_eq!(
            used(json!({"ubahn": metro, "umgebung": {}, "startwert": 30000})),
            ["startwert", "ubahn", "umgebung"]
        );
        assert!(used(json!({"ubahn": {"bahnhoefe": []}})).is_empty());
    }

    #[test]
    fn harbour_basins_need_their_feature() {
        let used = |v: Value| features(v.as_object().unwrap());
        let basin = json!([{"punkte": [[0, 0], [9, 0], [0, 9]], "tiefe": 3.5}]);
        assert_eq!(
            used(json!({"gelaende": {"hafenbecken": basin}})),
            ["hafenbecken"]
        );
        assert!(used(json!({"gelaende": {"hafenbecken": []}})).is_empty());
    }

    #[test]
    fn large_seeds_need_a_feature() {
        let used = |v: Value| features(v.as_object().unwrap());
        assert!(used(json!({"startwert": 20000})).is_empty());
        assert_eq!(used(json!({"startwert": 20001})), ["startwert"]);
        assert_eq!(
            used(json!({"startwert": 7, "gebaeude": {"startwert": -999_999}})),
            ["startwert"]
        );
    }

    #[test]
    fn berths_need_a_feature_of_their_own() {
        let used = |art: &str| {
            let v = json!({"orte": [{"art": art, "x": 1, "z": 2}]});
            features(v.as_object().unwrap())
        };
        assert_eq!(used("aussicht"), ["orte"]);
        assert_eq!(used("liegeplatz"), ["liegeplatz", "orte"]);
    }
}
