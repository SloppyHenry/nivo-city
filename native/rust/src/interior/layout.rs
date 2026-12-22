//! Floor plan generated from a building outline, for models without their own
//! interior. Model local, Godot axes, the entrance faces -z.

/// Box roles; GDScript picks colour and material per role.
pub const FLOOR: i64 = 0;
pub const WALL: i64 = 1;
pub const CEILING: i64 = 2;
pub const GLASS: i64 = 3;
pub const PARTITION: i64 = 4;
pub const LIFT: i64 = 5;

/// Top of the floor slab above the floor's base (like the authored models).
pub const SLAB: f64 = 0.25;
pub const DOOR_WIDTH: f64 = 1.5;
const WALL_T: f64 = 0.2;
const DOOR_HEIGHT: f64 = 2.3;
/// Apartment and room doors along the hallway.
const UNIT_DOOR: f64 = 1.5;
const SILL: f64 = 1.0;
const HEAD: f64 = 2.3;
/// Half width of the lift cabin and its distance to the back wall.
const CAB: f64 = 0.8;
const CORRIDOR: f64 = 1.1;
const ROOM_DEPTH: f64 = 4.5;

#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Block {
    pub min: [f64; 3],
    pub max: [f64; 3],
    pub role: i64,
}

/// Inner outline (x0, z0, x1, z1) and the shape of the building.
#[derive(Clone, Copy, Debug)]
pub struct Plan {
    pub rect: [f64; 4],
    pub door_x: f64,
    pub floors: i64,
    pub height: f64,
}

#[derive(Default, Debug)]
pub struct Floor {
    pub blocks: Vec<Block>,
    /// One light per room (x, y, z).
    pub lights: Vec<[f64; 3]>,
}

impl Plan {
    /// Cabin centre, if the building needs a lift and has room for one.
    pub fn lift(&self) -> Option<[f64; 2]> {
        let [x0, z0, x1, z1] = self.rect;
        let fits = x1 - x0 >= 2.0 * CAB + 0.4 && z1 - z0 >= 2.0 * CAB + 1.0;
        (self.floors > 1 && fits).then_some([(x0 + x1) * 0.5, z1 - WALL_T - CAB])
    }

    /// Where the entrance sits, kept clear of the side walls.
    pub fn door(&self) -> f64 {
        let [x0, _, x1, _] = self.rect;
        let half = DOOR_WIDTH * 0.5 + WALL_T;
        if x1 - x0 <= 2.0 * half {
            return (x0 + x1) * 0.5;
        }
        self.door_x.clamp(x0 + half, x1 - half)
    }

    pub fn floor(&self, index: i64) -> Floor {
        let mut out = Floor::default();
        let base = index.clamp(0, self.floors - 1) as f64 * self.height;
        slabs(self, base, &mut out);
        outer_walls(self, base, index == 0, &mut out);
        if let Some(at) = self.lift() {
            cabin(at, base, self.height, &mut out);
        }
        rooms(self, base, index, &mut out);
        out
    }
}

/// An apartment door off the corridor of an upper floor.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Unit {
    pub nr: i64,
    /// Door centre in the corridor wall (x, z).
    pub pos: [f64; 2],
    /// Direction into the apartment (x, z).
    pub inward: [f64; 2],
    pub width: f64,
    pub depth: f64,
}

impl Plan {
    /// Apartments of floor [index]: the rooms of [`rooms`], numbered left then right.
    pub fn units(&self, index: i64) -> Vec<Unit> {
        let [x0, z0, x1, z1] = self.rect;
        let cx = (x0 + x1) * 0.5;
        let mut out = Vec::new();
        if index <= 0 || index >= self.floors {
            return out;
        }
        if x1 - x0 < 2.0 * (CORRIDOR + 2.5) || z1 - z0 < 4.0 {
            // Too narrow for a corridor: the whole floor is one apartment, its door
            // in front of the lift (or the stairs), facing the street side.
            let back = self.lift().map_or(z1 - 1.0, |l| l[1] - CAB);
            out.push(Unit {
                nr: 1,
                pos: [cx, (back - 0.6).max(z0 + 0.5)],
                inward: [0.0, -1.0],
                width: x1 - x0,
                depth: z1 - z0,
            });
            return out;
        }
        for (wall, outer) in [(cx - CORRIDOR, x0), (cx + CORRIDOR, x1)] {
            let n = (((z1 - z0) / ROOM_DEPTH).floor() as i64).clamp(1, 4);
            let step = (z1 - z0) / n as f64;
            for k in 0..n {
                let a = z0 + step * k as f64;
                out.push(Unit {
                    nr: out.len() as i64 + 1,
                    pos: [wall, a + step * 0.5],
                    inward: [(outer - wall).signum(), 0.0],
                    width: step,
                    depth: (outer - wall).abs(),
                });
            }
        }
        out
    }
}

