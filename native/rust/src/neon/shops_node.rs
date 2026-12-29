//! Godot binding of the shop signs (`src/world/city/shop_signs.gd`).

use godot::prelude::*;

use super::config::Motif;
use super::letters::Letters;
use super::lists;
use super::plan::{Frame, Item};
use super::shops::{Hanger, Shop, Signs};
use super::{plain, read_spots};

#[derive(GodotClass)]
#[class(init, base = RefCounted)]
pub struct ShopSignsNative {
    motifs: Vec<Motif>,
    letters: Letters,
    english: bool,
    signs: Signs,
}

#[godot_api]
impl ShopSignsNative {
    /// `motifs`: list of pictures, `letters`: measures of the letters (JSON texts).
    #[func]
    fn setup(&mut self, motifs: GString, letters: GString, english: bool) {
        self.motifs = serde_json::from_str(&motifs.to_string()).unwrap_or_else(|e| {
            godot_error!("shop signs: motifs: {e}");
            Vec::new()
        });
        self.letters = serde_json::from_str(&letters.to_string()).unwrap_or_else(|e| {
            godot_error!("shop signs: letters: {e}");
            Letters::default()
        });
        self.english = english;
    }

    /// Hangs the signs of the house `id` ("group/model@x,z"); nothing for houses that are no
    /// shops. `lettering`: the model's own, from low to high corner; no volume = none.
    /// `spots`: see `NeonModelNative.spots`.
    #[func]
    fn add(
        &mut self,
        id: GString,
        changes: GString,
        place: Transform3D,
        lettering: Aabb,
        spots: PackedFloat32Array,
        foot: Rect2,
    ) {
        let (lo, hi) = (lettering.position, lettering.end());
        let end = foot.end();
        let shop = Shop {
            id: &id.to_string(),
            changes: &changes.to_string(),
            frame: Frame {
                at: plain(place.origin),
                axes: [
                    plain(place.basis.col_a()),
                    plain(place.basis.col_b()),
                    plain(place.basis.col_c()),
                ],
            },
            lettering: (hi.x > lo.x).then_some([lo.x, hi.x, lo.y, hi.y, -lo.z]),
            spots: read_spots(spots.as_slice()),
            foot: [foot.position.x, end.x, foot.position.y, end.y],
        };
        let hanger = Hanger {
            motifs: &self.motifs,
            letters: &self.letters,
            english: self.english,
        };
        hanger.hang(&shop, &mut self.signs);
    }

    /// Everything added since the last call: boards, pools (transforms, colors, motifs; boards
    /// also rims), letters (transforms, colors, uvs), lamps (points, colors).
    #[func]
    fn take(&mut self) -> VarDictionary {
        let signs = std::mem::take(&mut self.signs);
        let (items, rims): (Vec<Item>, Vec<bool>) = signs.boards.into_iter().unzip();
        let mut boards = lists(&items);
        let rims: PackedFloat32Array = rims.iter().map(|r| f32::from(u8::from(*r))).collect();
        boards.set("rims", &rims);
        let v = |a: [f32; 3]| Vector3::new(a[0], a[1], a[2]);
        let mut letters = VarDictionary::new();
        let transforms: Array<Transform3D> = (signs.letters.iter())
            .map(|l| Transform3D::new(Basis::from_cols(v(l.x), v(l.y), v(l.z)), v(l.at)))
            .collect();
        let colors: PackedInt32Array = signs.letters.iter().map(|l| l.color as i32).collect();
        let uvs: PackedColorArray = (signs.letters.iter())
            .map(|l| Color::from_rgba(l.uv[0], l.uv[1], l.uv[2], l.uv[3]))
            .collect();
        letters.set("transforms", &transforms);
        letters.set("colors", &colors);
        letters.set("uvs", &uvs);
        let mut lamps = VarDictionary::new();
        let points: PackedVector3Array = signs.lamps.iter().map(|l| v(l.0)).collect();
        let colors: PackedInt32Array = signs.lamps.iter().map(|l| l.1 as i32).collect();
        lamps.set("points", &points);
        lamps.set("colors", &colors);
        let mut out = VarDictionary::new();
        out.set("boards", &boards);
        out.set("letters", &letters);
        out.set("pools", &lists(&signs.pools));
        out.set("lamps", &lamps);
        out
    }
}
