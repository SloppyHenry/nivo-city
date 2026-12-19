use super::guard::{self, Area};
use super::shape::{self, Kind};
use crate::terrain_tools::grid::Field;

fn field(n: i32) -> Field {
    Field {
        cols: n,
        rows: n,
        ox: 0.0,
        oz: 0.0,
        cell: 8.0,
        lo: -8.0,
        hi: 300.0,
    }
}

fn hilly(f: &Field) -> Vec<f32> {
    (0..f.len()).map(|i| (i % 7) as f32 * 0.5 + 3.0).collect()
}

#[test]
fn only_the_strip_changes() {
    let f = field(60);
    for kind in [Kind::Meer, Kind::Berge, Kind::Dunst] {
        let before = hilly(&f);
        let mut h = before.clone();
        shape::shape(&mut h, &f, &[], kind, 80.0, 7);
        for iz in 0..f.rows {
            for ix in 0..f.cols {
                let i = f.idx(ix, iz);
                if shape::border_distance(&f, ix, iz) >= 80.0 {
                    assert_eq!(h[i], before[i], "{kind:?} inside at {ix},{iz}");
                }
            }
        }
        assert_ne!(h, before, "{kind:?} changes the strip");
    }
}

#[test]
fn sea_falls_below_water_and_mountains_rise() {
    let f = field(60);
    let mut sea = hilly(&f);
    shape::shape(&mut sea, &f, &[], Kind::Meer, 80.0, 1);
    assert!(sea[f.idx(0, 30)] < -5.0, "border under the sea level");
    assert!(sea[f.idx(30, 59)] < -5.0);
    let mut hills = hilly(&f);
    shape::shape(&mut hills, &f, &[], Kind::Berge, 80.0, 1);
    assert!(hills[f.idx(0, 30)] > 40.0, "mountains at the border");
    let mut plain = hilly(&f);
    shape::shape(&mut plain, &f, &[], Kind::Dunst, 80.0, 1);
    let edge = plain[f.idx(0, 30)];
    assert!(
        (edge - plain[f.idx(0, 10)]).abs() < 0.01,
        "flat at the border"
    );
}

#[test]
fn roads_keep_their_cells() {
    let f = field(40);
    let before = hilly(&f);
    let mut locked = vec![0_u8; f.len()];
    locked[f.idx(0, 20)] = 1;
    let mut h = before.clone();
    shape::shape(&mut h, &f, &locked, Kind::Meer, 64.0, 3);
    assert_eq!(
        h[f.idx(0, 20)],
        before[f.idx(0, 20)],
        "causeway under the street"
    );
    assert!(h[f.idx(0, 21)] < -5.0, "the cell next to it is sea");
}

#[test]
fn unknown_or_broken_input_changes_nothing() {
    let f = field(10);
    let before = hilly(&f);
    let mut h = before.clone();
    shape::shape(&mut h, &f, &[], Kind::Meer, 0.0, 1);
    assert_eq!(h, before);
    let mut short = vec![1.0; 5];
    shape::shape(&mut short, &f, &[], Kind::Berge, 40.0, 1);
    assert_eq!(short, vec![1.0; 5]);
    assert_eq!(Kind::from_name("wüste"), None);
}

#[test]
fn guard_brakes_towards_the_border_only() {
    let a = Area {
        x0: 0.0,
        z0: 0.0,
        x1: 1000.0,
        z1: 1000.0,
    };
    let far = guard::step(&a, (500.0, 500.0), (10.0, 0.0));
    assert_eq!(far.vel, (10.0, 0.0));
    assert_eq!(far.warn, 0.0);
    let near = guard::step(&a, (990.0, 500.0), (10.0, 3.0));
    assert!(
        near.vel.0 < 4.0 && near.vel.0 >= 0.0,
        "braked: {:?}",
        near.vel
    );
    assert_eq!(near.vel.1, 3.0, "along the border unchanged");
    assert_eq!(near.warn, 1.0);
    let back = guard::step(&a, (990.0, 500.0), (-10.0, 0.0));
    assert_eq!(back.vel, (-10.0, 0.0), "turning back is never braked");
    let out = guard::step(&a, (1004.0, 500.0), (5.0, 0.0));
    assert_eq!(out.pos, (1000.0, 500.0), "pulled back onto the border");
    assert_eq!(out.vel.0, 0.0);
}

#[test]
fn exits_find_streets_that_reach_the_border() {
    let a = Area {
        x0: 0.0,
        z0: 0.0,
        x1: 1000.0,
        z1: 1000.0,
    };
    let ends = [
        980.0, 400.0, 1.0, 0.0, 500.0, 500.0, 1.0, 0.0, 30.0, 20.0, 0.0, -2.0,
    ];
    let out = guard::exits(&a, &ends, 60.0);
    assert_eq!(out, vec![1000.0, 400.0, 1.0, 0.0, 30.0, 0.0, 0.0, -1.0]);
}
