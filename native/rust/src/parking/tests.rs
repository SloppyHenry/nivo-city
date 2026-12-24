//! The rules on the real layouts of the parking models and on small made-up sites.

use serde_json::{Value, json};

use super::Refusal;
use super::barrier::Barrier;
use super::occupancy::Wish;
use super::site::{self, HOUR_S, Rate, Site, Size, Way};
use super::state::{Driver, Event, Parking, Spot};
use super::ticket::{Funds, LEAVE_S, Payment};

const CAR: Size = Size {
    length: 4.6,
    width: 2.0,
    height: 1.5,
};
const RICH: Funds = Funds { cash: 100, bank: 0 };

fn driver(id: &'static str, car: &'static str, funds: Funds) -> Driver<'static> {
    Driver { id, car, funds }
}

fn anna() -> Driver<'static> {
    driver("anna", "own:anna", RICH)
}

/// A known model at `o`, turned so that its x axis points along `x`.
fn placed(model: &str, o: [f64; 3], x: [f64; 2]) -> Value {
    let all: Value = serde_json::from_str(include_str!("parking_sites.json")).unwrap();
    let mut v = all[format!("parken/{model}")].clone();
    v["modell"] = json!(format!("parken/{model}"));
    v["x"] = json!([x[0], 0.0, x[1]]);
    v["z"] = json!([-x[1], 0.0, x[0]]);
    v["o"] = json!(o);
    v
}

fn parking(list: &[Value]) -> Parking {
    let mut p = Parking::default();
    p.set_sites(site::read(&json!(list).to_string()));
    p
}

fn city() -> Parking {
    parking(&[placed("park_lot_city", [100.0, 0.0, 50.0], [1.0, 0.0])])
}

fn key(p: &Parking) -> String {
    p.sites()[0].key.clone()
}

/// The point `s` m along the lane of the first gate that way.
fn lane(site: &Site, way: Way, s: f64) -> [f64; 2] {
    let g = site.gates.iter().find(|g| g.way == way).unwrap();
    [g.at[0] + g.dir[0] * s, g.at[1] + g.dir[1] * s]
}

fn on(at: [f64; 2]) -> Spot {
    Spot { at, y: None }
}

/// Drives through the gate from 8 m before to 8 m behind it in steps of 1 m.
fn pass(p: &mut Parking, d: &Driver, way: Way, now: f64) -> Vec<Event> {
    let site = p.sites()[0].clone();
    let mut out = Vec::new();
    for i in -8..8 {
        let (a, b) = (f64::from(i), f64::from(i + 1));
        out.extend(p.drive(
            d,
            lane(&site, way, a),
            on(lane(&site, way, b)),
            CAR.length,
            now,
        ));
        p.tick(0.2, now, &[]);
    }
    out
}

fn drive_in(p: &mut Parking, d: &Driver, now: f64) -> Vec<Event> {
    let k = key(p);
    let at = on(lane(&p.sites()[0].clone(), Way::In, -4.0));
    p.enter(&k, d, at, CAR, now).unwrap();
    pass(p, d, Way::In, now)
}

/// Parks `d` in the bay with number `n`.
fn park_in(p: &mut Parking, d: &Driver, n: usize, now: f64) -> String {
    let bay = p.sites()[0].bays[n].clone();
    let spot = Spot {
        at: bay.at,
        y: Some(bay.floor),
    };
    p.park(d.car, spot, CAR.length, now).unwrap().1
}

#[test]
fn every_model_is_read_with_its_bays_and_gates() {
    let want = [
        ("park_lot_city", 13, 2),
        ("park_lot_ev_hub", 12, 0),
        ("park_truck_yard", 10, 2),
        ("park_garage_multi", 82, 2),
        ("park_garage_modern_nivo", 57, 2),
        ("park_underground_entry", 34, 2),
    ];
    for (model, bays, gates) in want {
        let p = parking(&[placed(model, [0.0, 0.0, 0.0], [1.0, 0.0])]);
        let s = &p.sites()[0];
        assert_eq!((s.bays.len(), s.gates.len()), (bays, gates), "{model}");
        assert_eq!(s.rate.is_some(), gates > 0, "{model}: only barriers cost");
        for b in &s.bays {
            let hit = s.bay_at(b.at, Some(b.floor)).map(|h| h.id.as_str());
            assert_eq!(hit, Some(b.id.as_str()), "{model}");
        }
    }
}

