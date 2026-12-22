//! Godot side of splitting a street ([`cut`]), called by `RoadEdit.split_at`.

pub mod cut;

use cut::{Cut, Entry};
use godot::prelude::*;

/// Static interface for GDScript.
#[derive(GodotClass)]
#[class(no_init, base = RefCounted)]
pub struct StreetCutNative;

fn flat(list: &[Entry]) -> PackedFloat64Array {
    PackedFloat64Array::from(list.as_flattened())
}

#[godot_api]
impl StreetCutNative {
    /// Splits `line` at `at`. `profile`: station and height per entry, flat. Returns
    /// {"end": 0 or 1} at an end, otherwise {"pos", "first", "second"} (inner points before
    /// `first` and from `second` on) and with a valid profile "profiles" (two flat lists).
    #[func]
    fn cut(
        line: PackedVector2Array,
        profile: PackedFloat64Array,
        at: Vector2,
        tol: f32,
    ) -> VarDictionary {
        let pts: Vec<[f32; 2]> = line.as_slice().iter().map(|v| [v.x, v.y]).collect();
        let (prof, _) = profile.as_slice().as_chunks::<2>();
        let mut out = VarDictionary::new();
        match cut::cut(&pts, prof, [at.x, at.y], tol, tol) {
            Cut::Start => out.set("end", 0),
            Cut::End => out.set("end", 1),
            Cut::At(s) => {
                out.set("pos", Vector2::new(s.p[0], s.p[1]));
                out.set("first", s.first as i64);
                out.set("second", s.second as i64);
                if let Some((a, b)) = &s.profiles {
                    let mut l = VarArray::new();
                    l.push(&flat(a).to_variant());
                    l.push(&flat(b).to_variant());
                    out.set("profiles", &l);
                }
            }
        }
        out
    }
}
