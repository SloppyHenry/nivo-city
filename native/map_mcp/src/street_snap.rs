//! What the ends of a new street join: a node or a street nearby on the same level.

use crate::geo::{self, P};
use crate::levels::{self, Ground, Line};
use crate::map::Map;
use crate::street_add::{Event, SNAP};
use crate::street_line;
use crate::streets::node_index;

/// What the end at `p`, `lift` m above the terrain, joins, with the street height there: a
/// node, else a street. Streets on another level are passed; at ground level the open end of a
/// ramp, bridge or tunnel still counts (as in the editor, `RoadLevel`).
pub fn snap(
    map: &Map,
    ground: &Ground,
    net: &[Line],
    rail: bool,
    p: P,
    lift: f32,
) -> Option<(Event, f32)> {
    let mut best: Option<(f32, &Line, P)> = None;
    for l in net.iter().filter(|l| l.rail == rail) {
        let xz = l.xz();
        for w in xz.windows(2) {
            let q = geo::closest(p, w[0], w[1]).0;
            let d = geo::dist(q, p);
            if d >= SNAP || best.as_ref().is_some_and(|b| d >= b.0) {
                continue;
            }
            let y = street_line::height_at(&l.pts, geo::station(&xz, q).0);
            let open = lift.abs() < 0.3 && open_end(net, &xz, p);
            if open || !levels::apart(ground, q, lift, y, l.fixed) {
                best = Some((d, l, q));
            }
        }
    }
    let (_, l, q) = best?;
    let nodes = node_index(map);
    let seg = map
        .list("segmente")
        .iter()
        .find(|s| crate::streets::id(s) == Some(l.id))?;
    let line = l.xz();
    for (k, at) in [("a", 0), ("b", line.len() - 1)] {
        let nid = seg[k].as_f64().unwrap_or(-1.0) as i64;
        if geo::dist(line[at], p) < SNAP
            && let Some(n) = nodes.get(&nid)
        {
            return Some((
                Event {
                    s: 0.0,
                    p: *n,
                    seg: None,
                    node: Some(nid),
                },
                l.pts[at][1],
            ));
        }
    }
    let y = street_line::height_at(&l.pts, geo::station(&line, q).0);
    Some((
        Event {
            s: 0.0,
            p: q,
            seg: Some(l.id),
            node: None,
        },
        y,
    ))
}

/// true if a street runs above or below the end at `p` (`lift` m above the terrain) without
/// joining it. The new street then has to store its heights (`RoadLevel.passes`).
pub fn passes(ground: &Ground, net: &[Line], p: P, lift: f32) -> bool {
    net.iter().any(|l| {
        let (s, d) = geo::station(&l.xz(), p);
        d < SNAP && levels::apart(ground, p, lift, street_line::height_at(&l.pts, s), l.fixed)
    })
}

/// true if `p` is at an end of `line` where no other street goes on.
fn open_end(net: &[Line], line: &[P], p: P) -> bool {
    [line[0], line[line.len() - 1]].iter().any(|e| {
        let ends = net.iter().flat_map(|l| {
            let o = l.xz();
            [o[0], o[o.len() - 1]]
        });
        geo::dist(*e, p) < SNAP && ends.filter(|o| geo::dist(*o, *e) < 0.75).count() == 1
    })
}
