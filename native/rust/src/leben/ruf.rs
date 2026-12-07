//! Reputation: standing (`ansehen`) and street cred (`strassenruf`), each 0 to 100.

use serde::Serialize;

pub const MIN: i64 = 0;
pub const MAX: i64 = 100;
pub const START_ANSEHEN: i64 = 20;

#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize)]
pub struct Ruf {
    pub ansehen: i64,
    pub strassenruf: i64,
}

impl Default for Ruf {
    fn default() -> Ruf {
        Ruf {
            ansehen: START_ANSEHEN,
            strassenruf: MIN,
        }
    }
}

impl Ruf {
    /// A reputation with both values clamped to the range.
    pub fn neu(ansehen: i64, strassenruf: i64) -> Ruf {
        Ruf {
            ansehen: ansehen.clamp(MIN, MAX),
            strassenruf: strassenruf.clamp(MIN, MAX),
        }
    }

    pub fn aendern(&mut self, ansehen: i64, strassenruf: i64) {
        *self = Ruf::neu(
            self.ansehen.saturating_add(ansehen),
            self.strassenruf.saturating_add(strassenruf),
        );
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn new_players_start_with_some_standing() {
        assert_eq!(Ruf::default(), Ruf::neu(20, 0));
    }

    #[test]
    fn changes_stay_inside_the_limits() {
        let mut ruf = Ruf::default();
        ruf.aendern(500, -5);
        assert_eq!(ruf, Ruf::neu(100, 0));
        ruf.aendern(i64::MIN, i64::MAX);
        assert_eq!((ruf.ansehen, ruf.strassenruf), (0, 100));
    }
}
