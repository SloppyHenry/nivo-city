//! Storing, checking and the rooms below the ground.

use super::check::{Kind, check};
use super::doc::{Doc, Service};
use super::line::Line;
use super::site::Site;
use super::snap::Way;
use super::tests::{R, draw, hall, town, wish};
use crate::map_check::water::Water;
use crate::underground::{Kind as RoomKind, Room};

/// Three stations; the second track bends away and dives below the canal.
pub fn line_doc() -> Doc {
    let mut e = town(Way::Magnet);
    hall(&mut e, [-400.0, 0.0], 0.0);
    e.hall_to([-100.0, 0.0], R, &wish(0.0, true));
    e.hall_click();
    assert_eq!(e.net.tracks.len(), 1, "stations link on their own");
    draw(
        &mut e,
        &[[-68.0, 0.0], [60.0, 30.0], [200.0, 100.0], [420.0, 140.0]],
    );
    let t = e.net.tracks.last().expect("track").clone();
    let end = t.points.last().expect("end").node;
    let len = 64.0;
    let at = [
        end.x + 0.5 * len * end.h.cos(),
        end.z + 0.5 * len * end.h.sin(),
    ];
    let id = e.net.new_id();
    e.net.stations.push(super::net::Station {
        id,
        x: at[0],
        z: at[1],
        h: end.h,
        y: -5.95,
        len,
    });
    let own = e.net.tracks.last_mut().expect("track");
    own.points.pop();
    own.b = Some((id, false));
    let mut doc = Doc::default().merged(&e.net, &e.site);
    doc.services = vec![Service {
        id: 1,
        name: "U1".into(),
        color: "22e7ff".into(),
        stops: e.net.stations.iter().map(|s| s.id).collect(),
        headway: 120.0,
        cars: 4,
        train: "alt".into(),
    }];
    doc
}

fn level(ground: f32) -> Site {
    let water = Water {
        cell: 1000.0,
        cols: 2,
        rows: 2,
        heights: vec![ground; 4],
        ..Water::default()
    };
    Site::new(water, &[], &[])
}

/// Findings on flat ground at height `ground`.
fn kinds(doc: &Doc, ground: f32) -> Vec<Kind> {
    let all = check(doc, &level(ground));
    all.iter().map(|f| f.kind).collect()
}

#[test]
fn writing_and_reading_changes_nothing() {
    let doc = line_doc();
    let once = doc.write().to_string();
    let again = Doc::parse(&once).expect("valid");
    assert_eq!(again.write().to_string(), once);
    // Rounded numbers still give the same track within a few millimeters.
    let (a, b) = (doc.net(), again.net());
    for (s, t) in doc.stretches.iter().zip(&again.stretches) {
        let (p, q) = (
            Line::stored(&a, &s.track, &s.profile),
            Line::stored(&b, &t.track, &t.profile),
        );
        assert!((p.length() - q.length()).abs() < 5e-3);
        for i in 0..p.pieces.len() {
            for (u, v) in p.sections(i, 4.0).iter().zip(q.sections(i, 4.0)) {
                assert!((u.x - v.x).hypot(u.z - v.z) < 5e-3 && (u.y - v.y).abs() < 5e-3);
            }
        }
    }
}

#[test]
fn numbers_with_a_point_are_ids_too() {
    // Godot writes whole numbers as 1.0.
    let text = line_doc().write().to_string();
    let text = text.replace("\"id\":1,", "\"id\":1.0,");
    assert!(Doc::parse(&text).is_ok());
}

#[test]
fn broken_maps_are_refused_with_reasons() {
    let good = line_doc().write();
    type Break = fn(&mut serde_json::Value);
    let cases: [(&str, Break); 8] = [
        ("id", |v| v["bahnhoefe"][0]["id"] = 0.into()),
        ("doppelte id", |v| {
            v["bahnhoefe"][1]["id"] = v["bahnhoefe"][0]["id"].clone();
        }),
        ("gibt es nicht", |v| v["linien"][0]["halte"][0] = 99.into()),
        ("doppelt angeschlossen", |v| {
            v["strecken"][1]["a"] = v["strecken"][0]["a"].clone();
        }),
        ("Bereich", |v| v["bahnhoefe"][0]["x"] = 1e7.into()),
        ("profil", |v| {
            v["strecken"][0]["profil"] = [[0, 0]].into_iter().map(Vec::from).collect()
        }),
        ("takt", |v| v["linien"][0]["takt"] = 1.into()),
        ("Liste", |v| v["strecken"] = 3.into()),
    ];
    for (word, change) in cases {
        let mut v = good.clone();
        change(&mut v);
        let err = Doc::read(&v).expect_err(word);
        assert!(err.iter().any(|e| e.contains(word)), "{word}: {err:?}");
    }
    assert!(Doc::parse("[]").is_err() && Doc::parse("{").is_err());
}

#[test]
fn a_good_line_has_no_findings_and_faults_are_named() {
    let doc = line_doc();
    assert_eq!(kinds(&doc, 0.0), vec![]);
    assert!(kinds(&doc, -2.0).contains(&Kind::Shallow));
    assert!(kinds(&doc, 2.0).contains(&Kind::Uneven));
    let garage = Room::rect(
        [-250.0, 0.0],
        0.3,
        [20.0, 10.0],
        [-8.0, -1.0],
        (RoomKind::Garage, 7),
    );
    let mut site = level(0.0);
    site.others.all.push(garage);
    let all = check(&doc, &site);
    assert_eq!(all.len(), 1, "{all:?}");
    assert_eq!((all[0].kind, all[0].value), (Kind::Blocked, 3.0));

    let mut d = doc.clone();
    d.halls[0].exits = vec!["a".into(), "c".into()];
    d.services[0].cars = 4;
    d.halls[1].station.len = 32.0;
    d.stretches.pop();
    let found = kinds(&d, 0.0);
    for k in [Kind::NoStairs, Kind::NoTrack] {
        assert!(found.contains(&k), "{k:?} in {found:?}");
    }
    let mut d = doc.clone();
    d.services[0].headway = 30.0;
    assert!(kinds(&d, 0.0).contains(&Kind::Headway));
    let mut d = doc;
    let point = d.stretches[1].track.points[0];
    d.stretches[1].track.points[0].node.k = 0.03;
    d.stretches[1].profile[0].1 = 20.0;
    assert_ne!(point, d.stretches[1].track.points[0]);
    let found = kinds(&d, 0.0);
    assert!(
        found.contains(&Kind::Radius) && found.contains(&Kind::Grade),
        "{found:?}"
    );
}
