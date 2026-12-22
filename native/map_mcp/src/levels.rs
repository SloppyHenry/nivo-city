//! Street heights exactly as the game computes them: terrain and water in the form of
//! `street_profile`, and the profiles of the whole network (`TerrainFollowNative.apply`:
//! stored profiles stay, the others follow the terrain within their grade limit).

use crate::catalog;
use crate::geo::{self, P};
use crate::map::Map;
use crate::pack;
use crate::street_kind::classify::{BRIDGE, TUNNEL};
use crate::street_profile::field::{Field, Water};
use crate::street_profile::network::{self, CUT, Level, NO_NODE, NetLine};
use crate::street_profile::split;
use crate::streets::{id, node_index, polyline, profile_at};
use serde_json::Value;

/// Level of the sea; cells below it count as water (`street_profile`).
const SEA: f32 = -0.4;

/// Owned terrain and water; [`Ground::field`] is the view the game code works on.
pub struct Ground {
    heights: Vec<f32>,
    cols: usize,
    rows: usize,
    origin: P,
    cell: f32,
    water: Option<Water>,
}

impl Ground {
    pub fn of(map: &Map) -> Ground {
        let Some(t) = &map.terrain else {
            let none = (Vec::new(), 0, 0, [0.0, 0.0], 8.0, None);
            let (heights, cols, rows, origin, cell, water) = none;
            return Ground {
                heights,
                cols,
                rows,
                origin,
                cell,
                water,
            };
        };
        let mut cells = t.water_view(None).levels;
        for (c, h) in cells.iter_mut().zip(&t.heights) {
            if *h < SEA {
                *c = SEA;
            }
        }
        let water = Water::new(cells, t.rivers.clone());
        Ground {
            heights: t.heights.clone(),
            cols: t.cols,
            rows: t.rows,
            origin: [t.ox, t.oz],
            cell: t.cell,
            water: (!water.is_empty()).then_some(water),
        }
    }

    pub fn field(&self) -> Field<'_> {
        Field {
            heights: &self.heights,
            cols: self.cols,
            rows: self.rows,
            origin: self.origin,
            cell: self.cell,
            water: self.water.as_ref(),
        }
    }

    /// Height a street has here at ground level (never below the water line).
    pub fn street(&self, p: P) -> f32 {
        self.field().target(p[0], p[1])
    }
}

/// Grade limit, band half width and rounding of a street.
#[derive(Clone, Copy)]
pub struct Rules {
    pub limit: f32,
    pub half: f32,
    pub round: f32,
}

pub fn rules(map: &Map, seg: &Value) -> Rules {
    let cat = catalog::get();
    if is_rail(seg) {
        let g = |k: &str, d: f32| cat.num(&["street_heights", k], d);
        return Rules {
            limit: g("track_grade", 0.035),
            half: g("track_half", 3.0),
            round: g("track_round", 40.0),
        };
    }
    let i = cat.class_index(seg["class"].as_str().unwrap_or(""));
    Rules {
        limit: pack::grades(map).get(i).copied().unwrap_or(0.06),
        half: cat.band_half(seg),
        round: cat.classes.get(i).map_or(0.0, |c| c.round),
    }
}

pub fn is_rail(seg: &Value) -> bool {
    seg.get("kind").and_then(Value::as_str) == Some("gleis")
}

/// Kind a segment was built as (0 = automatic).
pub fn forced(bauart: Option<&str>) -> u8 {
    match bauart {
        Some("bruecke") => BRIDGE,
        Some("tunnel") => TUNNEL,
        _ => 0,
    }
}

/// One segment with its heights in the game.
pub struct Line {
    pub id: i64,
    pub pts: Vec<[f32; 3]>,
    pub forced: u8,
    /// Heights from a stored profile.
    pub fixed: bool,
    pub rail: bool,
}

impl Line {
    pub fn xz(&self) -> Vec<P> {
        self.pts.iter().map(|p| [p[0], p[2]]).collect()
    }
}

/// All segments with the heights the game gives them.
pub fn network(map: &Map, ground: &Ground) -> Vec<Line> {
    let nodes = node_index(map);
    let mut net = Vec::new();
    let mut out = Vec::new();
    for s in map.list("segmente") {
        let line = polyline(s, &nodes);
        if line.len() < 2 {
            continue;
        }
        let r = rules(map, s);
        let kind = forced(s.get("bauart").and_then(Value::as_str));
        let heights = stored_line(s, &line);
        let stored = heights.is_some();
        net.push(NetLine {
            fixed: stored,
            pts: heights.unwrap_or_else(|| line.iter().map(|p| [p[0], 0.0, p[1]]).collect()),
            separate: kind != 0,
            limit: r.limit,
            half: r.half,
            round: r.round,
            nodes: ["a", "b"].map(|k| s[k].as_f64().map_or(NO_NODE, |v| v as i32)),
        });
        out.push(Line {
            id: id(s).unwrap_or(-1),
            pts: Vec::new(),
            forced: kind,
            fixed: stored,
            rail: is_rail(s),
        });
    }
    let (pieces, ranges) = split::cut(&ground.field(), &net);
    let solved = split::join(&network::solve(&ground.field(), &pieces), &ranges);
    for (l, pts) in out.iter_mut().zip(solved) {
        l.pts = pts;
    }
    out
}

/// true if a street end `lift` m above the terrain at `p` and a street of height `y` there
/// pass each other instead of joining (the game's rule, `network::Level`).
pub fn apart(ground: &Ground, p: P, lift: f32, y: f32, fixed: bool) -> bool {
    let field = ground.field();
    let level = |h: f32, fixed: bool| {
        let l = NetLine {
            pts: Vec::new(),
            fixed,
            separate: false,
            limit: 0.0,
            half: 0.0,
            round: 0.0,
            nodes: [CUT; 2],
        };
        Level::of(&field, &l, [p[0], h, p[1]])
    };
    level(ground.street(p) + lift, true).apart(level(y, fixed))
}

/// Vertices and profile stations of a segment with a valid `profil`.
fn stored_line(seg: &Value, line: &[P]) -> Option<Vec<[f32; 3]>> {
    let prof = seg.get("profil")?.as_array()?;
    let last = prof.last()?.get(0)?.as_f64()? as f32;
    let total = geo::length(line);
    if prof.len() < 2 || (last - total).abs() > 0.5 {
        return None;
    }
    let mut at: Vec<(f32, P)> = Vec::new();
    let mut acc = 0.0;
    for (i, p) in line.iter().enumerate() {
        if i > 0 {
            acc += geo::dist(line[i - 1], *p);
        }
        at.push((acc, *p));
    }
    for e in prof {
        let s = e.get(0)?.as_f64()? as f32;
        if s < total && at.iter().all(|a| (a.0 - s).abs() > 0.05) {
            at.push((s, geo::at(line, s).0));
        }
    }
    at.sort_by(|a, b| a.0.total_cmp(&b.0));
    at.iter()
        .map(|(s, p)| Some([p[0], profile_at(seg, *s)?, p[1]]))
        .collect()
}
