//! Ground, streets, houses and water around the subway, and whole building steps.

use super::build::Via;
use super::check::{Finding, Kind, check};
use super::doc::Doc;
use super::line::{FLAT, Line};
use super::net::Station;
use super::shift::What;
use super::site::{Road, Site};
use super::snap::Way;
use super::tests::{R, hall, town, wish};
use super::words::words;
use crate::map_check::input::House;
use crate::map_check::water::Water;
use crate::water::river::RiverPoint;

const MAIN: [[f32; 3]; 2] = [[-600.0, 0.0, 0.0], [600.0, 0.0, 0.0]];

/// Main street with sidewalks along `line` (x, height, z).
pub fn street(line: &[[f32; 3]]) -> Road {
    Road {
        line: line.to_vec(),
        half: 8.0,
        band: 16.0,
        forced: 0,
        driven: true,
        main: true,
    }
}

/// A river along x = 300, 2.1 m deep.
pub fn river() -> Water {
    let p = |z: f32| RiverPoint {
        x: 300.0,
        z,
        width: 18.0,
        depth: 2.1,
        level: 0.0,
    };
    let mut w = Water {
        rivers: vec![vec![p(-600.0), p(600.0)]],
        ..Water::default()
    };
    w.index();
    w
}

/// Hills: the ground rises along x by `grade`, with a dip of `dip` m around x = 0.
fn hills(grade: f32, dip: f32) -> Water {
    let (cols, rows, cell) = (200, 20, 8.0);
    let (ox, oz) = (-800.0, -80.0);
    let height = |i: usize| {
        let x = ox + ((i % cols) as f32 + 0.5) * cell;
        grade * x - dip * (-(x / 60.0).powi(2)).exp()
    };
    Water {
        ox,
        oz,
        cell,
        cols,
        rows,
        heights: (0..cols * rows).map(height).collect(),
        ..Water::default()
    }
}

fn two_halls(site: Site) -> (Doc, Site) {
    let mut e = town(Way::Magnet);
    e.site = site;
    hall(&mut e, [-250.0, 0.0], 0.0);
    e.hall_to([250.0, 0.0], R, &wish(0.0, true));
    e.hall_click();
    (Doc::default().merged(&e.net, &e.site), e.site)
}

fn kinds(all: &[Finding]) -> Vec<Kind> {
    all.iter().map(|f| f.kind).collect()
}

#[test]
fn stations_and_tracks_follow_the_ground() {
    let (doc, site) = two_halls(Site::new(hills(0.005, 0.0), &[], &[]));
    let y: Vec<f64> = doc.halls.iter().map(|h| h.station.y).collect();
    assert!(
        (y[0] - (FLAT - 1.25)).abs() < 0.02 && (y[1] - (FLAT + 1.25)).abs() < 0.02,
        "{y:?}"
    );
    assert_eq!(kinds(&check(&doc, &site)), vec![]);
    // A valley between the stations pushes the tunnel down, not too steeply.
    let (doc, site) = two_halls(Site::new(hills(0.0, 4.0), &[], &[]));
    assert_eq!(kinds(&check(&doc, &site)), vec![]);
    let line = Line::stored(
        &doc.net(),
        &doc.stretches[0].track,
        &doc.stretches[0].profile,
    );
    let (_, q, _) = line.nearest([0.0, 0.0]).expect("near");
    assert!(q.y < FLAT - 3.6, "{}", q.y);
    // Too deep for the distance: no track on its own, and the reason has a name.
    let (doc, site) = two_halls(Site::new(hills(0.0, 14.0), &[], &[]));
    assert!(doc.stretches.is_empty());
    let c = doc
        .net()
        .calmest(doc.halls[0].station.id, doc.halls[1].station.id, &[], &site);
    assert!(c.expect("choice").bad > 0.0);
}

#[test]
fn a_street_counts_instead_of_the_ground_below_it() {
    let raised = [[-600.0, 2.0, 0.0], [600.0, 2.0, 0.0]];
    let site = Site::new(hills(0.0, 0.0), &[street(&raised)], &[]);
    assert!((site.surface(0.0, 10.0) - 2.0).abs() < 1e-6);
    assert!(site.surface(0.0, 30.0).abs() < 1e-6);
    // A bridge leaves the ground alone, a tunnel takes room below it.
    let high = [[-600.0, 6.0, 0.0], [600.0, 6.0, 0.0]];
    let site = Site::new(hills(0.0, 0.0), &[street(&high)], &[]);
    assert!(site.surface(0.0, 0.0).abs() < 1e-6 && site.others.all.is_empty());
    let low = [[0.0, -8.0, -200.0], [0.0, -8.0, 200.0]];
    let (doc, site) = two_halls(Site::new(hills(0.0, 0.0), &[street(&low)], &[]));
    let all = check(&doc, &site);
    assert_eq!(kinds(&all), vec![Kind::Blocked]);
    assert!(words(&doc, &all[0]).text.contains("Straßentunnel"));
}

