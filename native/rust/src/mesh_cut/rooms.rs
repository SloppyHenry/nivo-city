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

/// Edge of the squares the triangles are sorted into (m).
const SQUARE: f32 = 16.0;

/// The triangles of a ground by the squares of a grid, so that a room looks only at those near it.
struct Squares {
    from: [f32; 2],
    wide: usize,
    deep: usize,
    lists: Vec<Vec<usize>>,
}

impl Squares {
    fn new(boxes: &[[f32; 4]]) -> Self {
        let corners = boxes.iter().flat_map(|b| [[b[0], b[1]], [b[2], b[3]]]);
        let all = bounds(corners);
        let count = |from: f32, to: f32| ((to - from) / SQUARE) as usize + 1;
        let (wide, deep) = (count(all[0], all[2]), count(all[1], all[3]));
        let mut out = Self {
            from: [all[0], all[1]],
            wide,
            deep,
            lists: vec![Vec::new(); wide * deep],
        };
        for (t, b) in boxes.iter().enumerate() {
            for i in out.below(b) {
                out.lists[i].push(t);
            }
        }
        out
    }

    /// Numbers of the squares that `b` covers.
    fn below(&self, b: &[f32; 4]) -> Vec<usize> {
        let at = |v: f32, axis: usize, n: usize| {
            (((v - self.from[axis]) / SQUARE).max(0.0) as usize).min(n - 1)
        };
        let xs = at(b[0], 0, self.wide)..=at(b[2], 0, self.wide);
        let zs = at(b[1], 1, self.deep)..=at(b[3], 1, self.deep);
        zs.flat_map(|z| xs.clone().map(move |x| (x, z)))
            .map(|(x, z)| z * self.wide + x)
            .collect()
    }
}

/// Per triangle of `ground` the rooms to take out of it; None if the terrain reaches into none.
fn reached<'a>(ground: &Soup, rooms: &'a [Room]) -> Option<Vec<Vec<&'a Room>>> {
    let triangles: Vec<[Corner; 3]> = ground.triangles().collect();
    let flat = |t: &[Corner; 3]| bounds(t.iter().map(|c| [c.p[0], c.p[2]]));
    let boxes: Vec<[f32; 4]> = triangles.iter().map(flat).collect();
    if boxes.is_empty() {
        return None;
    }
    let squares = Squares::new(&boxes);
    let mut out = vec![Vec::new(); boxes.len()];
    let mut any = false;
    for room in rooms {
        let limits = bounds(room.outline.iter().copied());
        let squares_here = squares.below(&limits).into_iter();
        let mut near: Vec<usize> = (squares_here.flat_map(|i| &squares.lists[i]))
            .copied()
            .filter(|&t| meet(&boxes[t], &limits))
            .collect();
        if near.iter().any(|&t| room.holds(&triangles[t])) {
            near.sort_unstable();
            near.dedup();
            near.into_iter().for_each(|t| out[t].push(room));
            any = true;
        }
    }
    any.then_some(out)
}

/// Takes the rooms the terrain reaches into out of `ground`; false if there are none.
/// Corners are only added, so other triangles on the same corners stay valid.
pub fn open(ground: &mut Soup, rooms: &[Room]) -> bool {
    let Some(holes) = reached(ground, rooms) else {
        return false;
    };
    let old = std::mem::take(&mut ground.index);
    for (t, here) in old.as_chunks::<3>().0.iter().zip(&holes) {
        let mut left = Soup {
            corners: t.map(|i| ground.corners[i as usize]).to_vec(),
            index: vec![0, 1, 2],
        };
        here.iter().for_each(|r| left.cut(&r.outline));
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
    fn a_whole_street_of_houses_is_opened() {
        let mut s = slope();
        s.corners.iter_mut().for_each(|c| {
            c.p[0] *= 10.0;
            c.p[2] *= 10.0;
        });
        let at = |i: usize| (4.0 + 9.0 * (i % 20) as f32, 4.0 + 9.0 * (i / 20) as f32);
        let rooms: Vec<Room> = (0..400)
            .map(|i| {
                let (x, z) = at(i);
                let outline = [[x, z], [x + 5.0, z], [x + 5.0, z + 5.0], [x, z + 5.0]];
                Room {
                    outline,
                    floor: 0.0,
                }
            })
            .collect();
        assert!(open(&mut s, &rooms));
        for (x, z) in (0..400).map(at) {
            assert!(!over(&s, x + 2.5, z + 2.5), "room at {x} {z}");
            assert!(over(&s, x + 7.0, z + 2.5), "beside {x} {z}");
        }
    }

    #[test]
    fn corners_keep_their_numbers() {
        let mut s = slope();
        open(&mut s, &[room(2.0, 0.25)]);
        assert_eq!(s.corners[..4], slope().corners[..]);
    }
}
