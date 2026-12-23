//! What one stands in: stairs, bent tunnels, places in a car.

use super::aboard::{Pose, aboard, calls};
use super::line::Line;
use super::route::{LANE, Route};
use super::shafts::{dead_ends, shafts};
use super::tests_map::line_doc;
use super::timetable::Timetable;
use super::tube::{Path, Piece, change, open_spots, tube};
use crate::mesh_cut::soup::{Corner, Soup};

fn corner(x: f32, y: f32, z: f32) -> Corner {
    Corner {
        p: [x, y, z],
        n: [1.0, 0.0, 0.0],
        ..Corner::default()
    }
}

/// Wall 4.5 m right of the middle and a pillar, 8 m long.
fn piece() -> Piece {
    let mut soup = Soup::default();
    let quad = |x: f32| {
        [
            corner(x, 0.0, 0.0),
            corner(x, 4.0, 0.0),
            corner(x, 4.0, -8.0),
            corner(x, 0.0, -8.0),
        ]
    };
    soup.add(&quad(4.5));
    soup.add(&quad(0.25));
    Piece {
        soup,
        start: 0.0,
        len: 8.0,
    }
}

#[test]
fn a_bent_tunnel_follows_the_track_without_gaps() {
    let doc = line_doc();
    let route = Route::new(&doc, &doc.services[0]).expect("route");
    for t in &doc.stretches {
        let line = Line::stored(&doc.net(), &t.track, &t.profile);
        let path = Path::new(&line, 2.0);
        let n = (path.length() / 8.0).round() as usize;
        let all = tube(&path, &piece(), 0..n, n, &open_spots(&route));
        let two = [
            tube(&path, &piece(), 0..n / 2, n, &[]),
            tube(&path, &piece(), n / 2..n, n, &[]),
        ];
        // Every wall point keeps its distance; the pillars stay in the middle.
        for c in &all.corners {
            let p = [f64::from(c.p[0]), f64::from(c.p[2])];
            let (_, _, d) = line.nearest(p).expect("near");
            let ends = (d - 4.5).abs() < 0.02 || (d - 0.25).abs() < 0.02;
            assert!(ends, "track {} at {p:?}: {d}", t.track.id);
        }
        // The second half starts where the first one ends.
        let q = path.at(path.length() * (n / 2) as f64 / n as f64);
        let [x, z] = [q.x - 4.5 * q.h.sin(), q.z + 4.5 * q.h.cos()];
        for part in &two {
            let hit = |c: &Corner| (f64::from(c.p[0]) - x).hypot(f64::from(c.p[2]) - z) < 1e-3;
            assert!(part.corners.iter().any(hit), "gap in track {}", t.track.id);
        }
    }
}

#[test]
fn no_pillar_stands_where_trains_change_their_lane() {
    let doc = line_doc();
    let route = Route::new(&doc, &doc.services[0]).expect("route");
    let open = open_spots(&route);
    let mut left = 0;
    for t in &doc.stretches {
        let line = Line::stored(&doc.net(), &t.track, &t.profile);
        let path = Path::new(&line, 2.0);
        let n = (path.length() / 8.0).round() as usize;
        let all = tube(&path, &piece(), 0..n, n, &open);
        for [a, ..] in all.triangles() {
            let p = [f64::from(a.p[0]), f64::from(a.p[2])];
            if line.nearest(p).expect("near").2 < 1.0 {
                left += 1;
                for which in [0, 1] {
                    let near = change(&route, which)
                        .iter()
                        .map(|q| (q.x - p[0]).hypot(q.z - p[1]))
                        .fold(f64::MAX, f64::min);
                    assert!(near > 1.3, "pillar {near} m beside the rails");
                }
            }
        }
    }
    assert!(left > 0, "elsewhere they stay");
}

