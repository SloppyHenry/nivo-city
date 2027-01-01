//! Charging stations the map brings along: posts set in the map editor and those of the
//! charging park. They charge like the ones chosen from the road network ([`super::saeulen`]).

use serde_json::Value;

use super::netz::{Punkt, abstand};
use super::saeulen::Saeule;

/// Posts per building model (x, z in the model); they face its −z.
const IN_MODELLEN: [(&str, &[Punkt]); 1] = [(
    "parken/park_lot_ev_hub",
    &[
        (-7.91, 8.75),
        (-4.33, 8.75),
        (-0.74, 8.75),
        (2.84, 8.75),
        (6.43, 8.75),
    ],
)];
/// The posts themselves (`greenery_catalog.gd`).
const PFOSTEN: &str = "props/e_ladesaeule";
/// A chosen station this close to one of these (m) is left out.
const NAH: f64 = 20.0;

/// Does `modell` ("group/model") have charging posts?
pub fn hat_saeulen(modell: &str) -> bool {
    modell.starts_with(PFOSTEN) || IN_MODELLEN.iter().any(|(m, _)| *m == modell)
}

/// Stations of the objects `[{modell, x, z, yaw}]`, the same ones in any order of the list.
pub fn lesen(raw: &Value) -> Vec<Saeule> {
    let mut out: Vec<Saeule> = Vec::new();
    for o in raw.as_array().into_iter().flatten() {
        let Some(modell) = o["modell"].as_str().filter(|m| hat_saeulen(m)) else {
            continue;
        };
        let (Some(x), Some(z)) = (o["x"].as_f64(), o["z"].as_f64()) else {
            continue;
        };
        let yaw = o["yaw"].as_f64().unwrap_or(0.0);
        let (art, orte) = (IN_MODELLEN.iter().find(|(m, _)| *m == modell))
            .map_or(("Ladesäule", &[(0.0, 0.0)][..]), |(_, p)| ("Ladepark", *p));
        for (px, pz) in orte {
            let ort = (
                x + px * yaw.cos() + pz * yaw.sin(),
                z - px * yaw.sin() + pz * yaw.cos(),
            );
            out.push(Saeule {
                // Of the place, not of the list: a running charge keeps its station when the
                // map gets another one.
                id: format!("g{:.0}_{:.0}", ort.0 * 10.0, ort.1 * 10.0),
                name: art.to_string(),
                x: (ort.0 * 10.0).round() / 10.0,
                z: (ort.1 * 10.0).round() / 10.0,
                yaw,
                gesetzt: true,
            });
        }
    }
    out.sort_by(|a, b| a.z.total_cmp(&b.z).then(a.x.total_cmp(&b.x)));
    out.dedup_by(|a, b| a.id == b.id);
    for art in ["Ladesäule", "Ladepark"] {
        for (i, s) in out.iter_mut().filter(|s| s.name == art).enumerate() {
            s.name = format!("{art} {}", i + 1);
        }
    }
    out
}

/// The chosen stations `auto` and the ones of the map.
pub fn mit(mut auto: Vec<Saeule>, gesetzt: Vec<Saeule>) -> Vec<Saeule> {
    auto.retain(|a| {
        gesetzt
            .iter()
            .all(|g| abstand((a.x, a.z), (g.x, g.z)) >= NAH)
    });
    auto.extend(gesetzt);
    auto
}

#[cfg(test)]
mod tests {
    use serde_json::json;

    use super::*;

    #[test]
    fn posts_of_the_map_are_stations() {
        let a = json!({"modell": "props/e_ladesaeule_neon", "x": 10.04, "z": 5.0, "yaw": 1.0});
        let b = json!({"modell": "props/e_ladesaeule", "x": -3.0, "z": 9.0, "yaw": 0.0});
        let bank = json!({"modell": "props/parkbank", "x": 0.0, "z": 0.0});
        let s = lesen(&json!([a, b, bank, a]));
        assert_eq!(s.len(), 2);
        assert_eq!(
            (s[0].id.as_str(), s[0].name.as_str()),
            ("g100_50", "Ladesäule 1")
        );
        assert_eq!((s[0].x, s[0].yaw, s[0].gesetzt), (10.0, 1.0, true));
        assert_eq!(s, lesen(&json!([b, a])), "whatever their order");
        assert!(lesen(&Value::Null).is_empty());
    }

    /// Every charging bay of the park has its post at the nose of the car.
    #[test]
    fn charging_park_has_a_post_per_bay() {
        let sites: Value =
            serde_json::from_str(include_str!("../parking/parking_sites.json")).unwrap();
        let modell = IN_MODELLEN[0].0;
        let s = lesen(&json!([{"modell": modell, "x": 0.0, "z": 0.0, "yaw": 0.0}]));
        assert_eq!(s.len(), 5);
        for bay in sites[modell]["felder"].as_array().unwrap() {
            if bay["art"] != "laden" {
                continue;
            }
            let at = (
                bay["at"][0].as_f64().unwrap(),
                bay["at"][1].as_f64().unwrap(),
            );
            let far = (s.iter().map(|p| abstand((p.x, p.z), at))).fold(f64::INFINITY, f64::min);
            assert!(far < 4.5, "{} {far}", bay["id"]);
        }
    }

    #[test]
    fn park_turns_with_its_house() {
        let o = json!({"modell": IN_MODELLEN[0].0, "x": 100.0, "z": 0.0,
            "yaw": std::f64::consts::FRAC_PI_2});
        // A quarter turn: the model's +z points to +x.
        assert!(lesen(&json!([o])).iter().all(|s| s.x == 108.8));
    }

    #[test]
    fn no_chosen_station_right_beside_one_of_the_map() {
        let s = |id: &str, x: f64| Saeule {
            id: id.into(),
            name: String::new(),
            x,
            z: 0.0,
            yaw: 0.0,
            gesetzt: false,
        };
        let out = mit(vec![s("s1", 0.0), s("s2", 100.0)], vec![s("g1", 5.0)]);
        let ids: Vec<&str> = out.iter().map(|s| s.id.as_str()).collect();
        assert_eq!(ids, ["s2", "g1"]);
    }
}
