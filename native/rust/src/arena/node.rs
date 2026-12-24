//! Godot side of the arena: one object per hall.

use godot::prelude::*;

use super::audience::{self, Audience, LOOKS, PER_FAR};
use super::programme::{self, BANDS, Moment};

#[derive(GodotClass)]
#[class(no_init, base = RefCounted)]
pub struct ArenaNative {
    seed: u64,
    audience: Audience,
    colors: Vec<[f32; 4]>,
    near: Vec<usize>,
    /// What the instance buffer was built from: people, evening, full figures.
    built: Option<(usize, i64, Vec<usize>)>,
    far: Vec<f32>,
    now: Moment,
    cheer: bool,
}

#[godot_api]
impl ArenaNative {
    /// Different looks in the audience: length of `colors` in [`Self::create`].
    #[constant]
    const LOOKS: i64 = LOOKS as i64;
    /// Numbers per person in [`Self::far`].
    #[constant]
    const PER_FAR: i64 = PER_FAR as i64;

    /// The hall `seed`; `seats`: x, y, z in the hall and degrees, `colors`: clothes per look.
    #[func]
    fn create(seed: i64, seats: PackedVector4Array, colors: PackedColorArray) -> Gd<ArenaNative> {
        let seats: Vec<[f32; 4]> = seats
            .as_slice()
            .iter()
            .map(|s| [s.x, s.y, s.z, s.w])
            .collect();
        let seed = seed as u64;
        let colors = colors.as_slice().iter().map(|c| [c.r, c.g, c.b, c.a]);
        Gd::from_object(ArenaNative {
            seed,
            audience: Audience::new(seed, &seats),
            colors: colors.collect(),
            near: Vec::new(),
            built: None,
            far: Vec::new(),
            now: programme::moment(seed, 0.0),
            cheer: false,
        })
    }

    /// All bands.
    #[func]
    fn bands() -> PackedStringArray {
        BANDS.iter().map(|b| GString::from(*b)).collect()
    }

    /// What goes on at `hours` (hours of the game clock since the start, not cut to a day):
    /// `{phase, haupt, vorband, buehne, aussen, fuellung, energie}`.
    #[func]
    fn moment(&self, hours: f64) -> VarDictionary {
        let m = programme::moment(self.seed, hours);
        vdict! {
            "phase" => m.phase.name(),
            "haupt" => BANDS[m.main],
            "vorband" => BANDS[m.support],
            "buehne" => BANDS[m.stage],
            "aussen" => BANDS[m.outside],
            "fuellung" => m.fill,
            "energie" => m.energy,
        }
    }

    /// Works out the audience: at most `most` people, `figures` of them near `eye` (in the
    /// hall) as full figures. True if [`Self::far`] has changed.
    #[func]
    fn tick(&mut self, hours: f64, seconds: f64, eye: Vector3, most: i64, figures: i64) -> bool {
        self.now = programme::moment(self.seed, hours);
        self.cheer = audience::cheers(seconds);
        self.audience.set_evening(self.now.evening);
        let count = self.audience.count(self.now.fill, most.max(0) as usize);
        let eye = [eye.x, eye.y, eye.z];
        let figures = figures.max(0) as usize;
        self.near = self.audience.near(count, eye, figures, &self.near);
        let mut key = self.near.clone();
        key.sort_unstable();
        let state = Some((count, self.now.evening, key));
        if state == self.built {
            return false;
        }
        self.far = self.audience.far(count, &self.near, &self.colors);
        self.built = state;
        true
    }

    /// Seats (`cushions` in the hall) that players have: nobody of the audience sits there.
    #[func]
    fn keep_free(&mut self, cushions: PackedVector3Array) {
        let list: Vec<[f32; 3]> = cushions
            .as_slice()
            .iter()
            .map(|c| [c.x, c.y, c.z])
            .collect();
        if self.audience.keep_free(&list) {
            self.built = None;
        }
    }

    /// Instance buffer (transform, color, custom data) of everybody without a full figure.
    #[func]
    fn far(&self) -> PackedFloat32Array {
        PackedFloat32Array::from(&self.far[..])
    }

    /// The full figures: `{platz, person, pos, rot (radians), clip, vor (seconds)}`.
    #[func]
    fn figures(&self) -> Array<VarDictionary> {
        let one = |&i: &usize| {
            let p = self.audience.places[i];
            let (clip, ahead) = self.audience.clip(i, self.now.energy, self.cheer);
            vdict! {
                "platz" => i as i64,
                "person" => self.audience.look(i) as i64,
                "pos" => Vector3::new(p.pos[0], p.pos[1], p.pos[2]),
                "rot" => p.yaw,
                "clip" => clip,
                "vor" => ahead,
            }
        };
        self.near.iter().map(one).collect()
    }

    /// 1 while the audience claps between two songs, else 0.
    #[func]
    fn cheer(&self) -> f64 {
        f64::from(u8::from(self.cheer && self.now.energy > 0.3))
    }
}
