//! Godot interface of the interior logic.

use godot::prelude::*;

use super::furnish::furnish;
use super::grid::Grid;
use super::grundriss;
use super::layout::Plan;
use super::nutzung;
use super::wandfenster;
use super::wohnung;

fn rect4(rect: Rect2) -> [f64; 4] {
    let (p, s) = (rect.position, rect.size);
    [
        f64::from(p.x),
        f64::from(p.y),
        f64::from(p.x + s.x),
        f64::from(p.y + s.y),
    ]
}

fn v3(v: [f64; 3]) -> Vector3 {
    Vector3::new(v[0] as f32, v[1] as f32, v[2] as f32)
}

fn offer(a: &wohnung::Adresse) -> VarDictionary {
    let z = wohnung::zuschnitt(a);
    let e = wohnung::eigner(a);
    vdict! {
        "adresse" => &GString::from(a.text().as_str()),
        "stock" => a.stock,
        "nr" => a.nr,
        "name" => &GString::from(z.name().as_str()),
        "zimmer" => z.zimmer as i64,
        "flaeche" => z.flaeche(),
        "preis" => wohnung::preis(a),
        "miete" => wohnung::miete(a),
        "besitzer" => &GString::from(e.besitzer.as_str()),
        "firma" => e.firma,
        "stand" => e.stand,
        "mieter" => &GString::from(e.mieter.as_str()),
        "zu_verkaufen" => e.zu_verkaufen(),
        "stil" => &GString::from(z.stil.name()),
    }
}

/// {wall (0 entrance, 1 x = width, 2 back, 3 x = 0), along: Vector2 (from, to on the plan's x or
/// z), heights: Vector2, bars: Vector2i, door, arch}
fn window(p: &wandfenster::Platz) -> VarDictionary {
    let v2 = |v: [f64; 2]| Vector2::new(v[0] as f32, v[1] as f32);
    vdict! {
        "wall" => p.wand as i64,
        "along" => v2(p.lage),
        "heights" => v2(p.hoehe),
        "bars" => Vector2i::new(p.sprossen[0] as i32, p.sprossen[1] as i32),
        "door" => p.tuer,
        "arch" => p.bogen,
    }
}

/// Static interface (`ClassDB.class_call_static`). `rect` is the outline in xz.
#[derive(GodotClass)]
#[class(no_init, base = RefCounted)]
pub struct InteriorPlanNative;

#[godot_api]
impl InteriorPlanNative {
    /// {blocks: PackedVector3Array (min, max per box), roles: PackedInt32Array,
    /// lights: PackedVector3Array, door_x, has_lift, lift: Vector3}.
    #[func]
    fn floor(rect: Rect2, door_x: f64, floors: i64, height: f64, index: i64) -> VarDictionary {
        let plan = Plan {
            rect: rect4(rect),
            door_x,
            floors: floors.max(1),
            height,
        };
        let floor = plan.floor(index);
        let mut blocks = PackedVector3Array::new();
        let mut roles = PackedInt32Array::new();
        for b in &floor.blocks {
            blocks.push(v3(b.min));
            blocks.push(v3(b.max));
            roles.push(b.role as i32);
        }
        let lights: PackedVector3Array = floor.lights.iter().map(|&l| v3(l)).collect();
        let lift = plan.lift();
        let at = lift.unwrap_or_default();
        vdict! {
            "blocks" => &blocks,
            "roles" => &roles,
            "lights" => &lights,
            "door_x" => plan.door(),
            "has_lift" => lift.is_some(),
            "lift" => v3([at[0], 0.0, at[1]]),
        }
    }

    /// Apartment doors of floor `index`: Array of {nr, pos: Vector3, rein: Vector3, breite, tiefe}.
    #[func]
    fn units(rect: Rect2, door_x: f64, floors: i64, height: f64, index: i64) -> VarArray {
        let plan = Plan {
            rect: rect4(rect),
            door_x,
            floors: floors.max(1),
            height,
        };
        plan.units(index)
            .iter()
            .map(|u| {
                vdict! {
                    "nr" => u.nr,
                    "pos" => v3([u.pos[0], 0.0, u.pos[1]]),
                    "rein" => v3([u.inward[0], 0.0, u.inward[1]]),
                    "breite" => u.width,
                    "tiefe" => u.depth,
                }
                .to_variant()
            })
            .collect()
    }

    /// What is known of apartment `address` without a server: {adresse, stock, nr, name,
    /// zimmer, flaeche, preis, miete, besitzer, firma, stand, mieter, zu_verkaufen, stil};
    /// {} for a bad address.
    #[func]
    fn flat_offer(address: GString) -> VarDictionary {
        wohnung::adresse(&address.to_string()).map_or_else(VarDictionary::new, |a| offer(&a))
    }

