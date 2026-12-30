//! A synthetic quarter for crowd tests and measurements: a grid of blocks with
//! signalled junctions, sidewalks around every block, homes, shops, cafés, a pub, a
//! snack bar, offices, benches, stops, posters and trees. Nothing from a real map.

use std::collections::{HashMap, HashSet};

use super::crowd::{Crosswalks, Crowd, Graph, PedLights};
use super::crowd_dogs::Posts;
use super::crowd_groups;
use super::crowd_places::Places;
use super::crowd_routine;
use super::crowd_visits;
use super::rng::GodotRng;

/// Junctions per side, their spacing (m) and the corner offset from the junction (m).
pub const GRID: usize = 4;
pub const SPACING: f32 = 64.0;
const CORNER: f32 = 6.0;
/// Sidewalk nodes between two corners.
const BETWEEN: usize = 3;

/// The quarter with `people` people (groups, dogs, residents) at `hours`.
pub fn city(people: usize, hours: f32, seed: u64) -> Crowd {
    let (graph, cw) = graph();
    let (models, data, posts) = furniture();
    let list = crowd_visits::places(&models, &data, &graph);
    let mut c = Crowd::new(graph, GodotRng::new(seed));
    c.places = Places::new(list, &c.graph, hours);
    c.posts = Posts::new(posts);
    c.cw = cw;
    c.lights = PedLights {
        flash: 4.0,
        times: (0..GRID * GRID).map(|k| k as f64 * 3.7).collect(),
        ..Default::default()
    };
    let all: Vec<i32> = (0..c.graph.nodes.len() as i32).collect();
    let mut dogs = Vec::new();
    for id in 0..people as i64 {
        let speed = c.rng.randf_range(1.1, 1.7);
        let dog = c.rng.randf() < 0.25;
        let start = c.pick_busy(&all);
        c.add(id, speed, start);
        dogs.push(dog);
    }
    for (i, d) in dogs.into_iter().enumerate() {
        c.walkers[i].dog = d.then(super::crowd_dogs::Dog::new);
    }
    crowd_groups::form(&mut c, people);
    crowd_routine::make_residents(&mut c, 0.35);
    c
}

/// As the game does around the player: one venue short of people gets somebody.
pub fn supply(c: &mut Crowd, k: usize) {
    let short = c.short_venues([0.0, 0.0], 500.0);
    if short.is_empty() {
        return;
    }
    let venue = short[k / 10 % short.len()];
    let free = |w: &super::crowd_person::Walker| w.visit.is_none() && w.stop.is_none();
    let people = c.walkers.len();
    let i = (0..people)
        .map(|j| (j + k * 7) % people)
        .find(|&j| free(&c.walkers[j]) && c.walkers[j].resident.is_none());
    if let Some(i) = i {
        // From out of sight, as far as in the game.
        let at = c.places.list[venue].spot;
        let far = |n: &[f32; 2]| (45.0..110.0).contains(&(n[0] - at[0]).hypot(n[1] - at[1]));
        let ring: Vec<usize> = (0..c.graph.nodes.len())
            .filter(|&n| far(&c.graph.nodes[n]))
            .collect();
        if !ring.is_empty() {
            c.bring_guest(i, venue, ring[k * 13 % ring.len()] as i32, true);
        }
    }
}

/// Advances the light clocks by `dt`.
pub fn tick_lights(c: &mut Crowd, dt: f64) {
    let t = c.lights.timing;
    let cycle = 2.0 * (t.green + t.yellow + t.all_red);
    for x in c.lights.times.iter_mut() {
        *x = (*x + dt) % cycle;
    }
}

fn junction(gx: usize, gz: usize) -> [f32; 2] {
    [gx as f32 * SPACING, gz as f32 * SPACING]
}

/// Corner `k` (bit 0: +x, bit 1: +z) of junction (gx, gz) is node `(gz*GRID+gx)*4+k`.
fn corner(gx: usize, gz: usize, k: usize) -> usize {
    (gz * GRID + gx) * 4 + k
}

fn graph() -> (Graph, Crosswalks) {
    let mut g = Graph {
        sidewalk_y: 0.15,
        ..Default::default()
    };
    for gz in 0..GRID {
        for gx in 0..GRID {
            let c = junction(gx, gz);
            for k in 0..4 {
                let sx = if k & 1 == 1 { CORNER } else { -CORNER };
                let sz = if k & 2 == 2 { CORNER } else { -CORNER };
                g.nodes.push([c[0] + sx, c[1] + sz]);
            }
        }
    }
    g.neighbors = vec![Vec::new(); g.nodes.len()];
    let mut cw = Crosswalks::default();
    for gz in 0..GRID {
        for gx in 0..GRID {
            let inter = (gz * GRID + gx) as i32;
            // Over the street along z (axis 0) and over the street along x (axis 1).
            for (a, b, axis) in [(0, 1, 0), (2, 3, 0), (0, 2, 1), (1, 3, 1)] {
                let (a, b) = (corner(gx, gz, a) as i32, corner(gx, gz, b) as i32);
                link(&mut g, a, b);
                g.crossings
                    .insert((a.min(b), a.max(b)), cw.intersection.len() as i32);
                cw.intersection.push(inter);
                cw.road_axis.push(axis);
                cw.occupants.push(HashSet::new());
            }
            if gx + 1 < GRID {
                for (a, b) in [(1, 0), (3, 2)] {
                    chain(&mut g, corner(gx, gz, a), corner(gx + 1, gz, b));
                }
            }
            if gz + 1 < GRID {
                for (a, b) in [(2, 0), (3, 1)] {
                    chain(&mut g, corner(gx, gz, a), corner(gx, gz + 1, b));
                }
            }
        }
    }
    (g, cw)
}

