//! `DeckFieldNative`: [`Decks`] for GDScript ([ParkingDecks]).

use godot::prelude::*;

use super::{Decks, Place, shape};

#[derive(GodotClass)]
#[class(init, base = RefCounted)]
pub struct DeckFieldNative {
    decks: Decks,
}

#[godot_api]
impl DeckFieldNative {
    /// Adds the floors and walls of `model` ("group/name") standing at `at` (only turned around
    /// y); false if the model has none.
    #[func]
    fn add(&mut self, model: GString, at: Transform3D) -> bool {
        let (z, o) = (at.basis.col_c(), at.origin);
        let place = Place::new([o.x, o.y, o.z], z.x.atan2(z.z));
        self.decks.add(&model.to_string(), place)
    }

    /// Highest floor at (x, z) between `near - down` and `near + up`; NAN without one.
    #[func]
    fn height(&self, x: f32, z: f32, near: f32, up: f32, down: f32) -> f32 {
        self.decks.height(x, z, near, up, down).unwrap_or(f32::NAN)
    }

    /// Share of the way that is free of walls and floors (camera), 1 = all of it.
    #[func]
    fn free_share(&self, from: Vector3, to: Vector3) -> f32 {
        self.decks
            .free_share([from.x, from.y, from.z], [to.x, to.y, to.z])
    }

    /// Outdoor things of `model` in its own frame: "group/name" → their places.
    #[func]
    fn things(model: GString) -> VarDictionary {
        let mut out = VarDictionary::new();
        for (name, places) in shape(&model.to_string()).iter().flat_map(|s| &s.things) {
            let at: Array<Transform3D> = places
                .iter()
                .map(|(p, turn)| {
                    let basis = Basis::from_axis_angle(Vector3::UP, turn.to_radians());
                    Transform3D::new(basis, Vector3::new(p[0], p[1], p[2]))
                })
                .collect();
            out.set(name.as_str(), &at);
        }
        out
    }

    /// The walls: foot of both ends each (with its height), and one height above it per wall.
    #[func]
    fn walls(&self) -> VarArray {
        let mut ends = PackedVector3Array::new();
        let mut tops = PackedFloat32Array::new();
        for w in &self.decks.walls {
            ends.push(Vector3::new(w.a[0], w.foot, w.a[1]));
            ends.push(Vector3::new(w.b[0], w.foot, w.b[1]));
            tops.push(w.top - w.foot);
        }
        varray![&ends, &tops]
    }
}
