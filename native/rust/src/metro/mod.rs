//! Subway building: stations, tracks as one smooth line, snapping, depth and undo. The
//! rules and shapes are plain Rust; only this file, `api_map` and `store` know Godot.

mod aboard;
mod alter;
mod api_map;
mod api_world;
mod bend;
mod check;
mod curve;
pub(crate) mod doc;
mod draw;
mod edit;
mod grow;
mod hall;
mod lead;
mod line;
mod mesh;
mod motion;
mod net;
mod profile;
mod read;
pub(crate) mod rooms;
mod route;
mod shafts;
mod shift;
mod snap;
mod store;
#[cfg(test)]
mod tests;
#[cfg(test)]
mod tests_feel;
#[cfg(test)]
mod tests_map;
#[cfg(test)]
mod tests_smooth;
#[cfg(test)]
mod tests_trains;
#[cfg(test)]
mod tests_world;
mod timetable;
mod tube;
mod view;
mod write;

use godot::prelude::*;

use edit::{Edit, Street};
use hall::Wish;
use line::Obstacle;
use mesh::Mesh;
use shift::What;
use snap::{Shape, Way};
use view::View;

#[derive(GodotClass)]
#[class(init, base = RefCounted)]
pub struct MetroNative {
    edit: Edit,
    view: View,
}

fn xz(p: Vector2) -> [f64; 2] {
    [f64::from(p.x), f64::from(p.y)]
}

fn to_v2(p: [f64; 2]) -> Vector2 {
    Vector2::new(p[0] as f32, p[1] as f32)
}

/// [kind, id, index, distance]: 1 station, 2 point, 3 track.
fn to_what(a: &PackedFloat64Array) -> Option<What> {
    let v = a.as_slice();
    let id = *v.get(1)? as u32;
    match v[0] as i32 {
        1 => Some(What::Station(id)),
        2 => Some(What::Point(id, *v.get(2)? as usize)),
        3 => Some(What::Track(id, *v.get(2)? as usize, *v.get(3)?)),
        _ => None,
    }
}

fn to_mesh(m: &Mesh, colors: &PackedColorArray) -> VarArray {
    let v3 = |p: &[f32; 3]| Vector3::new(p[0], p[1], p[2]);
    let paint = |i: &u8| colors.get(usize::from(*i)).unwrap_or(Color::WHITE);
    varray![
        &m.points.iter().map(v3).collect::<PackedVector3Array>(),
        &m.normals.iter().map(v3).collect::<PackedVector3Array>(),
        &m.paint.iter().map(paint).collect::<PackedColorArray>(),
        &PackedInt32Array::from(m.index.as_slice()),
    ]
}

#[godot_api]
impl MetroNative {
    /// `streets`: ax, az, bx, bz, half width each. `water`: ax, az, bx, bz, half width and
    /// highest rail top below it each.
    #[func]
    fn set_map(&mut self, streets: PackedFloat64Array, water: PackedFloat64Array) {
        let (s, w) = (streets.as_slice(), water.as_slice());
        self.edit.streets = s
            .as_chunks::<5>()
            .0
            .iter()
            .map(|c| Street {
                a: [c[0], c[1]],
                b: [c[2], c[3]],
                half: c[4],
            })
            .collect();
        self.edit.obstacles = w
            .as_chunks::<6>()
            .0
            .iter()
            .map(|c| Obstacle {
                a: [c[0], c[1]],
                b: [c[2], c[3]],
                half: c[4],
                top: c[5],
            })
            .collect();
    }

    /// Snapping: `true` pulls softly, `false` clicks into place with hysteresis.
    #[func]
    fn set_magnet(&mut self, on: bool) {
        self.edit.way = if on { Way::Magnet } else { Way::Click };
    }

    /// False if the station under the pointer has no free side.
    #[func]
    fn draw_start(&mut self, p: Vector2, radius: f64) -> bool {
        self.edit.draw_start(xz(p), radius)
    }

    #[func]
    fn draw_to(&mut self, p: Vector2, radius: f64, straight: bool, free: bool) {
        self.edit.draw_to(xz(p), radius, straight, free);
    }

    /// Fixes the shown point; true when the track is complete.
    #[func]
    fn draw_click(&mut self) -> bool {
        self.edit.draw_click()
    }

    #[func]
    fn draw_finish(&mut self) {
        self.edit.draw_finish();
    }

    #[func]
    fn draw_back(&mut self) -> bool {
        self.edit.draw_back()
    }

    #[func]
    fn is_drawing(&self) -> bool {
        self.edit.draft.is_some()
    }

    #[func]
    fn hall_to(&mut self, p: Vector2, radius: f64, len: f64, h: f64, link: bool, free: bool) {
        let wish = Wish { len, h, link, free };
        self.edit.hall_to(xz(p), radius, &wish);
    }

