//! Where somebody is on their round at a time, and how they run to their post in an alarm.

use super::plan::{Duty, P3};

/// Walking and running (m/s).
pub const WALK: f64 = 1.25;
pub const RUN: f64 = 2.7;
/// Everybody is at another point of their round (s).
const APART: f64 = 23.7;

/// The alarm in the building: when it began and, if it is over, when it ended (s).
#[derive(Clone, Copy, Debug)]
pub struct Alarm {
    pub on: f64,
    pub off: Option<f64>,
}

#[derive(Clone, Debug, PartialEq)]
pub struct Pose {
    pub at: P3,
    /// Direction of the face on the ground (x, z), not normalized.
    pub to: [f64; 2],
    /// What they do; `None` on their way.
    pub clip: Option<String>,
    /// Seconds they have been doing it.
    pub since: f64,
    /// Speed on the way (m/s), 0 at a place.
    pub pace: f64,
}

/// The round as one closed line.
struct Track {
    points: Vec<P3>,
    /// Length of the line up to each point, the last one: back at the start.
    along: Vec<f64>,
    /// Point of each stop.
    stops: Vec<usize>,
}

fn far(a: P3, b: P3) -> f64 {
    (0..3).map(|i| (a[i] - b[i]).powi(2)).sum::<f64>().sqrt()
}

impl Track {
    fn of(duty: &Duty) -> Track {
        let (mut points, mut stops) = (Vec::new(), Vec::new());
        for leg in &duty.legs {
            stops.push(points.len());
            points.push(leg.at);
            points.extend(leg.way.iter().copied());
        }
        let mut along = vec![0.0];
        for i in 0..points.len() {
            let next = points[(i + 1) % points.len()];
            along.push(along[i] + far(points[i], next));
        }
        Track {
            points,
            along,
            stops,
        }
    }

    fn length(&self) -> f64 {
        self.along[self.points.len()]
    }

    fn stop(&self, i: usize) -> f64 {
        self.along[self.stops[i]]
    }

    /// Point `s` metres along the line and the direction there.
    fn spot(&self, s: f64) -> (P3, [f64; 2]) {
        let n = self.points.len();
        let s = s.rem_euclid(self.length().max(1e-9));
        let i = (self.along.partition_point(|&a| a <= s))
            .saturating_sub(1)
            .min(n - 1);
        let (a, b) = (self.points[i], self.points[(i + 1) % n]);
        let long = self.along[i + 1] - self.along[i];
        let t = if long > 0.0 {
            (s - self.along[i]) / long
        } else {
            0.0
        };
        let at = std::array::from_fn(|k| a[k] + (b[k] - a[k]) * t);
        (at, [b[0] - a[0], b[2] - a[2]])
    }
}

/// Where on the round: metres along the line and, at a place, which one and since when.
struct Moment {
    s: f64,
    stop: Option<(usize, f64)>,
}

fn period(duty: &Duty, track: &Track) -> f64 {
    let stay: f64 = duty.person.round.iter().map(|s| s.stay).sum();
    (stay + track.length() / WALK).max(1.0)
}

fn moment(duty: &Duty, track: &Track, index: usize, t: f64) -> Moment {
    let mut left = (t + index as f64 * APART).rem_euclid(period(duty, track));
    let n = duty.person.round.len();
    for (i, stop) in duty.person.round.iter().enumerate() {
        if left < stop.stay {
            return Moment {
                s: track.stop(i),
                stop: Some((i, left)),
            };
        }
        left -= stop.stay;
        let end = if i + 1 < n {
            track.stop(i + 1)
        } else {
            track.length()
        };
        let walk = (end - track.stop(i)) / WALK;
        if left < walk {
            return Moment {
                s: track.stop(i) + left * WALK,
                stop: None,
            };
        }
        left -= walk;
    }
    Moment {
        s: 0.0,
        stop: Some((0, 0.0)),
    }
}