fn block(out: &mut Floor, min: [f64; 3], max: [f64; 3], role: i64) {
    if max[0] - min[0] > 0.01 && max[2] - min[2] > 0.01 && max[1] - min[1] > 0.01 {
        out.blocks.push(Block { min, max, role });
    }
}

fn slabs(p: &Plan, base: f64, out: &mut Floor) {
    let [x0, z0, x1, z1] = p.rect;
    block(out, [x0, base, z0], [x1, base + SLAB, z1], FLOOR);
    let top = base + p.height;
    block(out, [x0, top - 0.1, z0], [x1, top, z1], CEILING);
}

/// A wall from `a` to `b` (xz box) with a window band.
fn window_wall(out: &mut Floor, a: [f64; 2], b: [f64; 2], base: f64, height: f64) {
    let (floor, top) = (base + SLAB, base + height - 0.1);
    let sill = floor + SILL;
    let head = (floor + HEAD).min(top);
    block(out, [a[0], floor, a[1]], [b[0], sill, b[1]], WALL);
    block(out, [a[0], sill, a[1]], [b[0], head, b[1]], GLASS);
    block(out, [a[0], head, a[1]], [b[0], top, b[1]], WALL);
}

fn outer_walls(p: &Plan, base: f64, ground: bool, out: &mut Floor) {
    let [x0, z0, x1, z1] = p.rect;
    let h = p.height;
    window_wall(out, [x0, z1 - WALL_T], [x1, z1], base, h);
    window_wall(out, [x0, z0], [x0 + WALL_T, z1], base, h);
    window_wall(out, [x1 - WALL_T, z0], [x1, z1], base, h);
    if !ground {
        window_wall(out, [x0, z0], [x1, z0 + WALL_T], base, h);
        return;
    }
    let half = DOOR_WIDTH * 0.5;
    let door = p.door();
    window_wall(out, [x0, z0], [door - half, z0 + WALL_T], base, h);
    window_wall(out, [door + half, z0], [x1, z0 + WALL_T], base, h);
    let lintel = base + SLAB + DOOR_HEIGHT;
    let top = base + h - 0.1;
    block(
        out,
        [door - half, lintel, z0],
        [door + half, top, z0 + WALL_T],
        WALL,
    );
}

/// Three walls around the cabin; the open side faces the entrance.
fn cabin(at: [f64; 2], base: f64, height: f64, out: &mut Floor) {
    let [x, z] = at;
    let (y0, y1) = (base + SLAB, base + height - 0.1);
    let t = 0.08;
    block(
        out,
        [x - CAB, y0, z + CAB - t],
        [x + CAB, y1, z + CAB],
        LIFT,
    );
    block(
        out,
        [x - CAB, y0, z - CAB],
        [x - CAB + t, y1, z + CAB],
        LIFT,
    );
    block(
        out,
        [x + CAB - t, y0, z - CAB],
        [x + CAB, y1, z + CAB],
        LIFT,
    );
}

fn light(p: &Plan, base: f64, x: f64, z: f64) -> [f64; 3] {
    [x, base + p.height - 0.5, z]
}

