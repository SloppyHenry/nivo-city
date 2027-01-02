//! Godot binding: JSON text in, JSON text out.

use godot::prelude::*;
use serde::Deserialize;
use serde_json::{Value, json};

use super::aenderung::betroffen;
use super::fensterbild;
use super::lage::{Rund, Wasser};
use super::standort::{Klasse, Strassen, Wand, fassung, hat_wohnfassung, stamm};
use super::{
    MAX_TEXT, MAX_TEXT_SEITLICH, Wunsch, art, geschaefte, haus, innen, mit_geschaeft, pruefen,
};

#[derive(GodotClass)]
#[class(no_init, base = RefCounted)]
pub struct HouseKindNative;

#[godot_api]
impl HouseKindNative {
    /// Edge of [method picture_table] (texels).
    #[func]
    fn picture_edge() -> i64 {
        fensterbild::KANTE as i64
    }

    /// Texture data (four floats per texel) by which the building shader finds the pictures of
    /// the rooms of a shop. `houses`: x, z, first room and number of rooms of every shop.
    #[func]
    fn picture_table(houses: PackedVector4Array) -> PackedFloat32Array {
        let haeuser: Vec<[f32; 4]> = houses
            .as_slice()
            .iter()
            .map(|h| [h.x, h.y, h.z, h.w])
            .collect();
        fensterbild::tabelle(&haeuser).into()
    }

    /// "laden", "wohnhaus" or "sonderbau"; "" for models that are no houses.
    #[func]
    fn kind(model: GString) -> GString {
        let art = art(&model.to_string()).map(|a| json!(a));
        let name = art.as_ref().and_then(Value::as_str).unwrap_or_default();
        GString::from(name)
    }

    /// What the inside of `model` is like ([`innen`]); "" for models that are no houses.
    #[func]
    fn inside(model: GString) -> GString {
        GString::from(innen(&model.to_string()).unwrap_or_default())
    }

    /// Whether people live in flats of `model` ([`hat_wohnungen`]); not for models that are no houses.
    #[func]
    fn has_flats(model: GString) -> bool {
        let modell = model.to_string();
        art(&modell).is_some() && super::hat_wohnungen(&modell)
    }

    /// The house `model` with the changes of its map entry (JSON, "" = none); "" for models
    /// that are no houses.
    #[func]
    fn house(model: GString, changes: GString) -> GString {
        let wunsch = serde_json::from_str(&changes.to_string()).unwrap_or(Value::Null);
        let wunsch = Wunsch::deserialize(&wunsch).unwrap_or_default();
        let text = haus(&model.to_string(), &wunsch).map(|h| json!(h).to_string());
        GString::from(&text.unwrap_or_default())
    }

    /// The house `model` ("group/model@x,z") with the changes of its map entry as the crowd and
    /// the shops know it: "group/model", with "=business" where the place or the map chose it.
    #[func]
    fn named(model: GString, changes: GString) -> GString {
        let wunsch: Wunsch = serde_json::from_str(&changes.to_string()).unwrap_or_default();
        GString::from(&mit_geschaeft(&model.to_string(), &wunsch))
    }

    /// Businesses the places of a map give the shop `model`, its own first.
    #[func]
    fn choices(model: GString) -> PackedStringArray {
        let laden = super::DATEI.laeden.get(&model.to_string());
        let arten = laden
            .iter()
            .flat_map(|l| std::iter::once(&l.geschaeft).chain(&l.auswahl));
        arten.map(GString::from).collect()
    }

    /// What is wrong with the changes of a map entry (JSON); empty = fine.
    #[func]
    fn check(model: GString, changes: GString) -> PackedStringArray {
        let errors = match serde_json::from_str(&changes.to_string()) {
            Ok(v) => pruefen(&model.to_string(), &v),
            Err(e) => vec![e.to_string()],
        };
        errors.iter().map(GString::from).collect()
    }

    /// The model a map names: the shop of a home version, any other model itself.
    #[func]
    fn stem(model: GString) -> GString {
        GString::from(stamm(&model.to_string()))
    }

    /// Whether the shop `model` also exists as a home.
    #[func]
    fn has_home(model: GString) -> bool {
        hat_wohnfassung(&model.to_string())
    }

