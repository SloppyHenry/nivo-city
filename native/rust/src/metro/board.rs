//! What the screens of a train show, worked out from the timetable.

use super::doc::Service;
use super::timetable::Timetable;

/// The next stop counts as reached from this long before (s).
const SOON: f64 = 12.0;
/// Pictures of the LED ceiling.
const MOODS: usize = 4;

#[derive(Clone, Debug, PartialEq)]
pub struct Board {
    /// Stations in the order the train calls at them.
    pub stops: Vec<u32>,
    /// Place in `stops` where it stands or that comes next.
    pub at: usize,
    pub standing: bool,
    pub soon: bool,
    /// Side of the doors at that stop as the train runs: 1 right, -1 left.
    pub exit: f64,
    /// Picture of the ceiling; changes from stop to stop.
    pub mood: usize,
}

/// Screens of train `i` of line `s` at clock second `time`.
pub fn board(t: &Timetable, s: &Service, i: usize, time: f64) -> Board {
    let q = t.train(i, time);
    let last = s.stops.len() - 1;
    let mut stops = s.stops.clone();
    let mut at = q.next;
    let place = t.route.stops[q.next];
    // Lanes lie right of the way for +1; running back, right and left swap.
    let mut exit = t.route.lane(place, q.forward).signum();
    if !q.forward {
        stops.reverse();
        at = last - at;
        exit = -exit;
    }
    Board {
        stops,
        at,
        standing: q.stop.is_some(),
        soon: q.stop.is_none() && q.left < SOON,
        exit,
        mood: (at + i + usize::from(!q.forward) * 2) % MOODS,
    }
}
