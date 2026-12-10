//! Front wheel steering angle of an AI car from the path ahead (display only, the
//! car itself follows the lane exactly). Bicycle model: angle = atan(wheelbase × curvature),
//! curvature from the heading change over a short look-ahead along the route.

use super::lanes::LaneNet;

/// Distance ahead along the route at which the heading is compared (m).
pub const LOOK_AHEAD: f64 = 3.0;
/// Wheelbase of an average AI car (m, like `VehicleModels.Model.radstand_m`).
pub const WHEELBASE: f64 = 2.6;
/// Largest wheel turn (rad, like `CarPhysics.MAX_STEER`).
pub const MAX_STEER: f64 = 0.6;

/// Steering angle on `piece` at arc length `s`, continuing on `next` (-1 = none) past the
/// piece end. Same sign as the yaw (`atan2(x, z)`): positive turns the wheels to the left.
pub fn steer_angle(net: &LaneNet, piece: i32, next: i32, s: f64) -> f32 {
    if piece < 0 {
        return 0.0;
    }
    let p = piece as usize;
    let now = net.heading_at(p, s);
    let ahead = s + LOOK_AHEAD;
    let len = net.pieces[p].length as f64;
    let then = if ahead <= len || next < 0 {
        net.heading_at(p, ahead.min(len))
    } else {
        let n = next as usize;
        net.heading_at(n, (ahead - len).min(net.pieces[n].length as f64))
    };
    let (a, b) = (
        [now[0] as f64, now[1] as f64],
        [then[0] as f64, then[1] as f64],
    );
    let turn = libm::atan2(a[1] * b[0] - a[0] * b[1], a[0] * b[0] + a[1] * b[1]);
    let angle = libm::atan(WHEELBASE * turn / LOOK_AHEAD);
    angle.clamp(-MAX_STEER, MAX_STEER) as f32
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::sim::lanes::{Kind, Piece};

    fn net(points: Vec<[f32; 3]>) -> LaneNet {
        let mut n = LaneNet::default();
        n.pieces.push(Piece::new(Kind::Lane, points, 10.0));
        n
    }

    #[test]
    fn straight_road_keeps_wheels_straight() {
        let n = net(vec![[0.0, 0.0, 0.0], [0.0, 0.0, 50.0]]);
        assert_eq!(steer_angle(&n, 0, -1, 10.0), 0.0);
    }

    #[test]
    fn left_bend_turns_wheels_left() {
        // Heading +z, then towards +x: yaw atan2(x, z) grows, so left in yaw sign.
        let n = net(vec![[0.0, 0.0, 0.0], [0.0, 0.0, 10.0], [5.0, 0.0, 15.0]]);
        let a = steer_angle(&n, 0, -1, 9.0);
        assert!(a > 0.1 && a <= MAX_STEER as f32, "{a}");
    }

    #[test]
    fn right_bend_turns_wheels_right_and_is_capped() {
        let n = net(vec![[0.0, 0.0, 0.0], [0.0, 0.0, 10.0], [-10.0, 0.0, 10.0]]);
        assert_eq!(steer_angle(&n, 0, -1, 9.5), -MAX_STEER as f32);
    }
}
