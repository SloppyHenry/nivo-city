//! Tunnels between the stations: tiles, light and what one walks on.

use super::doc::Doc;
use super::line::Line;
use super::quads::{Skin, TILES, Tile, Vertex};
use super::route::Route;
use super::skin::{EDGE, PIECE, WALK, WALL, on_walkway, pieces, tunnel};
use super::tests_map::line_doc;
use super::tube::{Path, change, open_spots};

fn paths(doc: &Doc) -> Vec<(u32, Path)> {
    let line = |t: &super::doc::Stretch| Line::stored(&doc.net(), &t.track, &t.profile);
    let all = doc.stretches.iter();
    all.map(|t| (t.track.id, Path::new(&line(t), 2.0)))
        .collect()
}

/// Highest triangle of `faces` below `p` that begins under its height.
fn floor(faces: &[[f32; 3]], p: [f64; 3]) -> Option<f64> {
    let mut best: Option<f64> = None;
    for t in faces.as_chunks::<3>().0 {
        let [a, b, c] = t.map(|q| q.map(f64::from));
        let d = (b[0] - a[0]) * (c[2] - a[2]) - (c[0] - a[0]) * (b[2] - a[2]);
        if d.abs() < 1e-9 {
            continue;
        }
        let u = ((p[0] - a[0]) * (c[2] - a[2]) - (c[0] - a[0]) * (p[2] - a[2])) / d;
        let v = ((b[0] - a[0]) * (p[2] - a[2]) - (p[0] - a[0]) * (b[2] - a[2])) / d;
        if u < -1e-6 || v < -1e-6 || u + v > 1.0 + 1e-6 {
            continue;
        }
        let y = a[1] + u * (b[1] - a[1]) + v * (c[1] - a[1]);
        if y <= p[1] {
            best = Some(best.map_or(y, |o: f64| o.max(y)));
        }
    }
    best
}

#[test]
fn one_stands_on_what_is_drawn_everywhere() {
    let doc = line_doc();
    for (id, path) in paths(&doc) {
        let n = pieces(path.length());
        for k in (0..n).step_by(4) {
            let to = (k + 4).min(n);
            let skin = tunnel(&path, id, k..to, &[]);
            let solid = skin.solid();
            let share = path.length() / n as f64;
            let mut s = k as f64 * share + 0.01;
            while s < to as f64 * share {
                let q = path.at(s);
                let heights = [
                    (0.6, -0.25, "ballast"),
                    (2.72, 0.0, "rail"),
                    (3.9, WALK, "walkway"),
                    (4.4, WALK, "walkway"),
                ];
                for (x, y, what) in heights {
                    for x in [-x, x] {
                        let p = [q.x - q.h.sin() * x, q.y + 1.8, q.z + q.h.cos() * x];
                        let hit = floor(&solid, p).expect("a floor") - q.y;
                        // Between two sections the floor is straight and the track may bend.
                        let sleeper = what == "ballast" && (hit + 0.12).abs() < 0.02;
                        assert!(
                            (hit - y).abs() < 0.02 || sleeper,
                            "track {id} at {s:.1}: {what} at {hit:.3}"
                        );
                    }
                }
                s += 0.37;
            }
        }
    }
}

#[test]
fn chunks_meet_without_a_gap_and_look_inwards() {
    let doc = line_doc();
    for (id, path) in paths(&doc) {
        let n = pieces(path.length());
        let ends = |skin: &Skin, w: f64| {
            let near = |v: &&Vertex| (f64::from(v.at[2]) - w).abs() < 1e-3;
            let all = skin.quads[Tile::Side as usize].iter().flatten();
            let mut out: Vec<[i64; 3]> = all
                .filter(near)
                .map(|v| v.p.map(|k| (k * 1000.0).round() as i64))
                .collect();
            out.sort_unstable();
            out
        };
        let half = n / 2;
        let (a, b) = (
            tunnel(&path, id, 0..half, &[]),
            tunnel(&path, id, half..n, &[]),
        );
        let w = half as f64 * PIECE;
        assert_eq!(ends(&a, w), ends(&b, w), "gap in track {id}");
        for (tile, quads) in a.quads.iter().enumerate() {
            for q in quads {
                let d = |i: usize| -> [f32; 3] { std::array::from_fn(|k| q[i].p[k] - q[0].p[k]) };
                let (u, v, n) = (d(1), d(2), q[0].n);
                let c = [
                    u[1] * v[2] - u[2] * v[1],
                    u[2] * v[0] - u[0] * v[2],
                    u[0] * v[1] - u[1] * v[0],
                ];
                let front = c[0] * n[0] + c[1] * n[1] + c[2] * n[2];
                assert!(front < 0.0, "tile {tile} is seen from behind");
            }
        }
    }
}

