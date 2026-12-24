//! Keeps the player at the position the server names: small gaps by speed, large ones by a jump.

use super::video_id::VideoId;
use super::wire::Command;

/// What everybody in the hall should see. Times are seconds of the local clock.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Wanted {
    pub video: VideoId,
    pub position: f64,
    pub at: f64,
    pub playing: bool,
}

impl Wanted {
    pub fn position_at(&self, now: f64) -> f64 {
        let passed = if self.playing { now - self.at } else { 0.0 };
        (self.position + passed).max(0.0)
    }

    /// False if only the estimate of the server clock got a little better.
    pub fn differs(&self, old: &Self) -> bool {
        self.video != old.video
            || self.playing != old.playing
            || (self.position_at(self.at) - old.position_at(self.at)).abs() > 0.5
    }
}

/// States of the YouTube player.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Playing {
    Waiting,
    Ended,
    Running,
    Paused,
}

impl Playing {
    pub fn from_youtube(state: i64) -> Self {
        match state {
            0 => Self::Ended,
            1 => Self::Running,
            2 | 5 => Self::Paused,
            _ => Self::Waiting,
        }
    }
}

/// Last report of the player.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Seen {
    pub video: Option<VideoId>,
    pub position: f64,
    pub at: f64,
    pub state: Playing,
    pub rate: f64,
    pub duration: f64,
}

/// A jump lands late by about this much.
const JUMP_LEAD: f64 = 0.15;
const LOAD_PAUSE: f64 = 10.0;
const JUMP_PAUSE: f64 = 2.0;
/// During advertising jumps have no effect, so the pauses between them grow up to this.
const LONGEST_JUMP_PAUSE: f64 = 16.0;
const STEP_PAUSE: f64 = 0.5;

#[derive(Debug, Default)]
pub struct Sync {
    not_before: f64,
    loading: bool,
    jumps: u32,
}

impl Sync {
    /// The server named something new: act at once.
    pub fn reset(&mut self) {
        *self = Self::default();
    }

    /// The next command, if one is due.
    pub fn step(&mut self, wanted: &Wanted, seen: &Seen, now: f64) -> Option<Command> {
        let loaded = seen.video == Some(wanted.video);
        if self.loading && loaded && seen.state == Playing::Running {
            (self.loading, self.not_before) = (false, now);
        }
        if now < self.not_before {
            return None;
        }
        let (command, pause) = if !loaded {
            self.loading = true;
            (
                Command::Load(wanted.video, wanted.position_at(now)),
                LOAD_PAUSE,
            )
        } else {
            self.correct(wanted, seen, now)?
        };
        self.not_before = now + pause;
        Some(command)
    }

    fn correct(&mut self, wanted: &Wanted, seen: &Seen, now: f64) -> Option<(Command, f64)> {
        match (wanted.playing, seen.state) {
            (_, Playing::Waiting | Playing::Ended) => return None,
            (true, Playing::Paused) => return Some((Command::Play, STEP_PAUSE)),
            (false, Playing::Running) => return Some((Command::Pause, STEP_PAUSE)),
            _ => {}
        }
        let gap = seen.position - wanted.position_at(seen.at);
        let limit = if wanted.playing { 1.0 } else { 0.1 };
        if gap.abs() > limit {
            return self.jump(wanted, seen, now);
        }
        self.jumps = 0;
        let rate = if wanted.playing { rate_for(gap) } else { 1.0 };
        ((rate - seen.rate).abs() > 0.01).then_some((Command::Rate(rate), STEP_PAUSE))
    }

    fn jump(&mut self, wanted: &Wanted, seen: &Seen, now: f64) -> Option<(Command, f64)> {
        let lead = if wanted.playing { JUMP_LEAD } else { 0.0 };
        let target = wanted.position_at(now) + lead;
        if seen.duration > 0.0 && target >= seen.duration && seen.position >= seen.duration - 1.0 {
            return None;
        }
        let pause = (JUMP_PAUSE * f64::from(1 << self.jumps.min(4))).min(LONGEST_JUMP_PAUSE);
        self.jumps += 1;
        Some((Command::Seek(target), pause))
    }
}

