use super::dynamics::{self, Boat, MAX_SPEED};
use super::fleet::{self, Fleet};
use super::hull::{Around, Decks};
use super::*;
use crate::solid::grid::{Figure, Solids};
use crate::water::query::Scene;
use crate::water::query::city::{City, CityLake, CityRiver};
use std::f32::consts::{FRAC_PI_2, FRAC_PI_6};

const DT: f32 = 1.0 / 60.0;
const LEVEL: f32 = -0.2;
const FIGURE: Figure = Figure {
    wall: 0.35,
    thing: 0.3,
};

fn with_city(city: City) -> Scene {
    let mut scene = Scene::default();
    let _ = std::mem::replace(&mut scene.city, city);
    scene
}

/// A river 60 m wide along x with flow towards +x; its bank at z = ±30 is flat land.
fn river() -> Scene {
    let r = CityRiver {
        pts: vec![(-500.0, 0.0, 20.0), (500.0, 0.0, 10.0)],
        half: 30.0,
        depth: 3.0,
    };
    with_city(City::new(vec![r], vec![], LEVEL, -0.38))
}

/// Still water, 400 m square.
fn lake() -> Scene {
    let s = 200.0;
    let l = CityLake::new(vec![(-s, -s), (s, -s), (s, s), (-s, s)], 4.0);
    with_city(City::new(vec![], vec![l], LEVEL, -0.38))
}

struct World {
    water: Scene,
    solids: Solids,
    decks: Decks,
    boats: Vec<[f32; 3]>,
}

impl World {
    fn of(water: Scene) -> Self {
        World {
            water,
            solids: Solids::default(),
            decks: Decks::default(),
            boats: vec![],
        }
    }

    fn around(&self) -> Around<'_> {
        Around {
            water: &self.water,
            solids: Some(&self.solids),
            decks: &self.decks,
            boats: &self.boats,
        }
    }

    /// Drives for `secs`; checks after every step that the hull still fits.
    fn run(&self, b: &mut Boat, secs: f32, gas: f32, steer: f32) -> f32 {
        let (a, mut hard) = (self.around(), 0.0f32);
        for i in 0..(secs / DT) as i32 {
            let s = self.water.sample(b.at[0], b.at[1]).flow;
            b.drive(DT, gas, steer, false, [s.0, s.1]);
            hard = hard.max(a.advance(b, DT));
            assert!(
                a.fits(b.at, b.yaw),
                "step {i}: does not fit at {:?} {}",
                b.at,
                b.yaw
            );
        }
        hard
    }
}

fn at(x: f32, z: f32, yaw: f32) -> Boat {
    Boat {
        at: [x, z],
        yaw,
        ..Boat::default()
    }
}

fn free(secs: f32, b: &mut Boat, gas: f32, steer: f32, brake: bool, flow: V2) {
    for _ in 0..(secs / DT) as i32 {
        b.drive(DT, gas, steer, brake, flow);
        b.yaw += b.spin * DT;
        b.at = [b.at[0] + b.vel[0] * DT, b.at[1] + b.vel[1] * DT];
    }
}

#[test]
fn starts_slowly_then_planes_up_to_top_speed() {
    let mut b = at(0.0, 0.0, 0.0);
    free(1.0, &mut b, 1.0, 0.0, false, [0.0; 2]);
    let one = b.way([0.0; 2])[0];
    assert!((0.5..3.0).contains(&one), "sluggish start: {one}");
    free(29.0, &mut b, 1.0, 0.0, false, [0.0; 2]);
    let top = b.way([0.0; 2])[0];
    assert!((14.0..MAX_SPEED).contains(&top), "top speed {top}");
    let [rise, up, _] = dynamics::attitude(top, 0.0, 1.0);
    assert!(rise > 0.1 && up > 0.04, "planes with the bow up");
    let [_, start, _] = dynamics::attitude(5.0, 0.0, 1.0);
    assert!(start > up, "the bow is highest on the bow wave");
}

#[test]
fn glides_on_without_throttle_and_brakes_sooner() {
    let mut b = at(0.0, 0.0, 0.0);
    free(20.0, &mut b, 1.0, 0.0, false, [0.0; 2]);
    let mut c = b;
    free(3.0, &mut b, 0.0, 0.0, false, [0.0; 2]);
    free(3.0, &mut c, 0.0, 0.0, true, [0.0; 2]);
    let (glide, brake) = (b.way([0.0; 2])[0], c.way([0.0; 2])[0]);
    assert!(glide > 3.0 && glide < 14.0, "glides on: {glide}");
    assert!(brake < glide - 2.0 && brake >= 0.0, "brakes: {brake}");
    free(60.0, &mut b, 0.0, 0.0, false, [0.0; 2]);
    assert!(b.way([0.0; 2])[0].abs() < 0.05, "comes to rest");
}