#[test]
fn every_tile_is_used_and_lamps_are_rare() {
    let doc = line_doc();
    let mut used = [0; TILES];
    let mut long = 0.0;
    for (id, path) in paths(&doc) {
        let n = pieces(path.length());
        long += n as f64 * PIECE;
        for (k, q) in tunnel(&path, id, 0..n, &[]).quads.iter().enumerate() {
            used[k] += q.len();
        }
    }
    for (k, n) in used.iter().enumerate() {
        // The two short tracks need not have an old part.
        let old = [Tile::Brick as usize, Tile::WoodenSleeper as usize];
        assert!(*n > 0 || old.contains(&k), "tile {k} is missing");
    }
    let lamps = used[Tile::Lamp as usize] as f64 / 5.0;
    assert!(
        (long / lamps - 12.0).abs() < 1.5,
        "one lamp every {}",
        long / lamps
    );
}

#[test]
fn no_pillar_stands_where_trains_change_their_lane() {
    let doc = line_doc();
    let route = Route::new(&doc, &doc.services[0]).expect("route");
    let open = open_spots(&route);
    let mut left = 0;
    for (id, path) in paths(&doc) {
        let all = tunnel(&path, id, 0..pieces(path.length()), &open);
        for v in all.quads[Tile::Pillar as usize].iter().flatten() {
            left += 1;
            for which in [0, 1] {
                for q in change(&route, which) {
                    let near = (q.x - f64::from(v.p[0])).hypot(q.z - f64::from(v.p[2]));
                    assert!(near > 1.3, "pillar {near} m beside the rails");
                }
            }
        }
    }
    assert!(left > 0, "elsewhere they stay");
}

#[test]
fn nobody_steps_off_the_walkway() {
    let doc = line_doc();
    for (_, path) in paths(&doc) {
        let mut s = 1.0;
        while s < path.length() - 1.0 {
            let q = path.at(s);
            let at = |x: f64| [q.x - q.h.sin() * x, q.y + WALK, q.z + q.h.cos() * x];
            for x in [-4.1, 4.1] {
                let p = at(x);
                assert_eq!(on_walkway(&path, p, 0.1), Some([p[0], p[2]]));
            }
            for x in [-1.0, 3.0] {
                let [a, b] = on_walkway(&path, at(x), 0.1).expect("inside");
                let across = path.nearest([a, b]).expect("near").1;
                assert!((across - x.signum() * (EDGE + 0.1)).abs() < 0.01);
            }
            assert!(on_walkway(&path, at(WALL + 3.0), 0.1).is_none());
            s += 3.0;
        }
    }
}

#[test]
fn the_track_bed_runs_through_the_openings() {
    let doc = line_doc();
    let ends = |skin: &Skin, tile: Tile, near: [f64; 2]| {
        let all = skin.quads[tile as usize].iter().flatten();
        let mut out: Vec<[i64; 3]> = all
            .filter(|v| (f64::from(v.p[0]) - near[0]).hypot(f64::from(v.p[2]) - near[1]) < 3.0)
            .map(|v| v.p.map(|k| (f64::from(k) * 100.0).round() as i64))
            .collect();
        out.sort_unstable();
        out.dedup();
        out
    };
    let mut met = 0;
    for t in &doc.stretches {
        let path = Path::new(&Line::stored(&doc.net(), &t.track, &t.profile), 2.0);
        let n = pieces(path.length());
        for (side, s) in [(t.track.a, 0.0), (t.track.b, path.length())] {
            let Some((id, _)) = side else { continue };
            let hall = doc.halls.iter().find(|h| h.station.id == id);
            let bed = super::bed::bed(&hall.expect("a station").station);
            let q = path.at(s);
            let tunnel = tunnel(&path, t.track.id, 0..n, &[]);
            let there = ends(&tunnel, Tile::RailHead, [q.x, q.z]);
            let here = ends(&bed, Tile::RailHead, [q.x, q.z]);
            let shared = here.iter().filter(|p| {
                there
                    .iter()
                    .any(|o| (0..3).all(|k| (p[k] - o[k]).abs() <= 2))
            });
            assert_eq!(shared.count(), 8, "rails meet at station {id}");
            met += 1;
        }
    }
    assert!(met > 0);
}