fn link(g: &mut Graph, a: i32, b: i32) {
    g.neighbors[a as usize].push(b);
    g.neighbors[b as usize].push(a);
}

/// Sidewalk from node `a` to node `b` with [`BETWEEN`] nodes in between.
fn chain(g: &mut Graph, a: usize, b: usize) {
    let (p, q) = (g.nodes[a], g.nodes[b]);
    let mut last = a as i32;
    for s in 1..=BETWEEN {
        let t = s as f32 / (BETWEEN + 1) as f32;
        g.nodes
            .push([p[0] + (q[0] - p[0]) * t, p[1] + (q[1] - p[1]) * t]);
        g.neighbors.push(Vec::new());
        let n = g.nodes.len() as i32 - 1;
        link(g, last, n);
        last = n;
    }
    link(g, last, b as i32);
}

/// Buildings behind every sidewalk, furniture at the kerb, trees between.
fn furniture() -> (Vec<String>, Vec<f32>, Vec<[f32; 2]>) {
    const HOUSES: [&str; 8] = [
        "haeuser/landhaus_holz",
        "altstadt/haus_buch",
        "ortsbau/zeilenbau_riegel",
        "hochhaeuser/buero_glas",
        "kulturmeile/cafe",
        "haeuser/landhaus_holz",
        "altstadt/haus_baecker",
        "altstadt/haus_bar",
    ];
    const KERB: [&str; 5] = [
        "moebel/parkbank",
        "moebel/litfass",
        "moebel/muelleimer",
        "moebel/bushaltestelle",
        "moebel/parkbank",
    ];
    let (mut models, mut data, mut posts) = (Vec::new(), Vec::new(), Vec::new());
    let mut n = 0usize;
    for gz in 0..GRID {
        for gx in 0..GRID {
            let c = junction(gx, gz);
            // Sidewalks along x on both sides of the street (only toward the next junction).
            for side in [-1.0f32, 1.0] {
                if gx + 1 < GRID {
                    for t in [0.25f32, 0.5, 0.75] {
                        let x = c[0] + SPACING * t;
                        let z = c[1] + side * CORNER;
                        let name = if gx == 1 && gz == 1 && t == 0.5 && side > 0.0 {
                            "imbiss/pommesbude_aussen"
                        } else if gx == 1 && gz == 2 && t == 0.5 && side > 0.0 {
                            "vergnuegen/nachtclub"
                        } else {
                            HOUSES[n % HOUSES.len()]
                        };
                        let (pos, front) = ([x, z + side * 9.0], [0.0, -side * 7.0]);
                        push(&mut models, &mut data, name, pos, front);
                        let k = KERB[n % KERB.len()];
                        let kerb = [x + 4.0, z - side * 1.6];
                        push(&mut models, &mut data, k, kerb, [0.0, side]);
                        posts.push([x - 4.0, z - side * 1.8]);
                        n += 1;
                    }
                }
                if gz + 1 < GRID {
                    for t in [0.3f32, 0.7] {
                        let z = c[1] + SPACING * t;
                        let x = c[0] + side * CORNER;
                        let name = HOUSES[(n * 3) % HOUSES.len()];
                        push(
                            &mut models,
                            &mut data,
                            name,
                            [x + side * 9.0, z],
                            [-side * 7.0, 0.0],
                        );
                        posts.push([x - side * 1.8, z + 5.0]);
                        n += 1;
                    }
                }
            }
        }
    }
    (models, data, posts)
}

fn push(models: &mut Vec<String>, data: &mut Vec<f32>, name: &str, pos: [f32; 2], f: [f32; 2]) {
    models.push(name.to_string());
    data.extend_from_slice(&[pos[0], pos[1], f[0], f[1]]);
}

/// Crossings by node pair, for tests that need them.
pub fn crossing_nodes(c: &Crowd) -> HashMap<i32, (i32, i32)> {
    c.graph.crossings.iter().map(|(&k, &v)| (v, k)).collect()
}

#[cfg(test)]
mod tests {
    use super::super::crowd_places::Kind;
    use super::*;

    #[test]
    fn quarter_has_places_of_every_kind_it_needs() {
        let c = city(40, 12.0, 1);
        let has = |k: Kind| c.places.list.iter().any(|p| p.kind == k);
        for k in [
            Kind::Home,
            Kind::Shop,
            Kind::Food,
            Kind::Bar,
            Kind::Snack,
            Kind::Bench,
        ] {
            assert!(has(k), "{k:?} missing");
        }
        assert!(has(Kind::Doorstep) && has(Kind::Building) && has(Kind::Stop));
        assert_eq!(c.cw.intersection.len(), GRID * GRID * 4);
    }
}
