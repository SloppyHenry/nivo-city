//! Neon on the houses of the city: finds roof edges, wall edges and free walls on the building
//! models and dresses every house with tubes, signs and billboards. `CityNeon`
//! (`src/world/city/city_neon.gd`) draws the result.

mod config;
mod depth;
mod lettering;
mod letters;
mod panes;
mod plan;
mod shops;
mod shops_node;
#[cfg(test)]
mod shops_tests;
mod sign_place;
mod spots;
#[cfg(test)]
mod tests;

#[cfg(test)]
pub use config::Config;
use depth::Tri;
use godot::prelude::*;
use plan::{House, Item, Model, Pictures};
use shops::Letter;
use spots::{STRIDE, Spot};

/// Collects the surfaces of one building model and finds its places for neon.
#[derive(GodotClass)]
#[class(init, base = RefCounted)]
pub struct NeonModelNative {
    tris: Vec<Tri>,
}

#[godot_api]
impl NeonModelNative {
    /// Adds a surface. The emission strength is `energy`, or per vertex the alpha of `colors`
    /// times `energy` if there are colors.
    #[func]
    fn add(
        &mut self,
        verts: PackedVector3Array,
        indices: PackedInt32Array,
        colors: PackedColorArray,
        energy: f32,
    ) {
        let (verts, colors) = (verts.as_slice(), colors.as_slice());
        let mut push = |t: [usize; 3]| {
            let Some(p) = t
                .iter()
                .map(|i| verts.get(*i).map(|v| [v.x, v.y, v.z]))
                .collect::<Option<Vec<_>>>()
            else {
                return;
            };
            let share = colors.get(t[0]).map_or(1.0, |c| c.a);
            self.tris.push(Tri {
                p: [p[0], p[1], p[2]],
                energy: energy * share,
            });
        };
        if indices.is_empty() {
            (0..verts.len() / 3).for_each(|k| push([k * 3, k * 3 + 1, k * 3 + 2]));
        } else {
            for t in indices.as_slice().as_chunks::<3>().0 {
                push(t.map(|i| usize::try_from(i).unwrap_or(usize::MAX)));
            }
        }
    }

    /// Neon area the model brings along (m²), then the places, [`STRIDE`] numbers each.
    /// For a shop also the room for the sign above its door; `lettering`: the model's own,
    /// `far`: corners of the triangles of its far stage.
    #[func]
    fn spots(&self, shop: bool, lettering: Aabb, far: PackedVector3Array) -> PackedFloat32Array {
        let (mut spots, lit) = spots::find(&self.tris);
        if shop {
            let far: Vec<Tri> = (far.as_slice().as_chunks::<3>().0.iter())
                .map(|t| Tri {
                    p: t.map(plain),
                    energy: 0.0,
                })
                .collect();
            let door = sign_place::room(&self.tris, letter_box(lettering), &spots);
            spots.extend(door.map(|d| sign_place::before_far(d, &far)));
            spots.extend(panes::find(&self.tris));
        }
        std::iter::once(lit)
            .chain(spots.iter().flat_map(Spot::write))
            .collect()
    }
}

/// Static interface for the neon of a whole city.
#[derive(GodotClass)]
#[class(no_init, base = RefCounted)]
pub struct CityNeonNative;