/// Upper floors of wide buildings: a corridor with rooms on both sides.
fn rooms(p: &Plan, base: f64, index: i64, out: &mut Floor) {
    let [x0, z0, x1, z1] = p.rect;
    let (cx, cz) = ((x0 + x1) * 0.5, (z0 + z1) * 0.5);
    out.lights.push(light(p, base, cx, cz));
    if index == 0 || x1 - x0 < 2.0 * (CORRIDOR + 2.5) || z1 - z0 < 4.0 {
        return;
    }
    for (wall, outer) in [(cx - CORRIDOR, x0), (cx + CORRIDOR, x1)] {
        let n = (((z1 - z0) / ROOM_DEPTH).floor() as i64).clamp(1, 4);
        let step = (z1 - z0) / n as f64;
        for k in 0..n {
            let (a, b) = (z0 + step * k as f64, z0 + step * (k + 1) as f64);
            partition(p, base, wall, [a, b], out);
            if k > 0 {
                let (l, r) = (wall.min(outer), wall.max(outer));
                let y1 = base + p.height - 0.1;
                block(
                    out,
                    [l, base + SLAB, a - 0.05],
                    [r, y1, a + 0.05],
                    PARTITION,
                );
            }
            if out.lights.len() < 9 {
                out.lights
                    .push(light(p, base, (wall + outer) * 0.5, (a + b) * 0.5));
            }
        }
    }
}

/// Corridor wall of one room with a doorway in its middle.
fn partition(p: &Plan, base: f64, x: f64, z: [f64; 2], out: &mut Floor) {
    let mid = (z[0] + z[1]) * 0.5;
    let half = UNIT_DOOR * 0.5;
    let (y0, y1) = (base + SLAB, base + p.height - 0.1);
    for (a, b) in [(z[0], mid - half), (mid + half, z[1])] {
        block(out, [x - 0.05, y0, a], [x + 0.05, y1, b], PARTITION);
    }
    let lintel = y0 + DOOR_HEIGHT;
    block(
        out,
        [x - 0.05, lintel, mid - half],
        [x + 0.05, y1, mid + half],
        PARTITION,
    );
}

#[cfg(test)]
mod tests {
    use super::*;

    fn tower() -> Plan {
        Plan {
            rect: [-14.0, -14.0, 14.0, 14.0],
            door_x: 0.0,
            floors: 50,
            height: 3.2,
        }
    }

    /// A point at hip height is free of everything but the floor and ceiling.
    fn free(f: &Floor, x: f64, z: f64, y: f64) -> bool {
        !f.blocks.iter().any(|b| {
            x > b.min[0]
                && x < b.max[0]
                && y > b.min[1]
                && y < b.max[1]
                && z > b.min[2]
                && z < b.max[2]
        })
    }

    #[test]
    fn entrance_is_open_and_path_reaches_the_lift() {
        for rect in [[-14.0, -14.0, 14.0, 14.0], [-4.5, -2.0, 4.5, 2.0]] {
            let p = Plan { rect, ..tower() };
            let f = p.floor(0);
            let lift = p.lift().expect("lift");
            let mut z = rect[1] - 0.2;
            while z < lift[1] {
                assert!(free(&f, 0.0, z, 0.8), "blocked at z {z} in {rect:?}");
                z += 0.1;
            }
        }
    }

    #[test]
    fn corridor_leads_from_the_lift_into_rooms() {
        let p = tower();
        let f = p.floor(7);
        let y = 7.0 * 3.2 + 0.8;
        assert!(free(&f, 0.0, 0.0, y));
        assert!(!free(&f, CORRIDOR, -12.0, y), "partition stands");
        assert!(free(&f, CORRIDOR, -14.0 + 28.0 / 8.0, y), "doorway open");
        assert!(f.lights.len() > 1);
    }

    #[test]
    fn units_sit_in_the_corridor_doorways() {
        let p = tower();
        let units = p.units(3);
        assert_eq!(units.len(), 8);
        assert!(p.units(0).is_empty());
        let narrow = Plan {
            rect: [-3.0, -4.0, 3.0, 4.0],
            ..tower()
        };
        assert_eq!(narrow.units(2).len(), 1);
        let f = p.floor(3);
        let y = 3.0 * 3.2 + 1.0;
        for u in &units {
            assert!(free(&f, u.pos[0], u.pos[1], y), "doorway {u:?}");
            assert!(free(&f, u.pos[0] + u.inward[0] * 2.0, u.pos[1], y));
        }
    }

    #[test]
    fn single_storey_has_no_lift_and_door_stays_inside() {
        let p = Plan {
            rect: [-1.5, -3.0, 1.5, 3.0],
            door_x: 5.0,
            floors: 1,
            height: 3.2,
        };
        assert_eq!(p.lift(), None);
        assert!(p.door() + DOOR_WIDTH * 0.5 <= 1.5);
    }
}
