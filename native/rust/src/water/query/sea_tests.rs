use super::sea::Cells;
use super::*;
use crate::water::query::city::{City, CityRiver};

/// 20 x 12 cells of 8 m: sea in the cells `wet` says, land at 2 m elsewhere.
fn scene(wet: impl Fn(i32, i32) -> bool) -> Scene {
    let (cols, rows) = (20, 12);
    let on = |i: i32| wet(i % cols, i / cols);
    let field = Field {
        heights: (0..cols * rows)
            .map(|i| if on(i) { -4.0 } else { 2.0 })
            .collect(),
        water: (0..cols * rows).map(|i| u8::from(on(i))).collect(),
        cols,
        rows,
        ox: 0.0,
        oz: 0.0,
        cell: 8.0,
    };
    Scene {
        field,
        ..Default::default()
    }
}

const ALL: Cells = Cells {
    x0: 0,
    z0: 0,
    x1: 20,
    z1: 12,
};

fn count(list: &[Cells], x: i32, z: i32) -> usize {
    let holds = |c: &&Cells| x >= c.x0 && x < c.x1 && z >= c.z0 && z < c.z1;
    list.iter().filter(holds).count()
}

#[test]
fn sheet_covers_every_sea_cell_once_and_the_banks_around() {
    let wet = |x: i32, z: i32| (5..9).contains(&x) || (z == 6 && x < 14);
    let s = scene(wet);
    let b = s.sea_block(ALL, 8);
    for z in 0..12 {
        for x in 0..20 {
            assert_eq!(count(&b.open, x, z), usize::from(wet(x, z)), "{x} {z}");
            let near = (-1..=1).any(|i| {
                (-1..=1).any(|k| {
                    (0..12).contains(&(z + k)) && (0..20).contains(&(x + i)) && wet(x + i, z + k)
                })
            });
            assert_eq!(
                count(&b.bank, x, z),
                usize::from(near && !wet(x, z)),
                "bank {x} {z}"
            );
        }
    }
    assert!(b.open.len() < 8, "{:?}", b.open);
    assert!(b.spots.iter().all(|p| wet(p.0, p.1)) && b.spots.len() >= 4);
}

#[test]
fn neighbouring_blocks_meet_without_gap_or_overlap() {
    let s = scene(|x, _| (6..12).contains(&x));
    let mut open = Vec::new();
    let mut bank = Vec::new();
    for x0 in [0, 8, 16] {
        let b = s.sea_block(
            Cells {
                x0,
                x1: x0 + 8,
                ..ALL
            },
            8,
        );
        open.extend(b.open);
        bank.extend(b.bank);
    }
    for x in 0..20 {
        assert_eq!(count(&open, x, 5), usize::from((6..12).contains(&x)));
        assert_eq!(count(&bank, x, 5), usize::from(x == 5 || x == 12));
    }
}

#[test]
fn a_dry_map_has_no_sheet() {
    let s = scene(|_, _| false);
    let b = s.sea_block(ALL, 8);
    assert!(b.open.is_empty() && b.bank.is_empty() && b.spots.is_empty());
    assert!(s.sea_beyond(100.0, 0.0).is_empty());
    assert!(Scene::default().sea_block(ALL, 8).open.is_empty());
}

#[test]
fn rivers_and_lakes_keep_their_own_surface() {
    let mut s = scene(|x, _| x < 10);
    s.lake_cells.insert(5 * 20 + 3, SEA);
    let r = |z: f32| RiverPoint {
        x: 60.0,
        z,
        width: 10.0,
        depth: 2.0,
        level: SEA,
    };
    s.set_rivers(vec![vec![r(0.0), r(96.0)]]);
    let b = s.sea_block(ALL, 8);
    assert_eq!(count(&b.open, 3, 5) + count(&b.bank, 3, 5), 0, "lake");
    assert_eq!(count(&b.open, 7, 5) + count(&b.bank, 7, 5), 0, "river");
    assert_eq!(count(&b.open, 5, 5), 1);
}

#[test]
fn the_sea_goes_on_beyond_the_border() {
    let s = scene(|x, z| z == 11 && x != 7);
    let r = s.sea_beyond(100.0, 0.0);
    assert!(
        r.contains(&[0.0, 96.0, 160.0, 196.0]),
        "south, over the causeway {r:?}"
    );
    assert!(r.contains(&[-100.0, 88.0, 0.0, 96.0]) && r.contains(&[160.0, 88.0, 260.0, 96.0]));
    assert!(r.contains(&[-100.0, 96.0, 0.0, 196.0]) && r.contains(&[160.0, 96.0, 260.0, 196.0]));
    assert_eq!(r.len(), 5);
    let r = s.sea_beyond(100.0, 4.0);
    assert!(r.contains(&[0.0, 92.0, 160.0, 196.0]) && r.contains(&[-100.0, 88.0, 4.0, 96.0]));
}

/// The world map knows nothing of the sea of a map: its river ends there, the bed and the level
/// are those of the map.
#[test]
fn painted_sea_takes_the_place_of_the_city_river() {
    let mut s = scene(|x, _| x < 10);
    let line = vec![(-50.0, 48.0, 0.0), (300.0, 48.0, 0.0)];
    let river = CityRiver {
        pts: line,
        half: 20.0,
        depth: 3.0,
    };
    s.city = City::new(vec![river], vec![], -0.2, -0.38);
    let p = s.sample(40.0, 48.0);
    assert_eq!((p.level, p.bed), (SEA, -4.0));
    assert!(s.sea_at(40.0, 48.0));
    // Nor does it lie higher in the strip between the last painted cell and the quay.
    s.field.heights[6 * 20 + 10] = -1.0;
    assert_eq!(s.sample(84.0, 52.0).level, SEA);
    let b = s.sea_block(ALL, 8);
    assert_eq!(count(&b.open, 10, 6) + count(&b.bank, 10, 6), 1);
    s.covered = true;
    assert_eq!(s.sample(40.0, 48.0).level, -0.2, "the city water itself");
}

/// A quay whose line lies a little seawards of the painted cells: the dredged strip in front of
/// it is sea, not a dry pit; the land behind the line is dry.
#[test]
fn dredged_strip_before_a_quay_is_sea() {
    let mut s = scene(|x, _| x < 9);
    s.works.push(shape::Work {
        kind: shape::QUAY,
        crest: 2.5,
        level: SEA,
        depth: 2.5,
        side: -1.0,
        pts: vec![(78.0, 0.0), (78.0, 96.0)],
        open: vec![false; 2],
    });
    let strip = s.sample(77.0, 48.0);
    assert!(strip.wet() && strip.depth() > 2.0, "{strip:?}");
    assert!(!s.sample(78.5, 48.0).wet(), "land behind the line");
}