/// Speed that closes the gap (positive: the player is ahead).
fn rate_for(gap: f64) -> f64 {
    let step = match gap.abs() {
        g if g > 0.15 => 0.25,
        g if g > 0.04 => 0.05,
        _ => 0.0,
    };
    1.0 - step * gap.signum()
}

#[cfg(test)]
mod tests {
    use super::*;

    fn wanted(playing: bool) -> Wanted {
        Wanted {
            video: VideoId::parse("aqz-KE-bpKQ").unwrap(),
            position: 50.0,
            at: 100.0,
            playing,
        }
    }

    fn seen(position: f64, state: Playing) -> Seen {
        Seen {
            video: Some(wanted(true).video),
            position,
            at: 110.0,
            state,
            rate: 1.0,
            duration: 600.0,
        }
    }

    fn first(playing: bool, seen: &Seen) -> Option<Command> {
        Sync::default().step(&wanted(playing), seen, 110.0)
    }

    #[test]
    fn small_gaps_change_the_speed() {
        let at = |p| first(true, &seen(p, Playing::Running));
        assert_eq!(at(60.02), None);
        assert_eq!(at(60.1), Some(Command::Rate(0.95)));
        assert_eq!(at(59.9), Some(Command::Rate(1.05)));
        assert_eq!(at(59.5), Some(Command::Rate(1.25)));
        let fast = Seen {
            rate: 1.05,
            ..seen(60.0, Playing::Running)
        };
        assert_eq!(first(true, &fast), Some(Command::Rate(1.0)));
    }

    #[test]
    fn large_gaps_jump_and_futile_jumps_get_rare() {
        let (w, s) = (wanted(true), seen(5.0, Playing::Running));
        let mut sync = Sync::default();
        assert_eq!(sync.step(&w, &s, 110.0), Some(Command::Seek(60.15)));
        let times = (1..600).map(|i| 110.0 + f64::from(i) * 0.1);
        let count = times.filter(|t| sync.step(&w, &s, *t).is_some()).count();
        assert_eq!(count, 5);
    }

    #[test]
    fn a_new_state_acts_at_once() {
        let s = seen(5.0, Playing::Running);
        let mut sync = Sync::default();
        sync.step(&wanted(true), &s, 110.0);
        sync.reset();
        let paused = sync.step(&wanted(false), &s, 110.1);
        assert_eq!(paused, Some(Command::Pause));
    }

    #[test]
    fn a_better_clock_is_no_new_state() {
        let old = wanted(true);
        let new = |position| Wanted {
            position,
            at: 120.0,
            ..old
        };
        assert!(!new(70.1).differs(&old));
        assert!(new(75.0).differs(&old));
        assert!(wanted(false).differs(&old));
    }

    #[test]
    fn pause_is_exact() {
        assert_eq!(first(false, &seen(50.05, Playing::Paused)), None);
        let off = first(false, &seen(50.5, Playing::Paused));
        assert_eq!(off, Some(Command::Seek(50.0)));
        assert_eq!(
            first(true, &seen(60.0, Playing::Paused)),
            Some(Command::Play)
        );
    }

    #[test]
    fn another_video_is_loaded_once() {
        let other = Seen {
            video: None,
            ..seen(0.0, Playing::Waiting)
        };
        let mut sync = Sync::default();
        let load = sync.step(&wanted(true), &other, 110.0);
        assert_eq!(load, Some(Command::Load(wanted(true).video, 60.0)));
        assert_eq!(sync.step(&wanted(true), &other, 115.0), None);
        assert_eq!(first(true, &seen(3.0, Playing::Waiting)), None);
        // It runs: the gap that loading left is closed without waiting any longer.
        let late = seen(59.2, Playing::Running);
        let step = sync.step(&wanted(true), &late, 111.0);
        assert_eq!(step, Some(Command::Rate(1.25)));
    }

    #[test]
    fn after_the_end_nothing_jumps() {
        let mut end = seen(599.5, Playing::Running);
        end.at = 700.0;
        assert_eq!(Sync::default().step(&wanted(true), &end, 700.0), None);
        end.state = Playing::Ended;
        assert_eq!(Sync::default().step(&wanted(true), &end, 700.0), None);
    }
}
