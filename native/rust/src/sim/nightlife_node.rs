//! Godot side of the night life: stands and guests of a house ([`super::night_guests`]).

use godot::prelude::*;

use super::house_seats;
use super::night_guests::{self, Guest, Now};
use super::night_stands;
use super::nightlife;

/// Place of `clip` in the list of all clips.
fn number(clip: &str) -> f32 {
    nightlife::clips().position(|c| c == clip).unwrap_or(0) as f32
}

fn used(taken: &PackedInt32Array) -> Vec<usize> {
    taken.as_slice().iter().map(|&i| i as usize).collect()
}

fn packed(list: &[Guest]) -> PackedFloat32Array {
    let mut out = PackedFloat32Array::new();
    for g in list {
        // 24 bits fit a float exactly.
        let person = (g.person & 0x00ff_ffff) as f32;
        out.extend([g.stand as f32, person, number(g.clip), g.since]);
    }
    out
}

#[derive(GodotClass)]
#[class(no_init, base = RefCounted)]
pub struct NightlifeNative;

#[godot_api]
impl NightlifeNative {
    /// Numbers per person in [`Self::guests`]: stand, person, clip (index in
    /// [`Self::clips`]), seconds it has run.
    #[constant]
    const PER_GUEST: i64 = 4;

    /// Clip names, in the order [`Self::guests`] counts them.
    #[func]
    fn clips() -> PackedStringArray {
        nightlife::clips().map(GString::from).collect()
    }

    /// Whether figures with `clip` sit or lie.
    #[func]
    fn sits(clip: GString) -> bool {
        nightlife::clip(&clip.to_string()).is_some_and(|c| c.sitzt)
    }

    /// The stands of `model` in order: `{art, innen, pos, rot, clips, frei, privat}`.
    #[func]
    fn stands(model: GString) -> Array<VarDictionary> {
        let one = |s: &night_stands::Stand| {
            let clips: PackedStringArray = s.clips.iter().map(GString::from).collect();
            vdict! {
                "art" => s.art,
                "innen" => s.inside,
                "pos" => Vector3::new(s.pos[0], s.pos[1], s.pos[2]),
                "rot" => s.rot,
                "hoehe" => s.seat_y,
                "clips" => &clips,
                "frei" => night_guests::for_players(s),
                "privat" => s.private,
            }
        };
        night_stands::of(&model.to_string())
            .iter()
            .map(one)
            .collect()
    }

    /// How full `model` is at `hours`, 0 = closed.
    #[func]
    fn open(model: GString, hours: f64) -> f64 {
        f64::from(night_guests::open(&model.to_string(), hours as f32))
    }

    /// What a player at stand `stand` of the house does now: clip (index in
    /// [`Self::clips`]) and seconds it has run; empty for an unknown stand.
    #[func]
    fn act(model: GString, at: Vector2, stand: i64, seconds: f64) -> PackedFloat32Array {
        let seed = night_guests::house_seed(f64::from(at.x), f64::from(at.y));
        let stand = usize::try_from(stand).unwrap_or(usize::MAX);
        let mut out = PackedFloat32Array::new();
        if let Some((clip, since)) = night_guests::act(&model.to_string(), seed, stand, seconds) {
            out.extend([number(clip), since]);
        }
        out
    }

    /// The people in the house `model` at `at` (x, z), see [`Self::PER_GUEST`]; `taken`:
    /// stands used by players.
    #[func]
    fn guests(
        model: GString,
        at: Vector2,
        seconds: f64,
        hours: f64,
        rain: f64,
        taken: PackedInt32Array,
    ) -> PackedFloat32Array {
        let now = Now {
            seconds,
            hours: hours as f32,
            rain: rain as f32,
        };
        let seed = night_guests::house_seed(f64::from(at.x), f64::from(at.y));
        let list = night_guests::guests(&model.to_string(), seed, now, &used(&taken));
        packed(&list)
    }

    /// The people on the chairs of an ordinary house `model` at `at` (x, z), like
    /// [`Self::guests`]; `seats`: per place 1 to sit, 2 to recline, 0 for nobody.
    #[func]
    fn sitters(
        model: GString,
        at: Vector2,
        seats: PackedByteArray,
        seconds: f64,
        hours: f64,
        taken: PackedInt32Array,
    ) -> PackedFloat32Array {
        let seed = night_guests::house_seed(f64::from(at.x), f64::from(at.y));
        let full = house_seats::open(&model.to_string(), hours as f32);
        let list = house_seats::guests(seats.as_slice(), seed, full, seconds, &used(&taken));
        packed(&list)
    }
}