#[test]
fn reverse_is_slow_and_steers_the_other_way() {
    let mut b = at(0.0, 0.0, 0.0);
    free(15.0, &mut b, -1.0, 0.0, false, [0.0; 2]);
    let back = b.way([0.0; 2])[0];
    assert!((-6.0..-2.0).contains(&back), "astern {back}");
    free(1.5, &mut b, -1.0, 1.0, false, [0.0; 2]);
    assert!(b.spin > 0.05, "right astern turns the bow left: {}", b.spin);
    let mut f = at(0.0, 0.0, 0.0);
    free(3.0, &mut f, 1.0, 1.0, false, [0.0; 2]);
    assert!(f.spin < -0.1, "right ahead turns right: {}", f.spin);
}

#[test]
fn slides_sideways_in_turns() {
    let mut b = at(0.0, 0.0, 0.0);
    free(20.0, &mut b, 1.0, 0.0, false, [0.0; 2]);
    assert!(b.way([0.0; 2])[1].abs() < 0.01);
    free(2.0, &mut b, 1.0, 1.0, false, [0.0; 2]);
    let [ahead, side] = b.way([0.0; 2]);
    // A right turn: outwards is to the left, the hull's +x.
    assert!(
        side > 1.0 && side < ahead,
        "slides outwards: {side} of {ahead}"
    );
    free(3.0, &mut b, 1.0, 0.0, false, [0.0; 2]);
    assert!(b.way([0.0; 2])[1].abs() < 0.4, "and catches itself");
}

#[test]
fn nobody_steers_a_boat_without_way_or_power() {
    let mut b = at(0.0, 0.0, 0.4);
    free(3.0, &mut b, 0.0, 1.0, false, [0.0; 2]);
    assert!((b.yaw - 0.4).abs() < 1e-3);
}

#[test]
fn flow_takes_the_boat_along() {
    let mut b = at(0.0, 0.0, 0.0);
    free(30.0, &mut b, 0.0, 0.0, false, [0.8, 0.0]);
    assert!((b.vel[0] - 0.8).abs() < 0.1, "drifts: {:?}", b.vel);
    assert!(b.at[0] > 8.0);
}

#[test]
fn no_throttle_or_angle_gets_a_boat_ashore() {
    let w = World::of(river());
    for k in 0..12 {
        let mut b = at(0.0, 0.0, k as f32 * FRAC_PI_6);
        w.run(&mut b, 14.0, 1.0, if k % 3 == 0 { 0.4 } else { 0.0 });
        assert!(b.at[1].abs() < 30.0);
    }
}

#[test]
fn hits_the_shore_and_slides_along_it() {
    let w = World::of(river());
    let mut b = at(0.0, 0.0, 1.2);
    let hard = w.run(&mut b, 12.0, 1.0, 0.0);
    assert!(hard > 1.0, "a knock: {hard}");
    assert!(b.at[0] > 40.0, "slides on along the bank: {:?}", b.at);
    let mut c = at(0.0, 20.0, 0.0);
    w.run(&mut c, 6.0, 1.0, 0.0);
    w.run(&mut c, 10.0, -1.0, 0.0);
    assert!(c.at[1] < 20.0, "backs off the bank again: {:?}", c.at);
}

#[test]
fn stops_at_a_pier_and_at_another_boat() {
    let mut w = World::of(lake());
    w.solids
        .add_line(&[[0.0, -4.2, 30.0], [0.2, -4.2, 30.0]], 0.55, 9.0);
    let mut b = at(0.0, 0.0, 0.0);
    let hard = w.run(&mut b, 10.0, 1.0, 0.0);
    assert!(hard > 2.0 && b.at[1] < 26.5, "pier stops it: {:?}", b.at);
    w.solids = Solids::default();
    w.boats = vec![[0.0, 30.0, FRAC_PI_2]];
    let mut b = at(0.0, 0.0, 0.0);
    w.run(&mut b, 10.0, 1.0, 0.0);
    assert!(b.at[1] < 30.0 - HALF[0] - HALF[1] + 0.1, "{:?}", b.at);
}

fn deck(y: f32) -> Decks {
    let (a, b) = ([-40.0, y, 30.0], [40.0, y, 30.0]);
    let (c, d) = ([-40.0, y, 40.0], [40.0, y, 40.0]);
    Decks {
        tris: vec![[a, b, c], [b, d, c]],
    }
}