#[test]
fn a_turned_site_works_like_a_straight_one() {
    let r = std::f64::consts::FRAC_1_SQRT_2;
    let mut p = parking(&[placed("park_lot_city", [-40.0, 3.0, 900.0], [r, r])]);
    let d = anna();
    let events = drive_in(&mut p, &d, 0.0);
    assert!(matches!(events[..], [Event::In { .. }]), "{events:?}");
    let id = park_in(&mut p, &d, 4, 5.0);
    assert_eq!(p.occupancy.who(&key(&p), &id), Some("own:anna"));
}

#[test]
fn the_price_is_free_first_then_by_the_hour_up_to_the_cap() {
    let r = Rate::default();
    let price = |h: f64| r.price(h * HOUR_S);
    assert_eq!((price(0.5), price(2.0), price(2.01)), (0, 0, 1));
    assert_eq!((price(3.0), price(3.5), price(500.0)), (1, 2, 20));
    assert_eq!((r.price(f64::NAN), r.price(-5.0)), (0, 0));
}

#[test]
fn a_whole_stay_from_the_button_to_the_street() {
    let mut p = city();
    let (k, d) = (key(&p), anna());
    let free = p.free_for(&p.sites()[0], None, "");
    assert_eq!(free, 13);
    assert!(p.blocks(&k, 0));
    let events = drive_in(&mut p, &d, 0.0);
    assert!(matches!(&events[..], [Event::In { pay, .. }] if pay.total() == 0));
    assert_eq!(
        p.free_for(&p.sites()[0], None, ""),
        12,
        "looking for a bay counts"
    );
    let bay = park_in(&mut p, &d, 3, 10.0);
    assert_eq!(
        p.free_for(&p.sites()[0], None, ""),
        12,
        "and is not counted twice"
    );
    assert_eq!(
        p.occupancy.bay_of("own:anna"),
        Some((k.as_str(), bay.as_str()))
    );
    // Five hours: two free, three to pay, at the machine on foot.
    let now = 5.0 * HOUR_S;
    let door = on(p.sites()[0].at);
    let paid = p.pay(&k, &d, door, now).unwrap();
    assert_eq!((paid.cash, paid.open), (3, 0));
    assert_eq!(p.pay(&k, &d, door, now), Err(Refusal::NothingDue));
    let gate = on(lane(&p.sites()[0].clone(), Way::Out, -3.0));
    let soon = now + LEAVE_S - 1.0;
    assert_eq!(p.leave(&k, &d, gate, soon).unwrap(), Payment::default());
    let events = pass(&mut p, &d, Way::Out, soon);
    assert!(matches!(&events[..], [Event::Out { pay, .. }] if pay.total() == 0));
    assert_eq!(p.free_for(&p.sites()[0], None, ""), 13);
    assert_eq!(
        p.ticket_view("anna", "own:anna", soon),
        json!({ "offen": 0 })
    );
}

#[test]
fn staying_on_after_paying_costs_only_the_rest() {
    let mut p = city();
    let (k, d) = (key(&p), anna());
    drive_in(&mut p, &d, 0.0);
    let door = on(p.sites()[0].at);
    assert_eq!(p.pay(&k, &d, door, 5.0 * HOUR_S).unwrap().cash, 3);
    assert_eq!(p.pay(&k, &d, door, 9.0 * HOUR_S).unwrap().cash, 4);
    assert_eq!(
        p.pay(&k, &d, door, 900.0 * HOUR_S).unwrap().cash,
        13,
        "20 at most"
    );
}

