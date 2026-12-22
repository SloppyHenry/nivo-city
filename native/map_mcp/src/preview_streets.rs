//! Streets of the preview: coloured by class, bridges and tunnels where the game builds them
//! (from the height, not only where `bauart` forces them). Tunnels lie below, bridges above.

use crate::catalog;
use crate::geo::{self, P};
use crate::levels::{self, Ground};
use crate::map::Map;
use crate::preview::{Image, Rgb};
use crate::street_kind::{classify, sample};
use crate::street_line::cut;
use serde_json::Value;

const PATH: Rgb = [120, 124, 100];
const RAIL: Rgb = [140, 140, 150];
const BRIDGE: Rgb = [120, 190, 210];
const TUNNEL: Rgb = [90, 96, 104];

pub fn draw(map: &Map, img: &mut Image) {
    let cat = catalog::get();
    let ground = Ground::of(map);
    let mut parts: Vec<(u8, Vec<P>, f32, Rgb)> = Vec::new();
    let net = levels::network(map, &ground);
    for l in &net {
        let segs = map.list("segmente");
        let Some(s) = segs.iter().find(|s| crate::streets::id(s) == Some(l.id)) else {
            continue;
        };
        let (line, width) = (l.xz(), cat.width_of(s).max(img.mpp));
        if geo::length(&line) < 0.5 {
            continue;
        }
        for (a, b, kind) in classify::classify(&sample::samples(&ground.field(), &l.pts), l.forced)
        {
            let (layer, c) = match kind {
                classify::TUNNEL => (0, TUNNEL),
                classify::BRIDGE => (2, BRIDGE),
                _ => (1, colour(s)),
            };
            parts.push((layer, cut(&line, a, b), width, c));
        }
    }
    parts.sort_by_key(|p| p.0);
    for (_, line, width, c) in &parts {
        for w in line.windows(2) {
            img.line(w[0], w[1], *width, *c);
        }
    }
}

fn colour(s: &Value) -> Rgb {
    match s.get("kind").and_then(Value::as_str).unwrap_or("") {
        "bruecke" => return BRIDGE,
        "gleis" => return RAIL,
        "parkweg" => return PATH,
        _ => {}
    }
    match s.get("class").and_then(Value::as_str).unwrap_or("") {
        "HIGHWAY" | "MAIN" | "BOULEVARD" => [246, 196, 110],
        "COLLECTOR" | "GRID" => [214, 176, 116],
        _ => [176, 150, 112],
    }
}
