//! Rooms on a slope: a house stands on the lowest point of its ground, so uphill the terrain
//! would rise through the floor. It is taken out of every room it reaches into.

use super::soup::{Corner, Soup, bounds, inside};

/// Terrain this far below a floor (m) already leaves the room: far stages rise a little.
const CLEAR: f32 = 0.06;

/// Floor of one room: outline in xz and height.
pub struct Room {
    pub outline: [[f32; 2]; 4],
    pub floor: f32,
}

impl Room {
    fn holds(&self, tri: &[Corner; 3]) -> bool {
        let high = self.floor - CLEAR;
        tri.iter().any(|c| c.p[1] > high)
            && inside(tri, &self.outline).iter().any(|c| c.p[1] > high)
    }
}

fn meet(a: &[f32; 4], b: &[f32; 4]) -> bool {
    a[0] < b[2] && a[2] > b[0] && a[1] < b[3] && a[3] > b[1]
}

/// Takes the rooms the terrain reaches into out of `ground`; false if there are none.
/// Corners are only added, so other triangles on the same corners stay valid.
pub fn open(ground: &mut Soup, rooms: &[Room]) -> bool {
    let limits = |r: &Room| bounds(r.outline.iter().copied());
    let boxes: Vec<[f32; 4]> = (ground.triangles())
        .map(|t| bounds(t.iter().map(|c| [c.p[0], c.p[2]])))
        .collect();
    let hit: Vec<(&Room, [f32; 4])> = (rooms.iter().map(|r| (r, limits(r))))
        .filter(|(r, l)| {
            let mut near = ground.triangles().zip(&boxes).filter(|(_, b)| meet(b, l));
            near.any(|(t, _)| r.holds(&t))
        })
        .collect();
    if hit.is_empty() {
        return false;
    }
    let old = std::mem::take(&mut ground.index);
    for (t, b) in old.as_chunks::<3>().0.iter().zip(&boxes) {
        let mut left = Soup {
            corners: t.map(|i| ground.corners[i as usize]).to_vec(),
            index: vec![0, 1, 2],
        };
        let near = hit.iter().filter(|(_, l)| meet(b, l));
        near.for_each(|(r, _)| left.cut(&r.outline));
        if left.index == [0, 1, 2] {
            ground.index.extend(t);
            continue;
        }
        let first = ground.corners.len() as i32;
        ground.index.extend(left.index.iter().map(|i| first + i));
        ground.corners.extend(left.corners);
    }
    true
}

#[cfg(test)]
mod tests {
    use super::*;

    /// Ground of 20 × 20 m that rises 0.1 m per m in x.
    fn slope() -> Soup {
        let at = |x: f32, z: f32| Corner {
            p: [x, 0.1 * x, z],
            ..Default::default()
        };
        Soup {
            corners: vec![at(0.0, 0.0), at(20.0, 0.0), at(0.0, 20.0), at(20.0, 20.0)],
            index: vec![0, 1, 2, 1, 3, 2],
        }
    }

    fn room(x: f32, floor: f32) -> Room {
        let (a, b) = (x, x + 5.0);
        Room {
            outline: [[a, 5.0], [b, 5.0], [b, 10.0], [a, 10.0]],
            floor,
        }
    }

    fn over(s: &Soup, x: f32, z: f32) -> bool {
        s.triangles().any(|t| {
            let e = 0.01;
            let dot = [
                [x - e, z - e],
                [x + e, z - e],
                [x + e, z + e],
                [x - e, z + e],
            ];
            inside(&t, &dot).len() > 2
        })
    }

    #[test]
    fn only_rooms_below_the_ground_are_opened() {
        let mut s = slope();
        assert!(open(&mut s, &[room(2.0, 0.25), room(12.0, 2.0)]));
        assert!(!over(&s, 4.0, 7.0), "the ground was above this floor");
        assert!(over(&s, 14.0, 7.0), "the ground stays below this one");
        assert!(
            over(&s, 1.9, 7.0) && over(&s, 7.1, 7.0),
            "outside the walls"
        );
    }

    #[test]
    fn ground_below_every_floor_stays_as_it_is() {
        let mut s = slope();
        assert!(!open(&mut s, &[room(2.0, 0.8), room(30.0, 0.0)]));
        assert_eq!(s.index, slope().index);
    }

    #[test]
    fn corners_keep_their_numbers() {
        let mut s = slope();
        open(&mut s, &[room(2.0, 0.25)]);
        assert_eq!(s.corners[..4], slope().corners[..]);
    }
}