/// Seconds from `t` until the round comes to place `post`, 0 while they are there.
fn until(duty: &Duty, track: &Track, index: usize, t: f64, post: usize) -> f64 {
    if (moment(duty, track, index, t).stop).is_some_and(|(i, _)| i == post) {
        return 0.0;
    }
    let before: f64 = duty.person.round[..post].iter().map(|s| s.stay).sum();
    let start = before + track.stop(post) / WALK;
    (start - t - index as f64 * APART).rem_euclid(period(duty, track))
}

/// The place somebody runs to in an alarm.
fn post(duty: &Duty) -> usize {
    (duty.person.round.iter().position(|s| s.alarm)).unwrap_or(0)
}

/// Person at place `i`, doing `clip` for `since` seconds.
fn at_place(duty: &Duty, i: usize, clip: &str, since: f64) -> Pose {
    let stop = &duty.person.round[i];
    let mut at = duty.legs[i].at;
    if stop.seat {
        at[1] = stop.at[1];
    }
    Pose {
        at,
        to: [stop.to[0] - at[0], stop.to[1] - at[2]],
        clip: Some(clip.to_owned()),
        since,
        pace: 0.0,
    }
}

fn on_round(duty: &Duty, track: &Track, index: usize, t: f64) -> Pose {
    let m = moment(duty, track, index, t);
    let (at, ahead) = track.spot(m.s);
    match m.stop {
        Some((i, since)) => at_place(duty, i, &duty.person.round[i].clip, since),
        None => Pose {
            at,
            to: ahead,
            clip: None,
            since: 0.0,
            pace: WALK,
        },
    }
}

/// What person number `index` of a building does at `t` (s). In an alarm they run along their
/// round to their post, whichever way is shorter, and stay there until it is over and the round
/// comes by. Who sits there gets up, unless they work on in the seat.
pub fn pose(duty: &Duty, index: usize, t: f64, alarm: Option<Alarm>) -> Pose {
    let track = Track::of(duty);
    let Some(alarm) = alarm.filter(|a| t >= a.on) else {
        return on_round(duty, &track, index, t);
    };
    let post = post(duty);
    let from = moment(duty, &track, index, alarm.on).s;
    let long = track.length().max(1e-9);
    let ahead = (track.stop(post) - from).rem_euclid(long);
    let (way, sign) = if ahead <= long * 0.5 {
        (ahead, 1.0)
    } else {
        (long - ahead, -1.0)
    };
    let there = alarm.on + way / RUN;
    if t < there {
        let (at, dir) = track.spot(from + sign * RUN * (t - alarm.on));
        return Pose {
            at,
            to: [dir[0] * sign, dir[1] * sign],
            clip: None,
            since: 0.0,
            pace: RUN,
        };
    }
    let clip = &duty.person.alarm_clip;
    let up = (duty.legs[post].beside).filter(|_| duty.person.round[post].clip != *clip);
    let seat = duty.legs[post].at;
    let step = up.map_or(0.0, |p| far(seat, p) / WALK);
    if let Some(off) = alarm.off {
        let off = off.max(there + step);
        let back = off + until(duty, &track, index, off, post);
        if t >= back + step {
            return on_round(duty, &track, index, t);
        }
        if let Some(up) = up.filter(|_| t >= back) {
            return between(up, seat, (t - back) / step);
        }
    }
    let Some(up) = up else {
        return at_place(duty, post, clip, t - there);
    };
    if t < there + step {
        return between(seat, up, (t - there) / step);
    }
    let mut out = at_place(duty, post, clip, t - there - step);
    out.at = up;
    out
}

/// On the few steps between a seat and the floor beside it.
fn between(from: P3, to: P3, share: f64) -> Pose {
    Pose {
        at: std::array::from_fn(|k| from[k] + (to[k] - from[k]) * share),
        to: [to[0] - from[0], to[2] - from[2]],
        clip: None,
        since: 0.0,
        pace: WALK,
    }
}
