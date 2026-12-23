//! Adds the next point to a drawn track: softly, straight on, or into an end.

use super::curve::Node;
use super::edit::Draft;
use super::net::{MIN_PIECE, Net, Point, Track};
use super::snap::{Kind, Shape, Target};
use crate::alignment::fit::wrap;

/// Length of the guide line in m.
const GUIDE: f64 = 260.0;
/// Guide line straight on from the last node.
pub fn guide(d: &Draft) -> Option<Target> {
    let n = d.net.nodes(&d.track).last().copied()?;
    if d.track.nodes_count() < 2 && d.track.a.is_none() {
        return None;
    }
    let to = [n.x + GUIDE * n.h.cos(), n.z + GUIDE * n.h.sin()];
    Some(Target {
        kind: Kind::Straight,
        id: 0,
        shape: Shape::Line(n.pos(), to),
    })
}

/// The draft with one more point at `q`.
pub fn extend(d: &Draft, q: [f64; 2], straight: bool, grip: Option<(Target, f64)>) -> Track {
    let mut t = d.track.clone();
    if straight {
        return straight_on(d, t, q);
    }
    t.points.push(Point::at(q));
    let i = t.points.len() - 1;
    if t.nodes_count() < 2 {
        return t;
    }
    let before = i.checked_sub(1);
    match before {
        Some(j) => d.net.relax(&mut t, j),
        None => d.net.relax(&mut t, i),
    }
    d.net.relax(&mut t, i);
    let Some((end, w)) = grip.and_then(|(g, w)| end_node(&d.net, g).map(|n| (n, w))) else {
        return t;
    };
    // The nearer the end, the more the track takes over its direction.
    let free = t.points[i].node;
    t.points[i].node.h = wrap(free.h + w * wrap(end.h - free.h));
    t.points[i].node.k *= 1.0 - w;
    if let Some(j) = before.filter(|j| !t.points[*j].fix) {
        let loose = t.points[j].node;
        t.points[i].fix = true;
        d.net.relax(&mut t, j);
        t.points[i].fix = false;
        let held = &mut t.points[j].node;
        held.h = wrap(loose.h + w * wrap(held.h - loose.h));
        held.k = loose.k + w * (held.k - loose.k);
    }
    t
}

fn straight_on(d: &Draft, mut t: Track, q: [f64; 2]) -> Track {
    let last = d.net.nodes(&t).last().copied();
    let mut p = Point::at(q);
    let Some(n) = last else {
        t.points.push(p);
        return t;
    };
    let (mut h, mut to) = ((q[1] - n.z).atan2(q[0] - n.x), q);
    match t.points.last_mut() {
        Some(l) if !l.fix => {
            l.node.h = h;
            l.node.k = 0.0;
            l.fix = true;
            let i = t.points.len() - 1;
            if i > 0 {
                d.net.relax(&mut t, i - 1);
            }
        }
        _ => {
            h = n.h;
            let far = (q[0] - n.x) * h.cos() + (q[1] - n.z) * h.sin();
            let far = far.max(MIN_PIECE);
            to = [n.x + far * h.cos(), n.z + far * h.sin()];
        }
    }
    p.node = Node {
        x: to[0],
        z: to[1],
        h,
        k: 0.0,
    };
    p.fix = true;
    t.points.push(p);
    t
}

/// End of a station or open track as the last node of an arriving track.
fn end_node(net: &Net, g: Target) -> Option<Node> {
    let fwd = g.id % 2 == 1;
    if g.kind == Kind::StationEnd {
        return net.station(g.id / 2).map(|s| s.end(fwd).reversed());
    }
    let t = net.tracks.iter().find(|t| t.id == g.id / 2)?;
    let n = if fwd {
        t.points.last()?.node.reversed()
    } else {
        t.points.first()?.node
    };
    Some(n)
}

/// `draft` finished at `g`; a continued track is taken out of `net` and joined.
pub fn connect(net: &mut Net, draft: &Track, g: Target, id: u32) -> Track {
    let mut t = Track {
        id,
        ..draft.clone()
    };
    if g.kind == Kind::StationEnd {
        t.b = Some((g.id / 2, g.id % 2 == 1));
    } else if let Some(i) = net.tracks.iter().position(|o| o.id == g.id / 2) {
        let mut o = net.tracks.remove(i);
        if g.id % 2 == 1 {
            o.turn_around();
        }
        t.b = o.b;
        t.points.extend(o.points);
    }
    if let Some(i) = draft.points.len().checked_sub(1) {
        net.relax(&mut t, i);
    }
    t
}