    #[func]
    fn hall_click(&mut self) {
        self.edit.hall_click();
    }

    /// What lies at `p`: [kind, id, index, distance] with kind 1 station, 2 point, 3 track.
    #[func]
    fn pick(&self, p: Vector2, radius: f64) -> PackedFloat64Array {
        let v = match self.edit.pick(xz(p), radius) {
            Some(What::Station(id)) => vec![1.0, f64::from(id), 0.0, 0.0],
            Some(What::Point(id, i)) => vec![2.0, f64::from(id), i as f64, 0.0],
            Some(What::Track(id, i, s)) => vec![3.0, f64::from(id), i as f64, s],
            None => Vec::new(),
        };
        PackedFloat64Array::from(v.as_slice())
    }

    /// Whether point `what` is the open end of its track.
    #[func]
    fn is_open_end(&self, what: PackedFloat64Array) -> bool {
        let Some(What::Point(id, i)) = to_what(&what) else {
            return false;
        };
        let own = self.edit.net.tracks.iter().find(|t| t.id == id);
        own.is_some_and(|t| (i == 0 && t.a.is_none()) || (i + 1 == t.points.len() && t.b.is_none()))
    }

    #[func]
    fn drag_start(&mut self, what: PackedFloat64Array, p: Vector2) {
        if let Some(w) = to_what(&what) {
            self.edit.drag_start(w, xz(p));
        }
    }

    #[func]
    fn drag_to(&mut self, p: Vector2, radius: f64, free: bool) {
        self.edit.drag_to(xz(p), radius, free);
    }

    #[func]
    fn drag_end(&mut self) {
        self.edit.drag_end();
    }

    /// Changes the depth; returns the new rail top (NAN = nothing there).
    #[func]
    fn sink(&mut self, what: PackedFloat64Array, by: f64) -> f64 {
        to_what(&what)
            .and_then(|w| self.edit.sink(w, by))
            .unwrap_or(f64::NAN)
    }

    #[func]
    fn delete(&mut self, what: PackedFloat64Array) {
        if let Some(w) = to_what(&what) {
            self.edit.delete(w);
        }
    }

    #[func]
    fn smooth(&mut self, track: u32) -> bool {
        self.edit.smooth(track)
    }

    /// Computes the current picture: keys of all pieces, stations (id, x, z, heading, rail
    /// top, length each), points (track, index, x, z, height, own height each) and figures.
    #[func]
    fn refresh(&mut self) -> VarDictionary {
        self.view = View::new(&self.edit);
        let v = &self.view;
        let keys: Vec<i64> = v.strips.iter().map(|s| s.key).collect();
        let halls: Vec<f64> = self
            .edit
            .shown
            .stations
            .iter()
            .flat_map(|s| [f64::from(s.id), s.x, s.z, s.h, s.y, s.len])
            .collect();
        let hit = self.edit.hit;
        let mut out = vdict! {
            "keys" => &PackedInt64Array::from(keys.as_slice()),
            "stations" => &PackedFloat64Array::from(halls.as_slice()),
            "points" => &PackedFloat64Array::from(v.points.as_flattened()),
            "track" => v.track,
            "length" => v.length,
            "radius" => v.radius,
            "grade" => v.grade,
            "blocked" => self.edit.blocked,
            "clash" => v.clash,
            "led" => self.edit.guide.led,
            "pos" => to_v2(hit.pos),
            "kind" => hit.target.map_or(0, |t| t.kind as i32),
        };
        if let Some(Shape::Line(a, b)) = hit.target.map(|t| t.shape) {
            out.set(
                "guide",
                &PackedVector2Array::from(&[to_v2(a), to_v2(b)][..]),
            );
        }
        out
    }

    /// Tunnel of piece `i` of the last [`refresh`]: [points, normals, colors, indices].
    #[func]
    fn tunnel(&self, i: i64, colors: PackedColorArray) -> VarArray {
        let at = self.view.strips.get(i as usize);
        to_mesh(&mesh::tunnel(at.map_or(&[], |s| &s.sections)), &colors)
    }

    /// Band on the street above piece `i`.
    #[func]
    fn ribbon(&self, i: i64, half: f64, y: f64, colors: PackedColorArray) -> VarArray {
        let at = self.view.strips.get(i as usize);
        to_mesh(
            &mesh::ribbon(at.map_or(&[], |s| &s.sections), half, y),
            &colors,
        )
    }

    /// Rail top of track `id` in the last [`refresh`] as (distance, height).
    #[func]
    fn profile(&self, id: u32) -> PackedVector2Array {
        let own = self.view.strips.iter().filter(|s| s.track == id);
        own.flat_map(|s| &s.sections)
            .map(|q| Vector2::new(q.s as f32, q.y as f32))
            .collect()
    }
}