#[test]
fn passes_only_under_high_bridges() {
    let mut w = World::of(lake());
    w.decks = deck(6.0);
    let mut b = at(0.0, 0.0, 0.0);
    w.run(&mut b, 12.0, 1.0, 0.0);
    assert!(b.at[1] > 45.0, "through: {:?}", b.at);
    for low in [0.0, 2.0] {
        w.decks = deck(low);
        let mut b = at(0.0, 0.0, 0.0);
        w.run(&mut b, 12.0, 1.0, 0.0);
        assert!(b.at[1] < 26.1, "bridge at {low} holds it: {:?}", b.at);
    }
}

/// Two waters end to end with a step between their levels.
fn falls() -> Scene {
    use crate::water::river::RiverPoint;
    let p = |x: f32, level: f32| RiverPoint {
        x,
        z: 0.0,
        width: 40.0,
        depth: 4.0,
        level,
    };
    let mut s = Scene::default();
    s.field.heights = vec![10.0; 100 * 100];
    s.field.water = vec![0; 100 * 100];
    (s.field.cols, s.field.rows, s.field.cell) = (100, 100, 4.0);
    (s.field.ox, s.field.oz) = (-200.0, -200.0);
    s.set_rivers(vec![vec![
        p(-150.0, 9.0),
        p(0.0, 9.0),
        p(1.0, 4.0),
        p(150.0, 4.0),
    ]]);
    s
}

#[test]
fn the_edge_of_a_waterfall_is_a_limit() {
    let w = World::of(falls());
    for (x, yaw) in [(-60.0, FRAC_PI_2), (60.0, -FRAC_PI_2)] {
        let mut b = at(x, 0.0, yaw);
        w.run(&mut b, 15.0, 1.0, 0.0);
        assert!(b.at[0] * x > 0.0, "stays on its side: {:?}", b.at);
    }
}

#[test]
fn gets_out_on_land_in_reach_else_into_the_water() {
    let mut w = World::of(river());
    let bank = at(0.0, 25.3, FRAC_PI_2);
    assert!(w.around().fits(bank.at, bank.yaw), "lies at the bank");
    let (p, land) = exit::spot(&w.water, Some(&w.solids), bank.at, bank.yaw, FIGURE);
    assert!(land && p[1] > 26.0, "{p:?}");
    // Dry ground starts just out of reach: the shallowest place, not the first one.
    let depth = |z: f32| w.water.sample(0.0, z).depth();
    assert!(depth(p[1]) < depth(27.17) - 0.05, "up the bank: {p:?}");
    let (p, land) = exit::spot(&w.water, Some(&w.solids), [0.0, 0.0], 0.0, FIGURE);
    assert!(!land && w.water.sample(p[0], p[1]).wet());
    assert!(distance([0.0, 0.0], 0.0, p) > 0.3, "beside the hull: {p:?}");
    // A wall on the bank: nobody ends up in it or behind it.
    w.solids
        .walls
        .add(&[[-40.0, 27.5], [40.0, 27.5], [40.0, 50.0], [-40.0, 50.0]]);
    let (p, _) = exit::spot(&w.water, Some(&w.solids), bank.at, bank.yaw, FIGURE);
    assert!(p[1] < 27.5 - 0.3, "not in the wall: {p:?}");
}

#[test]
fn swimmers_are_pushed_aside() {
    let p = shove([0.0, 0.0], 0.0, [1.0, 1.0], 0.4).expect("in the way");
    assert!((p[0] - (HALF[0] + 0.4)).abs() < 1e-4 && (p[1] - 1.0).abs() < 1e-4);
    assert!(shove([0.0, 0.0], 0.0, [2.0, 1.0], 0.4).is_none());
    let bowward = shove([0.0, 0.0], 0.0, [0.0, 4.2], 0.4).expect("before the bow");
    assert!(bowward[1] > 4.3);
}

impl Fleet {
    fn drive(&mut self, w: &Scene, who: &str, at: V2, yaw: f32) -> Result<(), &'static str> {
        self.check(w, who, at, yaw)?;
        self.put(who, at, yaw);
        Ok(())
    }
}

fn fleet() -> Fleet {
    let mut f = Fleet::default();
    f.moor(&[[0.0, 20.0, FRAC_PI_2], [40.0, 20.0, FRAC_PI_2]]);
    f
}

#[test]
fn one_boat_one_driver() {
    let mut f = fleet();
    assert_eq!(f.board("a", 0, [0.0, 60.0]), Err(fleet::FAR));
    assert_eq!(f.board("a", 7, [0.0, 23.0]), Err(fleet::GONE));
    assert_eq!(f.board("a", 0, [0.0, 23.0]), Ok(()));
    assert_eq!(f.board("b", 0, [0.0, 23.0]), Err(fleet::TAKEN));
    assert_eq!(f.board("a", 1, [40.0, 23.0]), Err(fleet::BUSY));
    assert_eq!(f.board("b", 1, [40.0, 23.0]), Ok(()));
    assert!(f.leave("a", 5.0) && !f.leave("a", 5.0));
    assert_eq!(f.board("c", 0, [0.0, 23.0]), Ok(()));
}