    /// Whether house or model `house` has apartments to rent, buy or live in (hotels, the
    /// hospital, town halls and the Broadway blocks have none).
    #[func]
    fn has_flats(house: GString) -> bool {
        nutzung::hat_wohnungen(&house.to_string())
    }

    /// Offers of all apartments of `house`; `counts[floor]` = doors on that floor.
    #[func]
    fn house_offers(house: GString, counts: PackedInt32Array) -> VarArray {
        let mut out = VarArray::new();
        // A whole house: one count, minus its storeys.
        if let [levels @ ..=-1] = counts.as_slice() {
            if let Some(a) = wohnung::adresse(&format!("{house}#0.{}", -levels)) {
                out.push(&offer(&a).to_variant());
            }
            return out;
        }
        for (stock, n) in counts.as_slice().iter().enumerate() {
            for nr in 1..=i64::from(*n) {
                let text = format!("{house}#{stock}.{nr}");
                if let Some(a) = wohnung::adresse(&text) {
                    out.push(&offer(&a).to_variant());
                }
            }
        }
        out
    }

    /// Plan of apartment `address`, at least `min_size` (width, depth):
    /// {blocks, roles, lights, rooms: Array of {name, rect: Rect2}, size: Vector3, door_x,
    /// stil, openings: Array of {pos: Vector3, breite, wand} (doorways between the rooms),
    /// windows: Array of [`window`]}.
    #[func]
    fn flat(address: GString, min_size: Vector2) -> VarDictionary {
        let Some(a) = wohnung::adresse(&address.to_string()) else {
            return VarDictionary::new();
        };
        let g = grundriss::plan(
            &wohnung::zuschnitt(&a),
            f64::from(min_size.x),
            f64::from(min_size.y),
        );
        let mut blocks = PackedVector3Array::new();
        let mut roles = PackedInt32Array::new();
        for b in &g.blocks {
            blocks.push(v3(b.min));
            blocks.push(v3(b.max));
            roles.push(b.role as i32);
        }
        let lights: PackedVector3Array = g.lights.iter().map(|&l| v3(l)).collect();
        let rooms: VarArray = g
            .raeume
            .iter()
            .map(|r| {
                let rect = Rect2::new(
                    Vector2::new(r.rect[0] as f32, r.rect[1] as f32),
                    Vector2::new(
                        (r.rect[2] - r.rect[0]) as f32,
                        (r.rect[3] - r.rect[1]) as f32,
                    ),
                );
                vdict! {
                    "name" => &GString::from(r.name),
                    "rect" => rect,
                    "ebene" => r.ebene as i64,
                }
                .to_variant()
            })
            .collect();
        let openings: VarArray = g
            .oeffnungen
            .iter()
            .map(|o| {
                vdict! { "pos" => v3(o.pos), "breite" => o.breite, "wand" => o.wand }.to_variant()
            })
            .collect();
        let windows: VarArray = g.fenster.iter().map(|p| window(p).to_variant()).collect();
        let zuschnitt = wohnung::zuschnitt(&a);
        vdict! {
            "windows" => &windows,
            "blocks" => &blocks,
            "roles" => &roles,
            "lights" => &lights,
            "rooms" => &rooms,
            "size" => v3([g.breite, g.hoehe * g.etagen as f64, g.tiefe]),
            "door_x" => g.tuer_x,
            "openings" => &openings,
            "stil" => zuschnitt.stil as i64,
            "etagen" => g.etagen as i64,
            "ebene" => g.hoehe,
        }
    }

    /// Array of {part, pos: Vector2 (xz), turns, size: Vector2, height}.
    #[func]
    fn furnish(rect: Rect2, door_x: f64, pub_room: bool) -> VarArray {
        furnish(rect4(rect), door_x, pub_room)
            .iter()
            .map(|p| {
                vdict! {
                    "part" => &GString::from(p.part),
                    "pos" => Vector2::new(p.x as f32, p.z as f32),
                    "turns" => p.turns,
                    "size" => Vector2::new(p.size[0] as f32, p.size[1] as f32),
                    "height" => p.height,
                }
                .to_variant()
            })
            .collect()
    }
}

/// Grid over door positions; ids are the order of insertion.
#[derive(GodotClass)]
#[class(init, base = RefCounted)]
pub struct InteriorGridNative {
    grid: Grid,
}

#[godot_api]
impl InteriorGridNative {
    #[func]
    fn insert(&mut self, id: i32, x: f64, z: f64) {
        self.grid.insert(id, x, z);
    }

    /// Ids within `radius`, nearest first.
    #[func]
    fn near(&self, x: f64, z: f64, radius: f64) -> PackedInt32Array {
        PackedInt32Array::from(self.grid.near(x, z, radius).as_slice())
    }
}