#[test]
fn stairs_need_a_sidewalk_and_houses_stay_free() {
    let findings = |road: Road, houses: &[House]| {
        let (doc, site) = two_halls(Site::new(Water::default(), &[road], houses));
        (doc.halls[0].exits.len(), kinds(&check(&doc, &site)))
    };
    assert_eq!(findings(street(&MAIN), &[]), (4, vec![]));
    let wide = Road {
        half: 11.0,
        ..street(&MAIN)
    };
    let (exits, all) = findings(wide, &[]);
    assert!(
        exits == 4 && all.len() == 8 && all.iter().all(|k| *k == Kind::Road),
        "{all:?}"
    );
    let house = |x: f32, z: f32| House {
        x,
        z,
        rot: 0.3,
        hx: 6.0,
        hz: 6.0,
    };
    // One house beside the station takes one place, one on top of it blocks the station.
    assert_eq!(findings(street(&MAIN), &[house(-278.0, 16.5)]), (3, vec![]));
    let (_, all) = findings(street(&MAIN), &[house(-250.0, 9.0)]);
    assert_eq!(all, vec![Kind::House]);
    assert_eq!(
        findings(street(&MAIN), &[house(0.0, 0.0)]).1,
        vec![],
        "tunnels may"
    );
}

#[test]
fn a_station_in_the_river_is_named() {
    let mut e = town(Way::Magnet);
    e.site = Site::new(river(), &[street(&MAIN)], &[]);
    e.hall_to([300.0, 0.0], R, &wish(0.0, false));
    e.hall_click();
    let doc = Doc::default().merged(&e.net, &e.site);
    assert!(kinds(&check(&doc, &e.site)).contains(&Kind::Water));
}

#[test]
fn lines_follow_the_building() {
    let mut e = town(Way::Magnet);
    let mut doc = Doc::default();
    let mut put = |e: &mut super::edit::Edit, x: f64| {
        e.hall_to([x, 0.0], R, &wish(0.0, true));
        e.hall_click();
        doc = doc.merged(&e.net, &e.site);
        doc.clone()
    };
    assert!(
        put(&mut e, -400.0).services.is_empty(),
        "one station is no line"
    );
    assert_eq!(put(&mut e, 0.0).services[0].stops, vec![1, 2]);
    let end = put(&mut e, 200.0);
    assert_eq!(end.services[0].stops, vec![1, 2, 4]);
    let mid = put(&mut e, -200.0);
    assert_eq!(
        mid.services[0].stops,
        vec![1, 6, 2, 4],
        "a station on the track joins in"
    );
    assert_eq!((mid.services.len(), mid.services[0].cars), (1, 4));
    // Taking it out again joins both tracks.
    e.delete(What::Station(6));
    let out = mid.merged(&e.net, &e.site);
    assert_eq!(
        (out.stretches.len(), &out.services[0].stops[..]),
        (2, &[1, 2, 4][..])
    );
    assert_eq!(kinds(&check(&out, &e.site)), vec![]);
}

#[test]
fn connecting_finds_a_way_and_keeps_given_points() {
    let site = Site::new(Water::default(), &[], &[]);
    let hall = |id, x, z, h| Station {
        id,
        x,
        z,
        h,
        y: FLAT,
        len: 64.0,
    };
    let net = super::net::Net {
        next: 2,
        stations: vec![hall(1, 0.0, 0.0, 0.0), hall(2, 300.0, 60.0, 0.0)],
        tracks: Vec::new(),
    };
    let c = net.connect(1, 2, &[], &site, &|_| true).expect("direct");
    assert!(c.bad <= 0.0 && c.track.points.is_empty());
    let via = [Via {
        p: [150.0, 34.0],
        y: Some(-8.0),
    }];
    let c = net.connect(1, 2, &via, &site, &|_| true).expect("via");
    assert!(c.bad <= 0.0 && c.track.points[0].node.dist([150.0, 34.0]) < 1e-6);
    // Something in the direct way: the track goes around it.
    let free = |t: &super::net::Track| !t.points.is_empty();
    let c = net.connect(1, 2, &[], &site, &free).expect("detour");
    assert!(c.bad <= 0.0 && c.track.points.len() == 1);
}
