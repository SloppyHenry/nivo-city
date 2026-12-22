//! Things happening in the street that people notice ([`super::crowd_react`]): a crash, a
//! person knocked out, a horn, a loud engine or squealing tyres, a car racing past close to
//! people, a wrong-way driver, a car on the sidewalk, a near miss. Each has a place, a kind,
//! a strength (0..1) and who caused it (a player id, -1 for nobody in particular).
//!
//! The same kind close to a fresh one only refreshes it, so a held horn or a car racing
//! along stays one event that moves along with it.

/// What happened.
#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum Cause {
    Crash,
    KnockOut,
    Horn,
    Loud,
    Speeding,
    WrongWay,
    OnSidewalk,
    NearMiss,
    /// A street musician: people gather around.
    Busker,
}

impl Cause {
    /// From the number GDScript sends (order of the enum); `None` if unknown.
    pub fn from_code(code: i64) -> Option<Self> {
        use Cause::*;
        [
            Crash, KnockOut, Horn, Loud, Speeding, WrongWay, OnSidewalk, NearMiss, Busker,
        ]
        .get(code as usize)
        .copied()
    }

    /// How far (m) people notice it at full strength.
    pub fn reach(self) -> f32 {
        match self {
            Cause::Crash => 35.0,
            Cause::KnockOut => 25.0,
            Cause::Horn => 22.0,
            Cause::Loud => 18.0,
            Cause::Speeding => 12.0,
            Cause::WrongWay => 20.0,
            Cause::OnSidewalk => 16.0,
            Cause::NearMiss => 10.0,
            Cause::Busker => 24.0,
        }
    }

    /// How long (s) it stays something to look at.
    pub fn lasts(self) -> f32 {
        match self {
            Cause::Crash | Cause::KnockOut => 20.0,
            Cause::OnSidewalk | Cause::WrongWay => 3.0,
            Cause::Busker => 4.0,
            _ => 1.5,
        }
    }

    /// Whether people feel in danger near it (they may run off) rather than curious.
    pub fn danger(self) -> bool {
        matches!(
            self,
            Cause::Speeding | Cause::WrongWay | Cause::OnSidewalk | Cause::NearMiss
        )
    }

    /// Whether there is something lying there to stand around and look at.
    pub fn scene(self) -> bool {
        matches!(self, Cause::Crash | Cause::KnockOut | Cause::Busker)
    }
}

#[derive(Clone, Copy, Debug)]
pub struct Stimulus {
    /// Number of this event (people react once per event).
    pub id: u32,
    pub at: [f32; 2],
    pub cause: Cause,
    pub strength: f32,
    pub source: i64,
    /// Time (s) still to last.
    pub left: f32,
    /// Seconds since it began or was last refreshed (people notice fresh ones).
    pub age: f32,
}

impl Stimulus {
    /// Distance (m) within which people notice it now.
    pub fn radius(&self) -> f32 {
        self.cause.reach() * (0.4 + 0.6 * self.strength.clamp(0.0, 1.0))
    }
}

/// A refreshed event closer than this (m) to the new one is the same event.
const SAME: f32 = 8.0;

/// All events in the street right now.
#[derive(Default, Clone, Debug)]
pub struct Stimuli {
    pub list: Vec<Stimulus>,
    next: u32,
}

impl Stimuli {
    /// Reports an event; returns its id (that of the refreshed one if it is the same).
    pub fn add(&mut self, cause: Cause, at: [f32; 2], strength: f32, source: i64) -> u32 {
        let near =
            |s: &&mut Stimulus| s.cause == cause && (s.at[0] - at[0]).hypot(s.at[1] - at[1]) < SAME;
        if let Some(s) = self.list.iter_mut().find(near) {
            s.at = at;
            s.strength = s.strength.max(strength);
            s.left = cause.lasts();
            s.age = 0.0;
            return s.id;
        }
        self.next = self.next.wrapping_add(1).max(1);
        self.list.push(Stimulus {
            id: self.next,
            at,
            cause,
            strength: strength.clamp(0.0, 1.0),
            source,
            left: cause.lasts(),
            age: 0.0,
        });
        self.next
    }

    /// Ages all events and drops the ones over.
    pub fn step(&mut self, dt: f32) {
        for s in &mut self.list {
            s.left -= dt;
            s.age += dt;
        }
        self.list.retain(|s| s.left > 0.0);
    }

    pub fn get(&self, id: u32) -> Option<&Stimulus> {
        self.list.iter().find(|s| s.id == id)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn same_event_nearby_is_refreshed_and_old_ones_end() {
        let mut s = Stimuli::default();
        let a = s.add(Cause::Horn, [0.0, 0.0], 0.5, 1);
        let b = s.add(Cause::Horn, [3.0, 0.0], 0.8, 1);
        assert_eq!(a, b, "same horn");
        assert_eq!(s.list.len(), 1);
        assert!((s.list[0].strength - 0.8).abs() < 1e-6);
        let c = s.add(Cause::Crash, [3.0, 0.0], 1.0, 1);
        assert_ne!(a, c);
        s.step(2.0);
        assert_eq!(s.list.len(), 1, "horn over, crash still there");
        assert_eq!(Cause::from_code(1), Some(Cause::KnockOut));
        assert_eq!(Cause::from_code(99), None);
    }
}
