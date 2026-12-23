use super::{Kind, Room, Rooms};

fn garage() -> Room {
    let deg = 79.0_f64.to_radians();
    Room::rect(
        [-271.4, -35.3],
        deg,
        [26.0, 14.0],
        [-8.0, -0.5],
        (Kind::Garage, 1),
    )
}

fn tunnel(x: f64, z: f64, top: f64) -> Room {
    let y = [top - 5.8, top];
    Room::rect([x, z], 0.0, [30.0, 5.0], y, (Kind::MetroTunnel, 4))
}

#[test]
fn a_tunnel_through_a_garage_is_found_and_goes_below_it() {
    let list = Rooms {
        all: vec![garage()],
    };
    let new = tunnel(-271.4, -35.3, -1.1);
    assert_eq!(list.in_the_way(&new, |_| false).count(), 1);
    let top = list.free_top(&new, -40.0).expect("place below");
    assert!((top + 9.0).abs() < 1e-9, "{top}");
    assert!(list.free_top(&new, -12.0).is_none());
}

#[test]
fn one_meter_of_earth_stays_between_rooms() {
    let list = Rooms {
        all: vec![tunnel(0.0, 0.0, -1.0)],
    };
    for (z, hits) in [(10.9, 1), (11.1, 0)] {
        let new = tunnel(0.0, z, -1.0);
        assert_eq!(list.in_the_way(&new, |_| false).count(), hits, "{z}");
    }
    assert_eq!(
        list.in_the_way(&tunnel(0.0, 0.0, -7.7), |_| false).count(),
        1
    );
    assert_eq!(
        list.in_the_way(&tunnel(0.0, 0.0, -7.9), |_| false).count(),
        0
    );
}

#[test]
fn a_room_inside_another_or_across_it_is_in_the_way() {
    let list = Rooms {
        all: vec![garage()],
    };
    let small = |h: f64, half: [f64; 2]| {
        let y = [-5.0, -3.0];
        Room::rect([-271.4, -35.3], h, half, y, (Kind::Cellar, 9))
    };
    assert_eq!(
        list.in_the_way(&small(0.0, [1.0, 1.0]), |_| false).count(),
        1
    );
    assert_eq!(
        list.in_the_way(&small(0.4, [90.0, 1.0]), |_| false).count(),
        1
    );
    let own = list.in_the_way(&garage(), |r| r.owner == 1).count();
    assert_eq!(own, 0);
}
