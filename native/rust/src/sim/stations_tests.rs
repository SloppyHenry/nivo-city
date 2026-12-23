//! Bays find their way onto the street in any city.

use super::super::lanes::Piece;
use super::*;

/// A place at (x, z), turned by quarter turns.
pub(crate) fn place(x: f32, z: f32, quarters: i32) -> Place {
    let a = quarters as f32 * std::f32::consts::FRAC_PI_2;
    Place {
        x: [a.cos(), 0.0, -a.sin()],
        y: [0.0, 1.0, 0.0],
        z: [a.sin(), 0.0, a.cos()],
        o: [x, 0.0, z],
    }
}

/// Straight lane along x at `z`, from -100 to 100.
fn lane(z: f32) -> LaneNet {
    let p = Piece::new(Kind::Lane, vec![[-100.0, 0.0, z], [100.0, 0.0, z]], 13.0);
    LaneNet { pieces: vec![p] }
}

const FIRE_STATION: &str = "oeffentlich/feuerwache";

#[test]
fn every_vehicle_of_the_rules_is_known_and_every_unit_has_a_bay() {
    let units: Vec<u8> = (RULES.models.values().flatten())
        .map(|b| unit_of_type(&b.vehicle))
        .collect();
    for u in [1, 2, 3] {
        assert!(units.contains(&u), "nobody answers calls of unit {u}");
    }
    assert!(rules("hochhaeuser/mt_wohn").is_empty());
}

#[test]
fn the_way_leads_through_the_gate_onto_the_lane() {
    let net = lane(-20.0);
    let all = bays(&net, &[(FIRE_STATION.into(), place(0.0, 0.0, 0))], &[]);
    assert_eq!(all.len(), 5);
    for b in &all {
        let w = b.way.as_ref().expect("a lane right in front");
        let mid = |s: &Step| mix(s.front, s.rear, 0.5);
        let first = mid(&w.steps[0]);
        assert!(dist(first, b.at) < 0.05);
        let gate = mid(&w.at(w.gate));
        assert!(dist(gate, b.gate()) < 0.3, "{gate:?} {:?}", b.gate());
        let end = w.steps.last().unwrap();
        let on = net.point_at(0, w.join);
        assert!(dist(mid(end), [on[0], on[2]]) < 0.4, "{end:?} {on:?}");
        assert!((end.front[1] - end.rear[1]).abs() < 0.25, "along the lane");
        for p in w.steps.windows(2) {
            assert!(dist(p[0].front, p[1].front) < 2.0 * STEP, "no jumps");
        }
    }
}

#[test]
fn turned_buildings_work_too() {
    // Facing +z after half a turn: a lane on that side is reached, the other one not.
    let at = [(FIRE_STATION.to_string(), place(0.0, 0.0, 2))];
    assert!(bays(&lane(20.0), &at, &[])[0].way.is_some());
    assert!(bays(&lane(-20.0), &at, &[])[0].way.is_none());
}

#[test]
fn a_house_in_the_way_keeps_the_car_in() {
    let house = vec![[-40.0, -17.0], [40.0, -17.0], [40.0, -14.0], [-40.0, -14.0]];
    let own = vec![[-18.0, -12.5], [18.0, -12.5], [18.0, 12.5], [-18.0, 12.5]];
    let at = [(FIRE_STATION.to_string(), place(0.0, 0.0, 0))];
    assert!(
        bays(&lane(-22.0), &at, std::slice::from_ref(&own))[0]
            .way
            .is_some()
    );
    assert!(bays(&lane(-22.0), &at, &[own, house])[0].way.is_none());
}

#[test]
fn the_gate_opens_only_for_its_own_moving_or_called_car() {
    let all = bays(
        &lane(-20.0),
        &[(FIRE_STATION.into(), place(0.0, 0.0, 0))],
        &[],
    );
    let b = &all[0];
    assert!(!b.open_for(b.at, false));
    assert!(b.open_for(b.at, true));
    assert!(b.open_for(b.gate(), false));
    assert!(!b.open_for([80.0, -20.0], true));
}