#[test]
fn nobody_is_locked_in_without_money() {
    let mut p = city();
    let k = key(&p);
    let poor = driver("bo", "own:bo", Funds { cash: 1, bank: 1 });
    drive_in(&mut p, &poor, 0.0);
    let now = 7.0 * HOUR_S;
    let door = on(p.sites()[0].at);
    assert_eq!(p.pay(&k, &poor, door, now), Err(Refusal::NotEnoughMoney));
    let gate = on(lane(&p.sites()[0].clone(), Way::Out, -3.0));
    let pay = p.leave(&k, &poor, gate, now).unwrap();
    assert_eq!((pay.cash, pay.bank, pay.open), (1, 1, 3));
    for _ in 0..20 {
        p.tick(0.1, now, &[]);
    }
    assert!(!p.blocks(&k, 1), "the way out is open");
    let broke = driver("bo", "own:bo", Funds::default());
    let events = pass(&mut p, &broke, Way::Out, now);
    assert!(matches!(&events[..], [Event::Out { pay, .. }] if *pay == Payment::default()));
    // The rest is due with the next parking.
    let front = on(lane(&p.sites()[0].clone(), Way::In, -4.0));
    assert_eq!(p.enter(&k, &broke, front, CAR, now), Err(Refusal::DebtOpen));
    let again = driver("bo", "own:bo", Funds { cash: 5, bank: 0 });
    let events = drive_in(&mut p, &again, now);
    assert!(matches!(&events[..], [Event::In { pay, .. }] if pay.cash == 3));
    assert_eq!(p.ticket_view("bo", "own:bo", now)["offen"], 0);
}

#[test]
fn without_a_ticket_the_way_out_is_free() {
    let mut p = city();
    let k = key(&p);
    let gate = on(lane(&p.sites()[0].clone(), Way::Out, -3.0));
    assert_eq!(p.leave(&k, &anna(), gate, 0.0), Ok(Payment::default()));
    assert!(pass(&mut p, &anna(), Way::Out, 1.0).is_empty());
}

#[test]
fn the_entrance_refuses_full_tall_and_far_cars() {
    let mut p = parking(&[placed("park_garage_multi", [0.0; 3], [1.0, 0.0])]);
    let (k, d) = (key(&p), anna());
    let site = p.sites()[0].clone();
    let gate = on(lane(&site, Way::In, -4.0));
    let far = on(lane(&site, Way::In, -20.0));
    assert_eq!(p.enter(&k, &d, far, CAR, 0.0), Err(Refusal::TooFar));
    let truck = Size { height: 3.4, ..CAR };
    assert_eq!(p.enter(&k, &d, gate, truck, 0.0), Err(Refusal::TooTall));
    for b in &site.bays {
        p.occupancy
            .occupy(&site, &b.id, &format!("city:{}", b.id))
            .unwrap();
    }
    assert_eq!(p.enter(&k, &d, gate, CAR, 0.0), Err(Refusal::Full));
    p.occupancy.release("city:001");
    assert!(p.enter(&k, &d, gate, CAR, 0.0).is_ok());
    let bo = driver("bo", "own:bo", RICH);
    assert_eq!(
        p.enter(&k, &bo, gate, CAR, 0.0),
        Err(Refusal::Full),
        "the last bay is promised"
    );
}

#[test]
fn backing_out_before_the_barrier_costs_nothing() {
    let mut p = city();
    let (k, d) = (key(&p), anna());
    let gate = on(lane(&p.sites()[0].clone(), Way::In, -4.0));
    p.enter(&k, &d, gate, CAR, 0.0).unwrap();
    assert_eq!(p.free_for(&p.sites()[0], None, ""), 12);
    for _ in 0..400 {
        p.tick(0.1, 1.0, &[]);
    }
    assert!(p.blocks(&k, 0), "closed again");
    assert_eq!(
        p.free_for(&p.sites()[0], None, ""),
        13,
        "and the ticket is void"
    );
}

#[test]
fn a_barrier_never_comes_down_on_anyone() {
    let mut b = Barrier::default();
    b.open_for("own:anna");
    for _ in 0..30 {
        b.step(0.1, false);
    }
    assert!(!b.blocks());
    b.passed("own:anna");
    for _ in 0..600 {
        b.step(0.1, true);
    }
    assert!(b.open >= 1.0, "someone stands under it");
    for _ in 0..12 {
        b.step(0.1, false);
    }
    let half = b.open;
    assert!(half < 1.0, "closing");
    b.step(0.1, true);
    assert!(b.open > half, "goes up again");
}

#[test]
fn a_walker_holds_the_barrier_but_cannot_open_it() {
    let mut p = city();
    let k = key(&p);
    let under = on(lane(&p.sites()[0].clone(), Way::In, 0.0));
    for _ in 0..50 {
        p.tick(0.1, 0.0, &[under]);
    }
    assert!(p.opening(&k, 0) == 0.0);
    drive_in(&mut p, &anna(), 0.0);
    for _ in 0..200 {
        p.tick(0.1, 0.0, &[under]);
    }
    assert!(p.opening(&k, 0) >= 1.0);
}