#[test]
fn server_wants_water_all_the_way() {
    let (w, mut f) = (river(), fleet());
    assert_eq!(f.drive(&w, "a", [5.0, 18.0], 1.5), Err(fleet::NOT_YOURS));
    f.board("a", 0, [0.0, 23.0]).unwrap();
    assert_eq!(f.drive(&w, "a", [2.0, 18.0], 1.5), Ok(()));
    assert_eq!(f.drive(&w, "a", [2.0, 40.0], 1.5), Err(fleet::NO_WATER));
    assert_eq!(f.boats[0].at, [2.0, 18.0], "stays at the last good place");
    assert_eq!(f.drive(&w, "a", [40.0, 20.0], 1.5), Err(fleet::BLOCKED));
    let (w, mut f) = (falls(), Fleet::default());
    f.moor(&[[-20.0, 0.0, FRAC_PI_2]]);
    f.board("a", 0, [-20.0, 0.0]).unwrap();
    assert_eq!(f.drive(&w, "a", [12.0, 0.0], 1.5), Err(fleet::NO_WATER));
}

#[test]
fn an_abandoned_boat_returns_to_its_free_berth() {
    let (w, mut f) = (river(), fleet());
    f.board("a", 0, [0.0, 23.0]).unwrap();
    f.drive(&w, "a", [0.0, -10.0], 0.0).unwrap();
    assert!(!f.tick(1e6, &[]), "never while driven");
    f.leave("a", 100.0);
    assert!(!f.tick(100.0 + fleet::RETURN_AFTER - 1.0, &[]));
    assert_eq!(f.boats[0].at, [0.0, -10.0], "stays where it was left");
    let later = 100.0 + fleet::RETURN_AFTER + 1.0;
    assert!(
        !f.tick(later, &[[5.0, -12.0]]),
        "not before somebody's eyes"
    );
    assert!(f.tick(later, &[[300.0, 0.0]]));
    assert_eq!(f.boats[0].at, [0.0, 20.0]);
    assert!(!f.tick(later + 1.0, &[]), "nothing left to do");
    // Its berth is taken: it waits.
    f.board("a", 0, [0.0, 23.0]).unwrap();
    f.drive(&w, "a", [0.0, -10.0], 0.0).unwrap();
    f.leave("a", 0.0);
    f.board("b", 1, [40.0, 23.0]).unwrap();
    f.drive(&w, "b", [0.0, 20.0], FRAC_PI_2).unwrap();
    f.leave("b", later);
    assert!(!f.tick(later + 2.0, &[]));
}

#[test]
fn a_berth_snaps_to_the_bank() {
    let w = World::of(river());
    let (p, yaw) = berth::near(&w.around(), [10.0, 30.0]).expect("water close by");
    assert!(w.around().fits(p, yaw) && p[1] > 22.0, "{p:?} {yaw}");
    assert!(yaw.cos().abs() < 0.3, "along the bank: {yaw}");
    assert!(
        berth::near(&w.around(), [10.0, 60.0]).is_none(),
        "no water there"
    );
}

/// The city river runs on below a hill of the map: no water for boats there, open beside it.
#[test]
fn a_river_below_the_ground_is_land() {
    let mut water = river();
    let (cols, rows, cell) = (100, 20, 8.0);
    let (ox, oz) = (-400.0, -80.0);
    // Flat in the west, 8 m high from x = 80 on.
    water.field.heights = (0..cols * rows)
        .map(|i| {
            if ox + (i % cols) as f32 * cell > 80.0 {
                8.0
            } else {
                0.0
            }
        })
        .collect();
    water.field.water = vec![0; (cols * rows) as usize];
    (water.field.cols, water.field.rows) = (cols, rows);
    (water.field.ox, water.field.oz, water.field.cell) = (ox, oz, cell);
    let w = World::of(water);
    assert!(w.around().fits([-100.0, 0.0], FRAC_PI_2), "open water");
    assert!(!w.around().fits([200.0, 0.0], FRAC_PI_2), "below the hill");
    assert!(super::berth::near(&w.around(), [200.0, 0.0]).is_none());
    assert!(super::berth::near(&w.around(), [-100.0, 0.0]).is_some());
    let mut b = at(0.0, 0.0, FRAC_PI_2);
    w.run(&mut b, 20.0, 1.0, 0.0);
    assert!(
        b.at[0] > 50.0 && b.at[0] < 85.0,
        "stops at the hill: {}",
        b.at[0]
    );
}