#[godot_api]
impl CityNeonNative {
    /// `config`: JSON text (`Config`); `motifs` and `letters` as in `ShopSignsNative.setup`. Models by index with their
    /// spots ([`NeonModelNative::spots`]) and footprints; houses by index of their model.
    /// Result: per kind (tubes, signs, pools) transforms, colors, motifs and phases, the
    /// letters as in `ShopSignsNative.take`, and the shop windows ([`panes::list`]).
    #[func]
    #[allow(clippy::too_many_arguments)]
    fn plan(
        config: GString,
        motifs: GString,
        letters: GString,
        english: bool,
        models: PackedStringArray,
        spots: Array<PackedFloat32Array>,
        feet: Array<Rect2>,
        house_models: PackedInt32Array,
        house_transforms: Array<Transform3D>,
        house_areas: PackedStringArray,
    ) -> VarDictionary {
        let cfg = serde_json::from_str(&config.to_string()).unwrap_or_else(|e| {
            godot_error!("city neon: config: {e}");
            config::Config::default()
        });
        let motifs: Vec<config::Motif> =
            serde_json::from_str(&motifs.to_string()).unwrap_or_else(|e| {
                godot_error!("city neon: motifs: {e}");
                Vec::new()
            });
        let letters = serde_json::from_str(&letters.to_string()).unwrap_or_else(|e| {
            godot_error!("city neon: letters: {e}");
            letters::Letters::default()
        });
        let pictures = Pictures {
            motifs,
            letters,
            english,
        };
        let models: Vec<Model> = models
            .as_slice()
            .iter()
            .zip(spots.iter_shared().zip(feet.iter_shared()))
            .map(|(key, (rows, foot))| read_model(key, rows.as_slice(), foot))
            .collect();
        let houses: Vec<House> = house_models
            .as_slice()
            .iter()
            .zip(
                house_transforms
                    .iter_shared()
                    .zip(house_areas.as_slice().iter()),
            )
            .filter(|(m, _)| (**m as usize) < models.len())
            .map(|(m, (xf, area))| House {
                model: *m as usize,
                at: plain(xf.origin),
                axes: [
                    plain(xf.basis.col_a()),
                    plain(xf.basis.col_b()),
                    plain(xf.basis.col_c()),
                ],
                area: area.to_string(),
            })
            .collect();
        let p = plan::plan(&cfg, &pictures, &models, &houses);
        let mut out = VarDictionary::new();
        for (name, items) in [
            ("tubes", &p.tubes),
            ("signs", &p.signs),
            ("pools", &p.pools),
        ] {
            out.set(name, &lists(items));
        }
        out.set("letters", &letter_list(&p.letters));
        out.set("panes", &panes::list(&models, &houses));
        out
    }
}

fn read_model(key: &GString, rows: &[f32], foot: Rect2) -> Model {
    let end = foot.end();
    Model {
        key: key.to_string(),
        lit: rows.first().copied().unwrap_or(0.0),
        spots: read_spots(rows),
        foot: [foot.position.x, end.x, foot.position.y, end.y],
    }
}

/// The places in the flat list of [`NeonModelNative::spots`].
fn read_spots(rows: &[f32]) -> Vec<Spot> {
    rows.get(1..)
        .unwrap_or(&[])
        .as_chunks::<STRIDE>()
        .0
        .iter()
        .filter_map(|r| Spot::read(r))
        .collect()
}

/// Lettering of a model as [`shops::Shop`] wants it; None without volume.
fn letter_box(b: Aabb) -> Option<[f32; 5]> {
    let (lo, hi) = (b.position, b.end());
    (hi.x > lo.x).then_some([lo.x, hi.x, lo.y, hi.y, -lo.z])
}

fn plain(v: Vector3) -> [f32; 3] {
    [v.x, v.y, v.z]
}

fn lists(items: &[Item]) -> VarDictionary {
    let v = |a: [f32; 3]| Vector3::new(a[0], a[1], a[2]);
    let transforms: Array<Transform3D> = items
        .iter()
        .map(|i| Transform3D::new(Basis::from_cols(v(i.x), v(i.y), v(i.z)), v(i.at)))
        .collect();
    let colors: PackedInt32Array = items.iter().map(|i| i.color as i32).collect();
    let motifs: PackedInt32Array = items.iter().map(|i| i.motif as i32).collect();
    let phases: PackedFloat32Array = items.iter().map(|i| i.phase).collect();
    let mut out = VarDictionary::new();
    out.set("transforms", &transforms);
    out.set("colors", &colors);
    out.set("motifs", &motifs);
    out.set("phases", &phases);
    out
}

/// Letters as lists: transforms, colors, places in the atlas.
fn letter_list(letters: &[Letter]) -> VarDictionary {
    let v = |a: [f32; 3]| Vector3::new(a[0], a[1], a[2]);
    let transforms: Array<Transform3D> = (letters.iter())
        .map(|l| Transform3D::new(Basis::from_cols(v(l.x), v(l.y), v(l.z)), v(l.at)))
        .collect();
    let colors: PackedInt32Array = letters.iter().map(|l| l.color as i32).collect();
    let uvs: PackedColorArray = (letters.iter())
        .map(|l| Color::from_rgba(l.uv[0], l.uv[1], l.uv[2], l.uv[3]))
        .collect();
    let mut out = VarDictionary::new();
    out.set("transforms", &transforms);
    out.set("colors", &colors);
    out.set("uvs", &uvs);
    out
}