#[test]
fn following_through_an_open_barrier_starts_a_ticket_too() {
    let mut p = city();
    let k = key(&p);
    drive_in(&mut p, &anna(), 0.0);
    let bo = driver("bo", "own:bo", RICH);
    let events = pass(&mut p, &bo, Way::In, 1.0);
    assert!(matches!(&events[..], [Event::In { site, .. }] if *site == k));
}

#[test]
fn a_car_left_in_the_lane_is_moved_into_a_bay() {
    let mut p = city();
    let d = anna();
    let at = on(lane(&p.sites()[0].clone(), Way::Out, -4.0));
    assert_eq!(p.park(d.car, at, CAR.length, 0.0), None);
    assert!(p.tick(0.1, 119.0, &[]).is_empty(), "two minutes");
    let events = p.tick(0.1, 121.0, &[]);
    let [Event::Move { bay, at, .. }] = &events[..] else {
        panic!("{events:?}");
    };
    let found = p.sites()[0].bay_at(*at, None).map(|b| b.id.clone());
    assert_eq!(found.as_ref(), Some(bay));
    assert!(p.tick(0.1, 500.0, &[]).is_empty(), "once");
}

#[test]
fn decks_above_each_other_need_the_height() {
    let mut p = parking(&[placed("park_garage_multi", [0.0; 3], [1.0, 0.0])]);
    let site = p.sites()[0].clone();
    let top = site.bays.iter().find(|b| b.level == 2).unwrap();
    assert!(site.bay_at(top.at, None).is_none(), "which level?");
    let spot = Spot {
        at: top.at,
        y: Some(top.floor + 0.2),
    };
    assert_eq!(p.park("own:anna", spot, CAR.length, 0.0).unwrap().1, top.id);
    // A car on a deck above the entrance neither holds nor passes its barrier.
    let above = Spot {
        at: lane(&site, Way::In, 0.0),
        y: Some(7.0),
    };
    let from = lane(&site, Way::In, -6.0);
    let to = Spot {
        at: lane(&site, Way::In, 6.0),
        y: Some(7.0),
    };
    assert!(p.drive(&anna(), from, to, CAR.length, 0.0).is_empty());
    p.park("own:bo", above, CAR.length, 0.0);
    assert!(p.tick(0.1, 500.0, &[]).is_empty(), "not in the way either");
}

#[test]
fn occupancy_counts_by_level_kind_and_size() {
    let mut p = city();
    let site = p.sites()[0].clone();
    let count = |p: &Parking, w: Wish| p.occupancy.free(&site, w).count();
    let kind = |k| Wish {
        kind: Some(k),
        ..Wish::default()
    };
    let special = count(&p, kind("behindert"));
    assert!(special >= 1);
    assert_eq!(
        count(
            &p,
            Wish {
                level: Some(3),
                ..Wish::default()
            }
        ),
        0
    );
    let long = Size {
        length: 40.0,
        ..CAR
    };
    assert_eq!(
        count(
            &p,
            Wish {
                size: Some(long),
                ..Wish::default()
            }
        ),
        0
    );
    let id = site
        .bays
        .iter()
        .find(|b| b.kind == "behindert")
        .unwrap()
        .id
        .clone();
    p.occupancy.occupy(&site, &id, "city:1").unwrap();
    assert_eq!(count(&p, kind("behindert")), special - 1);
    assert_eq!(
        p.occupancy.occupy(&site, &id, "city:2"),
        Err(Refusal::BayTaken)
    );
    assert_eq!(
        p.occupancy.occupy(&site, "nope", "city:2"),
        Err(Refusal::UnknownBay)
    );
    let near = p
        .occupancy
        .nearest_free(&site, Wish::default(), site.bays[0].at)
        .unwrap();
    assert_eq!(near.kind, "pkw", "plain bays first");
    assert!(p.occupancy.release("city:1") && !p.occupancy.release("city:1"));
}

