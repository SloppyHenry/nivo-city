//! Godot side of the staff (`StaffNative`).

use godot::prelude::*;

use super::plan;
use super::rounds::{self, Alarm};
use super::words;

/// Place of `clip` in [`StaffNative::clips`], -1 for walking.
fn number(clip: Option<&String>) -> f32 {
    clip.and_then(|c| plan::clips().iter().position(|k| k == c))
        .map_or(-1.0, |i| i as f32)
}

/// Times are NaN while there is no alarm.
fn alarm(on: f64, off: f64) -> Option<Alarm> {
    (!on.is_nan()).then_some(Alarm {
        on,
        off: (!off.is_nan()).then_some(off),
    })
}

#[derive(GodotClass)]
#[class(no_init, base = RefCounted)]
pub struct StaffNative;

#[godot_api]
impl StaffNative {
    /// Numbers per person in [`Self::poses`]: place (x, y, z), turn (rad), clip (index in
    /// [`Self::clips`], -1: on the way), seconds it has run, speed (m/s).
    #[constant]
    const PER_PERSON: i64 = 7;

    /// Models that have staff.
    #[func]
    fn models() -> PackedStringArray {
        plan::models().map(GString::from).collect()
    }

    /// Clip names, in the order [`Self::poses`] counts them.
    #[func]
    fn clips() -> PackedStringArray {
        plan::clips().iter().map(GString::from).collect()
    }

    /// The staff of `model` in order: `{job, dress}`.
    #[func]
    fn people(model: GString) -> Array<VarDictionary> {
        (plan::of(&model.to_string()).iter())
            .map(|d| vdict! { "job" => d.person.job.as_str(), "dress" => d.person.dress.as_str() })
            .collect()
    }

    /// The seats the staff of `model` use (middle of the cushion): nobody else sits there.
    #[func]
    fn seats(model: GString) -> PackedVector3Array {
        (plan::of(&model.to_string()).iter())
            .flat_map(|d| d.person.round.iter().filter(|s| s.seat))
            .map(|s| Vector3::new(s.at[0] as f32, s.at[1] as f32, s.at[2] as f32))
            .collect()
    }

    /// The plan as written down, as JSON (for `staff_ways.gd`).
    #[func]
    fn source() -> GString {
        GString::from(include_str!("staff.json"))
    }

    /// Where the staff of `model` are at `seconds` (in the model's own space), see
    /// [`Self::PER_PERSON`]. `on` and `off`: when the alarm began and ended, NaN if it did not.
    #[func]
    fn poses(model: GString, seconds: f64, on: f64, off: f64) -> PackedFloat32Array {
        let alarm = alarm(on, off);
        let mut out = PackedFloat32Array::new();
        for (i, duty) in plan::of(&model.to_string()).iter().enumerate() {
            let p = rounds::pose(duty, i, seconds, alarm);
            let turn = p.to[0].atan2(p.to[1]);
            let [x, y, z] = p.at.map(|v| v as f32);
            out.extend([
                x,
                y,
                z,
                turn as f32,
                number(p.clip.as_ref()),
                p.since as f32,
                p.pace as f32,
            ]);
        }
        out
    }

    /// `{name, title, text}` of what person `index` of the building `site` (`model`) says in
    /// `state` (normal, halb, aus, alarm); `turn` counts how often they were asked. Empty if
    /// there is no such person.
    #[func]
    fn answer(
        site: GString,
        model: GString,
        index: i64,
        state: GString,
        turn: i64,
        english: bool,
    ) -> VarDictionary {
        let people = plan::of(&model.to_string());
        let duty = usize::try_from(index).ok().and_then(|i| people.get(i));
        let turn = usize::try_from(turn).unwrap_or(0);
        let said =
            duty.and_then(|d| words::answer(&d.person.job, &state.to_string(), turn, english));
        match said {
            Some([title, text]) => {
                let name = crate::namen::person(&format!("dienst:{site}:{index}"), 0);
                vdict! { "name" => name.as_str(), "title" => title, "text" => text }
            }
            None => VarDictionary::new(),
        }
    }
}
