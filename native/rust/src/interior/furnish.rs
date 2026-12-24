//! Furniture for empty shop and pub rooms: counter, shelves, tables.

/// A piece of furniture: model name, centre (x, z), quarter turns and size (x, z).
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Piece {
    pub part: &'static str,
    pub x: f64,
    pub z: f64,
    pub turns: i64,
    pub size: [f64; 2],
    pub height: f64,
}

const COUNTER: (&str, [f64; 2], f64) = ("tisch", [1.6, 0.9], 0.8);
const SHELF: (&str, [f64; 2], f64) = ("schrank", [1.2, 0.64], 2.15);
const TABLE: (&str, [f64; 2], f64) = ("tisch", [1.6, 0.9], 0.8);
const CHAIR: (&str, [f64; 2], f64) = ("stuhl", [0.4, 0.4], 1.0);
/// Free width to each side of the entrance and of the way to the hallway.
const LANE: f64 = 0.7;
const GAP: f64 = 0.05;

struct Room {
    rect: [f64; 4],
    door_x: f64,
    pieces: Vec<Piece>,
}

impl Room {
    /// Places a piece unless it leaves the room, blocks the way or another piece.
    fn put(&mut self, kind: (&'static str, [f64; 2], f64), at: [f64; 2], turns: i64) {
        let size = if turns % 2 == 1 {
            [kind.1[1], kind.1[0]]
        } else {
            kind.1
        };
        let p = Piece {
            part: kind.0,
            x: at[0],
            z: at[1],
            turns,
            size,
            height: kind.2,
        };
        let [x0, z0, x1, z1] = self.rect;
        let (hx, hz) = (size[0] * 0.5, size[1] * 0.5);
        let inside = p.x - hx >= x0 && p.x + hx <= x1 && p.z - hz >= z0 && p.z + hz <= z1;
        let clear = (p.x - self.door_x).abs() >= hx + LANE;
        let free = self.pieces.iter().all(|o| {
            (p.x - o.x).abs() >= hx + o.size[0] * 0.5 || (p.z - o.z).abs() >= hz + o.size[1] * 0.5
        });
        if inside && clear && free {
            self.pieces.push(p);
        }
    }
}

/// Furniture in `rect` (x0, z0, x1, z1). The counter goes to the side away from
/// the entrance; `pub_room` adds tables, otherwise more shelves.
pub fn furnish(rect: [f64; 4], door_x: f64, pub_room: bool) -> Vec<Piece> {
    let mut room = Room {
        rect,
        door_x,
        pieces: Vec::new(),
    };
    let [x0, z0, x1, z1] = rect;
    let (cx, cz) = ((x0 + x1) * 0.5, (z0 + z1) * 0.5);
    // Side wall away from the door; `s` points from that wall into the room.
    let (wall, s) = if door_x >= cx { (x0, 1.0) } else { (x1, -1.0) };
    for dz in [-0.65, 0.65] {
        room.put(SHELF, [wall + s * (0.32 + GAP), cz + dz], 1);
    }
    room.put(COUNTER, [wall + s * 1.6, cz], 1);
    if pub_room {
        tables(&mut room, if s > 0.0 { x1 } else { x0 }, s);
    } else {
        for dx in [1.0, 2.3, 3.6] {
            let x = wall + s * (dx + 0.6);
            // The way to the hallway is in the middle of the back wall.
            if (x - cx).abs() >= SHELF.1[0] * 0.5 + LANE {
                room.put(SHELF, [x, z1 - 0.32 - GAP], 0);
            }
        }
    }
    room.pieces
}

/// Tables with two chairs, looking at them (0 turns: to -z), along the other side wall and in
/// the middle.
fn tables(room: &mut Room, wall: f64, s: f64) {
    let [x0, z0, x1, z1] = room.rect;
    let mut z = z0 + 0.9;
    while z < z1 - 0.4 {
        for x in [wall - s * 0.55, (x0 + x1) * 0.5] {
            let before = room.pieces.len();
            room.put(TABLE, [x, z], 1);
            if room.pieces.len() > before {
                room.put(CHAIR, [x, z - 1.05], 2);
                room.put(CHAIR, [x, z + 1.05], 0);
            }
        }
        z += 2.6;
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn keeps_the_way_in_free_and_pieces_apart() {
        for (rect, door) in [
            ([-2.5, -4.4, 2.5, -1.1], 1.5),
            ([-4.5, -2.0, 4.5, 2.75], -2.8),
        ] {
            for pub_room in [false, true] {
                let pieces = furnish(rect, door, pub_room);
                assert!(!pieces.is_empty());
                for (i, p) in pieces.iter().enumerate() {
                    assert!((p.x - door).abs() >= p.size[0] * 0.5 + LANE);
                    assert!(p.x - p.size[0] * 0.5 >= rect[0] && p.x + p.size[0] * 0.5 <= rect[2]);
                    for o in &pieces[i + 1..] {
                        let apart = (p.x - o.x).abs() >= (p.size[0] + o.size[0]) * 0.5
                            || (p.z - o.z).abs() >= (p.size[1] + o.size[1]) * 0.5;
                        assert!(apart, "{p:?} overlaps {o:?}");
                    }
                }
            }
        }
    }

    #[test]
    fn keeps_the_way_to_the_hallway_free() {
        for (rect, door) in [
            ([-3.0, -4.875, 3.0, -1.625], 2.0),
            ([-3.0, -3.625, 3.0, -1.625], 2.0),
            ([-6.0, -4.0, 6.0, 4.0], 2.0),
        ] {
            for p in furnish(rect, door, false) {
                let beside = p.x.abs() >= p.size[0] * 0.5 + LANE;
                assert!(
                    beside || p.z + p.size[1] * 0.5 < rect[3] - 2.0 * LANE,
                    "{p:?}"
                );
            }
        }
    }

    #[test]
    fn tiny_room_stays_empty() {
        assert!(furnish([-0.5, -0.5, 0.5, 0.5], 0.0, true).is_empty());
    }
}
