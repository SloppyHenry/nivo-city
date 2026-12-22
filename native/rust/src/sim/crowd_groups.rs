//! Who walks with whom, and in which formation: side by side on an open
//! sidewalk, one behind the other where it is busy or someone comes the other way,
//! companions on the side away from the leader's dog.

use super::crowd::Crowd;

/// Chance that a person joins the person before them (half as likely to join a pair, so
/// groups of three stay the exception), and the largest group.
pub const FOLLOW_CHANCE: f64 = 0.3;
pub const MAX_GROUP: usize = 3;
/// Side by side: gap to the leader (m); in a row: gap between people (m).
pub const ABREAST: f32 = 0.9;
pub const IN_ROW: f32 = 1.0;
/// How fast companions change places (m/s).
const SHIFT_RATE: f32 = 0.8;

/// Leader index per person (-1 = leads themselves); one random number per person after
/// the first while the current group still has room.
pub fn plan(c: &mut Crowd, count: usize) -> Vec<i32> {
    let mut out = Vec::with_capacity(count);
    let (mut leader, mut members) = (0usize, 1usize);
    for i in 0..count {
        if i > 0 && members < MAX_GROUP && c.rng.randf() < FOLLOW_CHANCE / members as f64 {
            out.push(leader as i32);
            members += 1;
        } else {
            out.push(-1);
            leader = i;
            members = 1;
        }
    }
    out
}

/// Plans the groups and lets the companions follow; returns the plan.
pub fn form(c: &mut Crowd, count: usize) -> Vec<i32> {
    let plan = plan(c, count.min(c.walkers.len()));
    let mut slots = vec![0u8; plan.len()];
    for (i, &l) in plan.iter().enumerate() {
        if l < 0 {
            continue;
        }
        let l = l as usize;
        slots[l] += 1;
        slots[i] = slots[l];
        c.walkers[i].soc.slot = slots[i];
        let off = place(slots[i], 0.0, c.walkers[l].dog.is_some());
        c.follow(i, l, off);
    }
    plan
}

/// Offset (right, ahead) of companion `slot`; `row` 0 side by side, 1 in a row.
pub fn place(slot: u8, row: f32, dog: bool) -> [f32; 2] {
    // The dog walks on the leader's right: then both companions go left.
    let abreast = match (slot, dog) {
        (1, false) => [ABREAST, 0.0],
        (1, true) | (2, false) => [-ABREAST, 0.0],
        _ => [-ABREAST * 0.5, -IN_ROW],
    };
    let row_at = [0.0, -IN_ROW * slot as f32];
    [
        abreast[0] + (row_at[0] - abreast[0]) * row,
        abreast[1] + (row_at[1] - abreast[1]) * row,
    ]
}

/// Below this sideways room (m) a group starts to fall into a row, fully at
/// `NARROW - NARROW_SPAN`; a parked car this close (m) to the leader does it at once.
const NARROW: f32 = 0.85;
const NARROW_SPAN: f32 = 0.35;
const CAR_NEAR: f32 = 3.0;

/// Moves companions toward the formation that fits: in a row when busy or while the
/// leader makes room for someone.
pub fn shape(c: &mut Crowd, dt: f32, run: &[bool]) {
    for (i, &go) in run.iter().enumerate().take(c.walkers.len()) {
        let Some((l, off)) = c.walkers[i].follow else {
            continue;
        };
        if !go {
            continue;
        }
        let lead = &c.walkers[l];
        // Narrow sidewalk or a parked car alongside: one behind the other.
        let room = c.way.side_room(lead.current, lead.target);
        let narrow = ((NARROW - room) / NARROW_SPAN).clamp(0.0, 1.0);
        let car = c.cars.within(lead.pos, CAR_NEAR).next().is_some();
        let row = lead
            .soc
            .busy
            .max(lead.soc.side.abs() / room.max(0.1))
            .max(narrow)
            .max(if car { 1.0 } else { 0.0 })
            .clamp(0.0, 1.0);
        let slot = c.walkers[i].soc.slot;
        let chatting = lead.stop.as_ref().is_some_and(|s| {
            s.kind == super::crowd_chat::Kind::Chat && s.phase != super::crowd_chat::Phase::Back
        });
        // Chatting: beside the leader and a little back, a half circle toward the others.
        let goal = if chatting {
            [if slot == 1 { 0.6 } else { -0.6 }, -0.45]
        } else {
            place(slot, row, lead.dog.is_some())
        };
        let step = SHIFT_RATE * dt;
        let next = [toward(off[0], goal[0], step), toward(off[1], goal[1], step)];
        c.walkers[i].follow = Some((l, next));
    }
}

fn toward(from: f32, to: f32, step: f32) -> f32 {
    if (to - from).abs() <= step {
        to
    } else {
        from + (to - from).signum() * step
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn companions_avoid_the_dog_side() {
        assert!(place(1, 0.0, false)[0] > 0.0);
        assert!(place(1, 0.0, true)[0] < 0.0);
        assert!(place(2, 0.0, true)[0] < 0.0);
    }

    #[test]
    fn in_a_row_they_walk_behind() {
        assert_eq!(place(1, 1.0, false), [0.0, -IN_ROW]);
        assert_eq!(place(2, 1.0, true), [0.0, -2.0 * IN_ROW]);
    }
}
