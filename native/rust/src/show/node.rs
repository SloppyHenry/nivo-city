//! Godot side of the light show: one object per room, ticked once per frame.

use std::time::Instant;

use godot::prelude::*;

use super::desk::Desk;
use super::frame::{self, Frame};
use super::lamp::PALETTE;
use super::rig::{Hall, Kind, Rig, Vec3};
use super::scene::Scene;
use super::slew::Slew;
use super::{beat, screen, space};

#[derive(GodotClass)]
#[class(no_init, base = RefCounted)]
pub struct LightShowNative {
    rig: Rig,
    palette: [Vec3; PALETTE],
    desk: Desk,
    scene: Scene,
    frame: Frame,
    slew: Slew,
    last: Option<Instant>,
}

fn kind(name: &GString) -> Option<Kind> {
    let name = name.to_string();
    Kind::ALL.iter().find(|k| k.1 == name).map(|k| k.0)
}

fn packed(list: Option<&Vec<f32>>) -> PackedFloat32Array {
    list.map_or_else(PackedFloat32Array::new, |l| {
        PackedFloat32Array::from(&l[..])
    })
}

#[godot_api]
impl LightShowNative {
    /// Numbers per light in [`Self::lights`].
    #[constant]
    const PER_LIGHT: i64 = 7;

    /// The lamps `list` (`technik_json`) in `hall` with the joints of the lamp models
    /// (`{kind: {buegel, kopf, linse, strahl_grad}}`); null if there are none. `palette`:
    /// cyan, violet, pink, yellow, green, white, linear. `seed` tells the places apart.
    #[func]
    fn create(
        list: GString,
        joints: GString,
        hall: Aabb,
        palette: PackedColorArray,
        seed: i64,
    ) -> Option<Gd<LightShowNative>> {
        let (a, b) = (hall.position, hall.end());
        let hall = Hall {
            min: [a.x, a.y, a.z],
            max: [b.x, b.y, b.z],
        };
        let rig = Rig::read(&list.to_string(), &joints.to_string(), hall, seed as u64)?;
        let mut colors = [[1.0; 3]; PALETTE];
        for (to, from) in colors.iter_mut().zip(palette.as_slice()) {
            *to = [from.r, from.g, from.b];
        }
        Some(Gd::from_object(LightShowNative {
            rig,
            palette: colors,
            desk: Desk::default(),
            scene: Scene::Blackout,
            frame: Frame::default(),
            slew: Slew::new(&Desk::default()),
            last: None,
        }))
    }

    /// What a lighting desk sets (JSON, see `desk.rs`); "" = automatic show.
    #[func]
    fn set_desk(&mut self, wish: GString) {
        self.desk = Desk::read(&wish.to_string());
    }

    /// Computes the show at `pos_ms` of `title` ("" = lamps off) and returns the scene.
    #[func]
    fn tick(&mut self, title: GString, pos_ms: i64, gentle: bool) -> GString {
        let title = title.to_string();
        let now = Instant::now();
        let passed = self
            .last
            .replace(now)
            .map_or(0.0, |l| (now - l).as_secs_f32());
        self.slew.follow(&self.desk, passed);
        let (scene, frame) = frame::paint_slewed(
            &self.rig,
            &self.palette,
            &self.desk,
            &title,
            pos_ms,
            gentle,
            &mut self.slew,
        );
        self.scene = scene;
        self.frame = frame;
        GString::from(&format!("{scene:?}"))
    }

    /// Kinds of lamps in the room.
    #[func]
    fn kinds(&self) -> PackedStringArray {
        let there = |k: &&(Kind, &str)| self.rig.of(k.0).next().is_some();
        Kind::ALL
            .iter()
            .filter(there)
            .map(|k| GString::from(k.1))
            .collect()
    }

    /// How far the trusses are lowered now (0..1).
    #[func]
    fn lowered(&self) -> f32 {
        self.slew.rig
    }

    /// Whether trusses here can be lowered at all.
    #[func]
    fn can_lower(&self) -> bool {
        self.rig.lamps.iter().any(|l| l.lift > 0.0)
    }

    /// Transforms of the parts of a kind that don't turn.
    #[func]
    fn bases(&self, name: GString) -> PackedFloat32Array {
        let mut out = Vec::new();
        for l in kind(&name).into_iter().flat_map(|k| self.rig.of(k)) {
            space::push(&mut out, &l.basis, l.at(self.slew.rig));
        }
        packed(Some(&out))
    }

    #[func]
    fn yokes(&self, name: GString) -> PackedFloat32Array {
        packed(kind(&name).and_then(|k| self.frame.yokes.get(&k)))
    }

    #[func]
    fn heads(&self, name: GString) -> PackedFloat32Array {
        packed(kind(&name).and_then(|k| self.frame.heads.get(&k)))
    }

    #[func]
    fn lenses(&self, name: GString) -> PackedFloat32Array {
        packed(kind(&name).and_then(|k| self.frame.lenses.get(&k)))
    }

    #[func]
    fn cones(&self) -> PackedFloat32Array {
        packed(Some(&self.frame.cones))
    }

    #[func]
    fn lasers(&self) -> PackedFloat32Array {
        packed(Some(&self.frame.lasers))
    }

    #[func]
    fn spots(&self) -> PackedFloat32Array {
        packed(Some(&self.frame.spots))
    }

    /// The LED walls at `pos_ms` of `title` with `pictures` to choose from; numbers in the order
    /// of `screen::Screen`.
    #[func]
    fn screen(
        &self,
        title: GString,
        pos_ms: i64,
        gentle: bool,
        pictures: i64,
    ) -> PackedFloat32Array {
        let title = title.to_string();
        let moment = beat::at(&title, pos_ms);
        let count = pictures.max(1) as usize;
        let seed = self.rig.seed;
        let now = screen::at(&title, seed, &moment, pos_ms, &self.desk, gentle, count);
        PackedFloat32Array::from(&now.numbers()[..])
    }

    /// Real lights, see [`Self::PER_LIGHT`]: position, color, brightness.
    #[func]
    fn lights(&self) -> PackedFloat32Array {
        packed(Some(&self.frame.lights))
    }
}