#[test]
fn a_drive_in_takes_the_entry_price_without_any_barrier() {
    let mut p = parking(&[json!({
        "modell": "kino/autokino", "x": [1, 0, 0], "z": [0, 0, 1], "o": [0, 0, 0],
        "felder": [{"id": "1", "at": [0, 0], "laenge": 5.5, "breite": 3}],
        "tarif": {"eintritt": 8, "stunde": 0},
    })]);
    let k = key(&p);
    let here = on([0.0, 5.0]);
    let poor = driver("bo", "own:bo", Funds { cash: 7, bank: 0 });
    assert_eq!(
        p.enter(&k, &poor, here, CAR, 0.0),
        Err(Refusal::NotEnoughMoney)
    );
    let d = driver("anna", "own:anna", Funds { cash: 5, bank: 9 });
    let pay = p.enter(&k, &d, here, CAR, 0.0).unwrap();
    assert_eq!((pay.cash, pay.bank), (5, 3), "cash first, then the account");
    assert_eq!(
        p.enter(&k, &d, here, CAR, 1.0),
        Err(Refusal::TooMany),
        "paid once"
    );
    let events = p.drive(&d, here.at, on([0.0, 200.0]), CAR.length, 9_000.0);
    assert!(matches!(&events[..], [Event::Out { pay, .. }] if pay.total() == 0));
}

#[test]
fn a_station_keeps_its_bays_for_its_own_vehicle() {
    let mut p = parking(&[json!({
        "modell": "wachen/feuerwache", "x": [1, 0, 0], "z": [0, 0, 1], "o": [0, 0, 0],
        "felder": [{"id": "1", "at": [0, 0], "laenge": 9, "breite": 4, "fuer": "unit:fire"}],
    })]);
    let site = p.sites()[0].clone();
    assert_eq!(
        p.occupancy.occupy(&site, "1", "own:anna"),
        Err(Refusal::BayReserved)
    );
    assert_eq!(p.occupancy.occupy(&site, "1", "unit:fire_truck"), Ok(()));
    assert_eq!(p.view()[0]["gesamt"], 0, "not for the public");
}

#[test]
fn the_state_survives_a_restart_and_a_moved_site() {
    let mut p = city();
    let d = anna();
    drive_in(&mut p, &d, 0.0);
    let bay = park_in(&mut p, &d, 2, 1.0);
    let lent = driver("bo", "lent:bo", RICH);
    drive_in(&mut p, &lent, 2.0);
    let saved = p.save();
    let mut q = Parking::default();
    q.load(&saved);
    assert_eq!(q.save(), saved, "nothing is lost before the map is known");
    let mut godot = saved.clone();
    godot["scheine"][0]["bezahlt"] = json!(3.0);
    q.load(&godot);
    assert_eq!(
        q.save()["scheine"][0]["bezahlt"],
        3,
        "whole numbers come back as 3.0"
    );
    q.load(&saved);
    let near = placed("park_lot_city", [104.0, 0.0, 52.0], [1.0, 0.0]);
    q.set_sites(site::read(&json!([near]).to_string()));
    assert_eq!(
        q.occupancy.bay_of("own:anna"),
        Some((key(&q).as_str(), bay.as_str()))
    );
    assert_eq!(q.ticket_view("anna", "own:anna", 1.0)["anlage"], key(&q));
    assert_eq!(
        q.ticket_view("bo", "lent:bo", 2.0),
        json!({ "offen": 0 }),
        "borrowed cars go"
    );
    q.set_sites(Vec::new());
    assert_eq!(
        q.save()["scheine"],
        json!([]),
        "a removed site lets everyone go"
    );
}

#[test]
fn towing_ends_the_stay_and_leaves_no_ticket() {
    let mut p = city();
    let d = anna();
    drive_in(&mut p, &d, 0.0);
    park_in(&mut p, &d, 2, 1.0);
    assert_eq!(p.towed(&d, 4.0 * HOUR_S).cash, 2);
    assert_eq!(p.free_for(&p.sites()[0], None, ""), 13);
}

#[test]
fn broken_data_costs_nothing_but_itself() {
    let good = placed("park_lot_city", [0.0; 3], [1.0, 0.0]);
    let list = json!([null, {"modell": ""}, good, good, {"modell": "x", "x": [1]}]);
    assert_eq!(site::read(&list.to_string()).len(), 1);
    assert!(site::read("kaputt").is_empty());
    let mut p = Parking::default();
    p.load(&json!({"scheine": [1, {"auto": "a"}], "offen": {"a": -4, "b": "x"}, "plaetze": [[1]]}));
    assert_eq!(p.save(), json!({"scheine": [], "offen": {}, "plaetze": []}));
}