#[test]
fn stairs_lead_from_the_pavement_into_the_niche_beside_the_platform() {
    let doc = line_doc();
    for h in &doc.halls {
        let s = &h.station;
        for q in shafts(h) {
            let d = [q.x - s.x, q.z - s.z];
            let along = d[0] * s.h.cos() + d[1] * s.h.sin();
            let across = -d[0] * s.h.sin() + d[1] * s.h.cos();
            assert!((along.abs() - (0.5 * s.len - 4.25)).abs() < 1e-9);
            assert!((across.abs() - 9.4).abs() < 1e-9);
            assert_eq!(along > 0.0, q.place > 1);
            assert_eq!(across > 0.0, q.place % 2 == 1);
            // Down (+z of the model) leads towards the middle of the station.
            let down = [q.turn.sin(), q.turn.cos()];
            let inward = down[0] * s.h.cos() + down[1] * s.h.sin();
            assert!((inward + along.signum()).abs() < 1e-9);
            assert!((q.y - (s.y + 5.95)).abs() < 1e-9);
        }
    }
}

#[test]
fn a_passenger_keeps_the_place_in_the_car() {
    let doc = line_doc();
    let line = &doc.services[0];
    let t = Timetable::new(Route::new(&doc, line).expect("route"), line);
    let place = [0.8, 0.95, -5.0];
    let mut old: Option<[f64; 3]> = None;
    for i in 0..(t.round * 10.0) as usize {
        let q = t.train(0, i as f64 * 0.1);
        let p = Pose::new(t.car(&q, 2)).world(place);
        let (car, l) = aboard(&t, &q, p).expect("still inside");
        assert_eq!(car, 2);
        for k in 0..3 {
            assert!((l[k] - place[k]).abs() < 1e-9);
        }
        if let Some(o) = old {
            let way = (p[0] - o[0]).hypot(p[2] - o[2]);
            assert!(way < 1.6, "carried {way} m in a tenth of a second");
        }
        old = Some(p);
    }
    let q = t.train(0, 1.0);
    let outside = Pose::new(t.car(&q, 2)).world([LANE, 0.95, 0.0]);
    assert!(aboard(&t, &q, outside).is_none(), "the platform is outside");
}

#[test]
fn the_light_knows_the_way_along_the_tunnel() {
    let doc = line_doc();
    let t = &doc.stretches[0];
    let path = Path::new(&Line::stored(&doc.net(), &t.track, &t.profile), 2.0);
    let n = (path.length() / 8.0).round() as usize;
    let part = tube(&path, &piece(), 2..3, n, &[]);
    let ways = part.corners.iter().map(|c| c.uv[1]);
    let (low, high) = ways.fold((f32::MAX, f32::MIN), |r, w| (r.0.min(w), r.1.max(w)));
    assert!((low - 16.0).abs() < 1e-3 && (high - 24.0).abs() < 1e-3);
    let top = part.corners.iter().find(|c| c.uv[0] < 0.8);
    assert!(
        top.is_some(),
        "the upper edge of the wall is near the lamps"
    );
}

#[test]
fn signs_name_the_platform_the_train_really_uses() {
    let doc = line_doc();
    let line = &doc.services[0];
    let t = Timetable::new(Route::new(&doc, line).expect("route"), line);
    let all = calls(&doc, line);
    let last = line.stops.len() - 1;
    assert_eq!(
        all.len(),
        2 * last,
        "each direction leaves everywhere but at its end"
    );
    for second in 0..t.round.ceil() as usize {
        let q = t.train(0, second as f64);
        let Some(k) = q.stop else { continue };
        let to = line.stops[if (q.forward && k != last) || k == 0 {
            last
        } else {
            0
        }];
        let hall = &doc
            .halls
            .iter()
            .find(|h| h.station.id == line.stops[k])
            .expect("hall");
        let s = &hall.station;
        let at = Pose::new(t.car(&q, 0)).at;
        let across = (at[2] - s.z) * s.h.cos() - (at[0] - s.x) * s.h.sin();
        let fits = |c: &&super::aboard::Call| c.station == s.id && c.to == to;
        let call = all.iter().find(fits).expect("call");
        assert_eq!(call.side, across.signum(), "stop {k} at {second} s");
    }
}

#[test]
fn a_line_ends_at_its_two_last_stations() {
    let doc = line_doc();
    let ends = dead_ends(&doc);
    assert_eq!(ends.len(), 2);
    let outer = |e: &[f64; 4]| {
        let far = doc
            .halls
            .iter()
            .map(|h| (h.station.x - e[0]).hypot(h.station.z - e[2]));
        far.fold(f64::MAX, f64::min)
    };
    for e in &ends {
        assert!((outer(e) - 0.5 * doc.halls[0].station.len).abs() < 1e-6);
    }
}
