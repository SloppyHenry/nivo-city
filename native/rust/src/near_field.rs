//! Which stacks of houses need their near stage: everything around the camera, with room ahead
//! for building it in time and hysteresis for dropping it (`src/world/city/near_stages.gd`).

use std::collections::HashMap;

use godot::prelude::*;

/// The near stage is built this far (m) before it shows …
const AHEAD: f32 = 110.0;
/// … and dropped this much (m) farther out.
const KEEP: f32 = 70.0;

struct Stack {
    center: Vector3,
    /// Up to this distance the near stage shows.
    limit: f32,
    built: bool,
}

/// What to do after a look around.
#[derive(Default, Debug, PartialEq)]
struct Plan {
    /// Stacks that should show their near stage already.
    urgent: i32,
    /// Missing near stages, the most urgent first.
    build: Vec<i32>,
    drop: Vec<i32>,
}

struct Field {
    stacks: HashMap<i32, Stack>,
    ahead: f32,
    keep: f32,
}

impl Default for Field {
    fn default() -> Self {
        Self {
            stacks: HashMap::new(),
            ahead: AHEAD,
            keep: KEEP,
        }
    }
}

impl Field {
    /// Without a finite `eye` nobody looks: all near stages go.
    fn plan(&self, eye: Vector3) -> Plan {
        let mut out = Plan::default();
        let mut build: Vec<(f32, i32)> = Vec::new();
        for (&id, s) in &self.stacks {
            let over = if eye.is_finite() {
                eye.distance_to(s.center) - s.limit
            } else {
                f32::INFINITY
            };
            if !s.built && over < self.ahead {
                build.push((over, id));
                out.urgent += i32::from(over < 0.0);
            } else if s.built && over > self.ahead + self.keep {
                out.drop.push(id);
            }
        }
        build.sort_by(|a, b| a.0.total_cmp(&b.0).then(a.1.cmp(&b.1)));
        out.build = build.into_iter().map(|(_, id)| id).collect();
        out.drop.sort_unstable();
        out
    }

    /// Missing near stages of stacks whose center lies within `reach` of `at` (ground plane).
    fn missing(&self, at: Vector2, reach: f32) -> Vec<i32> {
        let mut out: Vec<i32> = self
            .stacks
            .iter()
            .filter(|(_, s)| {
                !s.built && Vector2::new(s.center.x, s.center.z).distance_to(at) <= reach
            })
            .map(|(&id, _)| id)
            .collect();
        out.sort_unstable();
        out
    }
}

#[derive(GodotClass)]
#[class(init, base = RefCounted)]
pub struct NearFieldNative {
    field: Field,
    plan: Plan,
}

#[godot_api]
impl NearFieldNative {
    #[func]
    fn put(&mut self, id: i32, center: Vector3, limit: f32) {
        let built = false;
        self.field.stacks.insert(
            id,
            Stack {
                center,
                limit,
                built,
            },
        );
    }

    /// Other distances than for houses.
    #[func]
    fn set_reach(&mut self, ahead: f32, keep: f32) {
        self.field.ahead = ahead;
        self.field.keep = keep;
    }

    #[func]
    fn erase(&mut self, id: i32) {
        self.field.stacks.remove(&id);
    }

    #[func]
    fn set_built(&mut self, id: i32, built: bool) {
        if let Some(s) = self.field.stacks.get_mut(&id) {
            s.built = built;
        }
    }

    /// Looks around from `eye`; the results are in the three getters.
    #[func]
    fn look(&mut self, eye: Vector3) {
        self.plan = self.field.plan(eye);
    }

    #[func]
    fn urgent(&self) -> i32 {
        self.plan.urgent
    }

    #[func]
    fn to_build(&self) -> PackedInt32Array {
        self.plan.build.iter().copied().collect()
    }

    #[func]
    fn to_drop(&self) -> PackedInt32Array {
        self.plan.drop.iter().copied().collect()
    }

    #[func]
    fn missing(&self, at: Vector2, reach: f32) -> PackedInt32Array {
        self.field.missing(at, reach).into_iter().collect()
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn field(at: &[(i32, f32, bool)]) -> Field {
        let mut f = Field::default();
        for &(id, x, built) in at {
            let center = Vector3::new(x, 0.0, 0.0);
            let limit = 100.0;
            f.stacks.insert(
                id,
                Stack {
                    center,
                    limit,
                    built,
                },
            );
        }
        f
    }

    #[test]
    fn builds_the_most_urgent_first_and_drops_late() {
        let f = field(&[
            (1, 205.0, false),
            (2, 50.0, false),
            (3, 215.0, false),
            (4, 275.0, true),
            (5, 285.0, true),
        ]);
        let p = f.plan(Vector3::ZERO);
        assert_eq!(p.build, vec![2, 1]);
        assert_eq!(p.urgent, 1);
        assert_eq!(p.drop, vec![5]);
    }

    #[test]
    fn nobody_looking_drops_everything() {
        let f = field(&[(1, 0.0, true), (2, 0.0, false)]);
        let p = f.plan(Vector3::new(f32::INFINITY, 0.0, 0.0));
        assert_eq!((p.build.len(), p.drop), (0, vec![1]));
    }

    #[test]
    fn missing_ones_near_a_spot() {
        let f = field(&[(1, 10.0, true), (2, 20.0, false), (3, 90.0, false)]);
        assert_eq!(f.missing(Vector2::ZERO, 50.0), vec![2]);
    }
}
