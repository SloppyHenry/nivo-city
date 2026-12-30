//! Doorsteps: in front of every ordinary building and home a spot where people linger a
//! moment, waiting for someone, chatting in pairs, looking down the street. So the
//! sidewalk in front of a facade is alive without people having to walk up and down.
//! The spot comes from the building's front (the middle of its street facade, handed in
//! by `CityPlaces`); buildings whose front is not at a sidewalk get none.

use super::crowd::{Crowd, Graph};
use super::crowd_near::NodeGrid;
use super::crowd_places::{Kind, Place, Pose};

/// Doorsteps further than this (m) from the sidewalk are left out.
const REACH: f32 = 6.0;
/// The spot lies this far (m) in front of the facade.
const OUT: f32 = 0.9;
/// Half the distance (m) between two people chatting.
const PAIR: f32 = 0.45;

/// Doorstep of a building at `centre` whose street facade lies at `centre + front`.
pub fn make(centre: [f32; 2], front: [f32; 2], near: &NodeGrid, graph: &Graph) -> Option<Place> {
    let l = (front[0] * front[0] + front[1] * front[1]).sqrt();
    if l < 0.5 {
        return None;
    }
    let f = [front[0] / l, front[1] / l];
    let spot = [
        centre[0] + front[0] + f[0] * OUT,
        centre[1] + front[1] + f[1] * OUT,
    ];
    let d = |n: &[f32; 2]| (n[0] - spot[0]).powi(2) + (n[1] - spot[1]).powi(2);
    let node = near.nearest(spot)?;
    if d(&graph.nodes[node]) > REACH * REACH {
        return None;
    }
    Some(Place {
        kind: Kind::Doorstep,
        spot,
        face: f,
        users: 0,
        node: node as i32,
        line: Vec::new(),
        hang: 0,
        queue: Vec::new(),
    })
}

/// Person `i` just booked doorstep `k` at standing spot `slot`: the two spots lie side
/// by side; alone they look down the street, as a pair at each other and chat.
pub fn arrange(c: &mut Crowd, i: usize, k: usize, slot: u8) {
    let p = &c.places.list[k];
    let s = [p.face[1], -p.face[0]];
    let sign = if slot == 0 { -1.0 } else { 1.0 };
    let spot = [
        p.spot[0] + s[0] * PAIR * sign,
        p.spot[1] + s[1] * PAIR * sign,
    ];
    let (face, users) = (p.face, p.users);
    let partner = (users > 1)
        .then(|| {
            (0..c.walkers.len())
                .find(|&j| j != i && c.walkers[j].visit.as_ref().is_some_and(|v| v.place == k))
        })
        .flatten();
    let to_partner = [-s[0] * sign, -s[1] * sign];
    if let Some(v) = c.walkers[i].visit.as_mut() {
        v.spot = spot;
        (v.pose, v.face) = match partner {
            Some(_) => (Pose::Talk, to_partner),
            None => (Pose::Stand, face),
        };
    }
    if let Some(v) = partner.and_then(|j| c.walkers[j].visit.as_mut()) {
        v.pose = Pose::Talk;
        v.face = [-to_partner[0], -to_partner[1]];
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn walk() -> Graph {
        Graph {
            nodes: vec![[0.0, 0.0], [10.0, 0.0]],
            neighbors: vec![vec![1], vec![0]],
            ..Default::default()
        }
    }

    fn at(centre: [f32; 2], front: [f32; 2]) -> Option<Place> {
        let g = walk();
        make(centre, front, &NodeGrid::new(&g.nodes), &g)
    }

    #[test]
    fn doorstep_lies_in_front_of_the_facade() {
        // Building centre 8 m behind the sidewalk, facade 5 m towards it.
        let p = at([5.0, 8.0], [0.0, -5.0]).unwrap();
        assert!((p.spot[0] - 5.0).abs() < 1e-4 && (p.spot[1] - 2.1).abs() < 1e-4);
        assert_eq!(p.face, [0.0, -1.0]);
        assert_eq!(p.kind, Kind::Doorstep);
    }

    #[test]
    fn no_doorstep_away_from_the_sidewalk() {
        assert!(at([5.0, 30.0], [0.0, -5.0]).is_none());
        assert!(at([5.0, 3.0], [0.0, 0.0]).is_none());
    }
}