    /// Whether `model` may stand on or across a pedestrian zone.
    #[func]
    fn spans_lane(model: GString) -> bool {
        super::ueber_gassen(&model.to_string())
    }

    /// Longest text above the door (x) and on the upright sign (y) in characters.
    #[func]
    fn limits() -> Vector2i {
        Vector2i::new(MAX_TEXT as i32, MAX_TEXT_SEITLICH as i32)
    }

    /// All kinds of business as JSON object.
    #[func]
    fn businesses() -> GString {
        GString::from(&json!(geschaefte()).to_string())
    }
}

/// Which houses of a map are shops and which are homes ([`Strassen`]): add the streets, then ask
/// for every house.
#[derive(GodotClass)]
#[class(init, base = RefCounted)]
pub struct HousePlaceNative {
    strassen: Strassen,
}

#[godot_api]
impl HousePlaceNative {
    /// Street `name` of `class` (`StreetGraph.Class`) along `line` (xz).
    #[func]
    fn add_street(&mut self, class: i32, name: GString, line: PackedVector2Array) {
        if let Some(k) = Klasse::aus(class) {
            let linie: Vec<[f32; 2]> = line.as_slice().iter().map(|p| [p.x, p.y]).collect();
            self.strassen.dazu(k, &name.to_string(), &linie);
        }
    }

    /// Drawn square or roundabout.
    #[func]
    fn add_square(&mut self, center: Vector2, radius: f32) {
        self.strassen.plaetze.push(Rund {
            mitte: [center.x, center.y],
            radius,
        });
    }

    /// Water of the map: `cells` (1 = water) in rows of `cols`, `rivers` as five floats per
    /// point (x, z, width, depth, level).
    #[func]
    fn set_water(
        &mut self,
        cells: PackedByteArray,
        cols: i32,
        origin: Vector2,
        cell: f32,
        rivers: Array<PackedFloat32Array>,
    ) {
        let breite = usize::try_from(cols).unwrap_or(0);
        let mut wasser = Wasser::neu(cells.as_slice(), breite, [origin.x, origin.y], cell);
        for r in rivers.iter_shared() {
            let punkte = r.as_slice().as_chunks::<5>().0.iter();
            let punkte = punkte.map(|p| [p[0], p[1], p[2]]);
            wasser.fluss(&punkte.collect::<Vec<_>>());
        }
        self.strassen.wasser = wasser;
    }

    /// Squares with the edge `cell` (index x, z) in which houses may stand differently here than
    /// with `old`.
    #[func]
    fn changed_since(&self, old: Gd<HousePlaceNative>, cell: f32) -> PackedVector2Array {
        let orte = betroffen(&old.bind().strassen, &self.strassen, cell);
        (orte.iter().map(|o| Vector2::new(o.0 as f32, o.1 as f32))).collect()
    }

    /// Model that stands for the map entry `model` at `place`; `ground` = its rectangle (local
    /// xz, door towards -z), `changes` = JSON of the entry, "" = none.
    #[func]
    fn model_at(
        &self,
        model: GString,
        place: Transform3D,
        ground: Rect2,
        changes: GString,
    ) -> GString {
        let wunsch: Wunsch = serde_json::from_str(&changes.to_string()).unwrap_or_default();
        let wand = |x: f32, z: f32, hinaus: Vector3| {
            let (m, h) = (place * Vector3::new(x, 0.0, z), place.basis * hinaus);
            Wand {
                mitte: [m.x, m.z],
                hinaus: [h.x, h.z],
            }
        };
        let (von, bis) = (ground.position, ground.end());
        let mitte = ground.center();
        let laden = || {
            let links = wand(von.x, mitte.y, Vector3::LEFT);
            let rechts = wand(bis.x, mitte.y, Vector3::RIGHT);
            let vorn = wand(mitte.x, von.y, Vector3::FORWARD);
            let hinten = wand(mitte.x, bis.y, Vector3::BACK);
            self.strassen.laden(vorn, [links, rechts], hinten)
        };
        GString::from(&fassung(&model.to_string(), &wunsch, laden))
    }
}
