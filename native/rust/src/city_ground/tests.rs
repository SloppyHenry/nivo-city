use super::plan::*;
use super::tufts::{Field, Grass};
use crate::plan_geo::area;

type P = [f32; 2];

fn rect(x: f32, z: f32, w: f32, d: f32) -> Vec<P> {
    vec![[x, z], [x + w, z], [x + w, z + d], [x, z + d]]
}

#[test]
fn high_rises_stand_on_paving_parks_on_grass() {
    assert_eq!(ground_of("TÜRMEVIERTEL", 0.0, 5000.0).base, SLABS);
    let huge = ground_of("BAHNHOFSVIERTEL", 0.1, 500_000.0);
    assert_eq!((huge.base, huge.around), (LAWN, SLABS));
    assert_eq!(ground_of("STADTPARK", 0.3, 90_000.0).base, LAWN);
    let homes = ground_of("SUEDSTADT", 0.2, 5000.0);
    assert_eq!((homes.base, homes.around), (LAWN, SLABS));
    assert_eq!(ground_of("SLUMS", 0.2, 5000.0).around, GRAVEL);
    assert_eq!(ground_of("INDUSTRIE", 0.2, 5000.0).around, YARD);
}

#[test]
fn blocks_without_a_district_go_by_their_houses() {
    assert_eq!(ground_of("", 0.3, 5000.0).base, SLABS);
    assert_eq!(ground_of("", 0.1, 5000.0).base, LAWN);
    assert_eq!(ground_of("", 0.0, 5000.0).base, LAWN);
    assert_eq!(ground_of("", 0.0, 100_000.0).base, WILD);
}

#[test]
fn a_house_counts_for_the_smallest_block_around_it() {
    let rings = [
        Ring::new(rect(0.0, 0.0, 300.0, 300.0)),
        Ring::new(rect(100.0, 100.0, 40.0, 40.0)),
    ];
    let names = [String::new(), String::new()];
    let houses = [rect(110.0, 110.0, 20.0, 20.0), rect(900.0, 0.0, 5.0, 5.0)];
    let (grounds, homes) = plan(&rings, &names, &houses);
    assert_eq!(homes, vec![Some(1), None]);
    assert_eq!((grounds[0].base, grounds[1].base), (WILD, SLABS));
}

#[test]
fn split_keeps_the_area_and_stays_in_the_grid() {
    let tri = [[0.0, 0.0], [10.0, 0.0], [0.0, 10.0]];
    let parts = split(&tri, 4.0);
    let sum: f32 = parts.as_chunks::<3>().0.iter().map(|t| area(t).abs()).sum();
    assert!((sum - 50.0).abs() < 1e-3);
    for t in parts.as_chunks::<3>().0 {
        let wide = t.iter().map(|p| p[0]).fold(f32::MIN, f32::max)
            - t.iter().map(|p| p[0]).fold(f32::MAX, f32::min);
        assert!(wide <= 4.0 + 1e-4);
    }
}

/// Paved block left of the street x = 50, lawn with a house right of it.
fn town() -> Field {
    let mut f = Field::default();
    f.add_city(rect(-5.0, -5.0, 110.0, 110.0));
    f.add_block(rect(0.0, 0.0, 50.0, 100.0), SLABS);
    f.add_block(rect(50.0, 0.0, 50.0, 100.0), LAWN);
    f.add_line([50.0, 0.0], [50.0, 100.0], 8.0);
    f.add_poly(rect(70.0, 40.0, 10.0, 10.0));
    f
}

#[test]
fn grass_grows_only_on_green() {
    let f = town();
    assert_eq!(f.grass_at([20.0, 50.0]), None, "paving");
    assert_eq!(f.grass_at([55.0, 50.0]), None, "street");
    assert_eq!(f.grass_at([75.0, 45.0]), None, "house");
    assert_eq!(
        f.grass_at([-3.0, 50.0]),
        Some((Grass::Lawn, 0.0)),
        "in the city, but in no block"
    );
    assert_eq!(f.grass_at([90.0, 50.0]), Some((Grass::Lawn, 0.0)));
    assert_eq!(f.grass_at([200.0, 50.0]), Some((Grass::Meadow, 0.0)));
}

#[test]
fn strips_and_drawn_areas_come_first() {
    let mut f = town();
    f.add_strip([50.0, 10.0], [50.0, 90.0], 1.5, 0.17);
    f.add_drawn(rect(10.0, 10.0, 10.0, 10.0), true);
    f.add_drawn(rect(85.0, 10.0, 10.0, 10.0), false);
    assert_eq!(f.grass_at([50.0, 50.0]), Some((Grass::Lawn, 0.17)));
    assert_eq!(f.grass_at([50.0, 95.0]), None);
    assert_eq!(f.grass_at([15.0, 15.0]), Some((Grass::Lawn, 0.0)));
    assert_eq!(f.grass_at([90.0, 15.0]), None);
}

#[test]
fn grass_closes_and_is_lower_in_the_city() {
    let f = town();
    let mut lawn = Field::default();
    lawn.add_block(rect(-100.0, -100.0, 200.0, 200.0), LAWN);
    let a = lawn.tufts([0.0, 0.0], 30.0, 9999);
    let b = Field::default().tufts([0.0, 0.0], 30.0, 9999);
    // Closed: more patches than square metres, in town and outside.
    let ground = std::f32::consts::PI * 30.0 * 30.0;
    assert!(a.len() as f32 > ground * 1.5 && b.len() == a.len());
    let top = |l: &[super::tufts::Tuft]| l.iter().map(|t| t.tall).fold(0.0, f32::max);
    assert!(top(&a) < 0.25 && top(&b) > 0.5);
    // The same place grows the same tufts wherever the view stands.
    let near = f.tufts([90.0, 60.0], 10.0, 9999);
    let far = f.tufts([93.0, 62.0], 14.0, 9999);
    assert!(near.iter().all(|t| far.iter().any(|q| q.at == t.at)));
    assert_eq!(f.tufts([90.0, 60.0], 10.0, 5).len(), 5);
}

#[test]
fn a_narrow_lawn_has_no_gaps() {
    let mut f = Field::default();
    f.add_block(rect(-20.0, -20.0, 40.0, 40.0), LAWN);
    // 1.7 m of grass between two pavings, across the grid.
    f.add_poly(rect(-20.0, -20.0, 40.0, 20.13));
    f.add_poly(rect(-20.0, 1.83, 40.0, 18.0));
    let mut x: Vec<f32> = f
        .tufts([0.0, 1.0], 10.0, 999)
        .iter()
        .map(|t| t.at[0])
        .collect();
    x.sort_by(f32::total_cmp);
    assert!(x.len() > 20);
    let gap = x.windows(2).map(|w| w[1] - w[0]).fold(0.0, f32::max);
    assert!(gap < 1.2, "{gap}");
}

#[test]
fn land_inside_the_outline_without_a_block_is_mown() {
    let f = town();
    assert_eq!(f.grass_at([102.0, 50.0]), Some((Grass::Lawn, 0.0)));
    assert_eq!(f.grass_at([150.0, 50.0]), Some((Grass::Meadow, 0.0)));
}
