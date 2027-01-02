//! Places the car nodes and fills the light batches ([`TrafficSimNative`]): GDScript only
//! follows up on the few cars whose details (wheels, dents) can be seen.
//! All positions are in the frame of the `VehicleTraffic` node.

use godot::classes::{MultiMesh, Node3D};
use godot::prelude::*;

use super::road::RoadGrid;
use super::traffic_node::{STRIDE, TrafficSimNative};

/// Floats per instance with colour and custom data.
const FLOATS: usize = 20;

/// What the display knows about one car.
struct Shown {
    node: Gd<Node3D>,
    /// Low beam box and tail light spot in the car frame.
    beam: Transform3D,
    rear: Transform3D,
    /// Half spacing of the headlamps (m).
    lamps: f32,
    /// Bent rear section: frame of the tail light instead of the car's.
    tail: Option<Transform3D>,
}

/// Colours and strengths of the two light batches.
#[derive(Default)]
struct Style {
    head: Color,
    tail: Color,
    /// Beam energy and opacity; tail energy normal and braking, tail opacity.
    data: [f32; 5],
}

#[derive(Default)]
pub(super) struct Show {
    cars: Vec<Shown>,
    style: Style,
}

/// Where the lamps of one car are, in the frame of the traffic node.
pub(super) struct Lamps {
    pub at: Transform3D,
    /// Frame of a bent rear section.
    pub tail: Option<Transform3D>,
    pub half: f32,
    pub front: f32,
    pub rear: f32,
}

impl Show {
    pub(super) fn head_color(&self) -> [f32; 3] {
        let c = self.style.head.srgb_to_linear();
        [c.r, c.g, c.b]
    }

    pub(super) fn lamps(&self) -> impl Iterator<Item = Lamps> {
        self.cars.iter().map(|c| {
            let (beam, rear) = (&c.beam, &c.rear);
            Lamps {
                at: c.node.get_transform(),
                tail: c.tail,
                half: c.lamps,
                front: beam.origin.z - beam.basis.col_c().length() * 0.5,
                rear: -rear.origin.z - rear.basis.col_c().length() * 0.5,
            }
        })
    }

    pub(super) fn remove(&mut self, i: usize) {
        if i < self.cars.len() {
            self.cars.remove(i);
        }
    }
}

#[godot_api(secondary)]
impl TrafficSimNative {
    /// The node of the next car (same order as `spawn`), with its low beam box, its tail light
    /// spot (car frame) and the half spacing of its headlamps.
    #[func]
    fn attach(&mut self, node: Gd<Node3D>, beam: Transform3D, rear: Transform3D, lamps: f32) {
        self.show.cars.push(Shown {
            node,
            beam,
            rear,
            lamps,
            tail: None,
        });
    }

    /// Moves the nodes to `state` (from [`Self::state`]), leaning by `tilts` (pitch and roll per
    /// car, may be empty). Returns the cars GDScript has to follow
    /// up on: within `reach` of `eye`, damaged, or without a road surface to stand on.
    #[func]
    fn place(
        &mut self,
        state: PackedFloat32Array,
        tilts: PackedFloat32Array,
        eye: Vector3,
        reach: f32,
    ) -> PackedInt32Array {
        let tilts = tilts.as_slice();
        let mut out = Vec::new();
        let rows = state.as_slice().as_chunks::<STRIDE>().0.iter();
        for (i, (s, car)) in rows.zip(&mut self.show.cars).enumerate() {
            let (moved, standing) = (s[7] >= 0.5, !s[10].is_nan());
            if moved && standing {
                let at = Vector3::new(s[0], s[10], s[2]);
                let lean = tilts.get(i * 2..i * 2 + 2).unwrap_or(&[0.0, 0.0]);
                let turn = Vector3::new(s[11] + lean[0], s[9], s[12] + lean[1]);
                let basis = Basis::from_euler(EulerOrder::YXZ, turn);
                car.node.set_transform(Transform3D::new(basis, at));
            }
            let near = eye.distance_to(Vector3::new(s[0], s[1], s[2])) <= reach;
            if near || s[14] > 0.0 || (moved && !standing) {
                out.push(i as i32);
            }
        }
        PackedInt32Array::from(out)
    }

    /// Starts taking the road surface cell by cell; until [`Self::finish_road`] GDScript poses
    /// the cars. `offset` as in `set_road`.
    #[func]
    fn open_road(&mut self, offset: f64) {
        if let Some(sim) = self.sim.as_mut() {
            sim.road = RoadGrid::opened();
            sim.road_offset = offset;
        }
    }

    /// Replaces the road surface of cell `at` (`size` m wide), also after a change.
    #[func]
    fn set_road_cell(
        &mut self,
        at: Vector2i,
        size: f64,
        verts: PackedVector3Array,
        indices: PackedInt32Array,
    ) {
        if let Some(sim) = self.sim.as_mut() {
            let v: Vec<[f32; 3]> = verts.as_slice().iter().map(|p| [p.x, p.y, p.z]).collect();
            sim.road
                .set_cell([at.x, at.y], size, &v, indices.as_slice());
        }
    }

    #[func]
    fn finish_road(&mut self) {
        if let Some(sim) = self.sim.as_mut() {
            sim.road.open = false;
        }
    }

    /// See [`RoadGrid::level_below`]; NAN too while the surface is still being filled.
    #[func]
    fn level_below(&self, at: Vector2, near: f64) -> f64 {
        match self.sim.as_ref() {
            Some(s) if !s.road.is_empty() => s.road.level_below(at.x as f64, at.y as f64, near),
            _ => f64::NAN,
        }
    }

    /// Activity level per car: 0 within `full` m of `eye` or (on the ground) of one of `others`,
    /// else 1.
    /// Also tells where the players are, so that no car vanishes beside them ([`super::jams`]).
    #[func]
    fn grade(&mut self, eye: Vector3, others: PackedVector3Array, full: f32) -> PackedByteArray {
        if let Some(sim) = self.sim.as_mut() {
            sim.jams.eye = eye.is_finite().then_some([eye.x, eye.z]);
            sim.jams.others = others.as_slice().iter().map(|o| [o.x, o.z]).collect();
            if sim.jams.eye.is_none() {
                crate::sim::jams::watch_beside(sim);
            }
        }
        let close = |p: Vector3| {
            eye.distance_to(p) < full
                || (others.as_slice().iter())
                    .any(|o| Vector2::new(o.x - p.x, o.z - p.z).length() < full)
        };
        (self.show.cars.iter())
            .map(|c| !close(c.node.get_position()) as u8)
            .collect()
    }

    /// Cars inside all camera `planes` or near another player do not jump
    /// (`LaneDriver.watched`).
    #[func]
    fn watch(&mut self, planes: Array<Plane>) {
        let planes: Vec<Plane> = planes.iter_shared().collect();
        let Some(sim) = self.sim.as_mut() else {
            return;
        };
        for (d, c) in sim.drivers.iter_mut().zip(&self.show.cars) {
            let p = c.node.get_position();
            d.watched =
                planes.iter().all(|k| k.normal.dot(p) <= k.d) || sim.jams.beside([p.x, p.z]);
        }
    }

    /// Frame of the tail light of car `i` when its rear section is bent.
    #[func]
    fn set_tail(&mut self, i: i64, frame: Transform3D) {
        if let Some(c) = self.show.cars.get_mut(i as usize) {
            c.tail = Some(frame);
        }
    }

    /// Colours of the low beam and the tail light; `data`: beam energy and opacity, tail energy
    /// normal and braking, tail opacity.
    #[func]
    fn style_lights(&mut self, head: Color, tail: Color, data: PackedFloat32Array) {
        let mut style = Style {
            head,
            tail,
            ..Default::default()
        };
        for (to, from) in style.data.iter_mut().zip(data.as_slice()) {
            *to = *from;
        }
        self.show.style = style;
    }

    /// Fills the two light batches with one instance per car; `frame` leads from the traffic
    /// node into theirs.
    #[func]
    fn lights(
        &self,
        state: PackedFloat32Array,
        mut beams: Gd<MultiMesh>,
        mut tails: Gd<MultiMesh>,
        frame: Transform3D,
    ) {
        let n = self.show.cars.len();
        let style = &self.show.style;
        let [energy, opacity, plain, brake, rear_opacity] = style.data;
        let mut front = Vec::with_capacity(n * FLOATS);
        let mut back = Vec::with_capacity(n * FLOATS);
        let rows = state.as_slice().as_chunks::<STRIDE>().0.iter();
        for (i, (s, car)) in rows.zip(&self.show.cars).enumerate() {
            let at = car.node.get_transform();
            let on = if self.dark(i, at.origin) { 0.0 } else { 1.0 };
            let beam = frame * at * car.beam;
            push(
                &mut front,
                beam,
                style.head,
                [energy * on, 0.0, opacity * on, car.lamps],
            );
            let tail = car.tail.unwrap_or_else(|| {
                let yaw = s[3].atan2(s[4]);
                Transform3D::new(Basis::from_axis_angle(Vector3::UP, yaw), at.origin)
            });
            let glow = if s[6] > 0.5 { brake } else { plain };
            let data = [glow * on, 0.0, rear_opacity * on, 0.0];
            push(&mut back, frame * tail * car.rear, style.tail, data);
        }
        for (mm, buffer) in [(&mut beams, front), (&mut tails, back)] {
            let count = (buffer.len() / FLOATS) as i32;
            if mm.get_instance_count() != count {
                mm.set_instance_count(count);
            }
            if count > 0 {
                mm.set_buffer(&PackedFloat32Array::from(buffer));
            }
        }
    }
}

/// One instance as the MultiMesh buffer expects it: 3×4 rows, colour, custom data.
fn push(out: &mut Vec<f32>, t: Transform3D, color: Color, data: [f32; 4]) {
    for (row, o) in (t.basis.rows.iter()).zip([t.origin.x, t.origin.y, t.origin.z]) {
        out.extend_from_slice(&[row.x, row.y, row.z, o]);
    }
    out.extend_from_slice(&[color.r, color.g, color.b, color.a]);
    out.extend_from_slice(&data);
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn an_instance_is_written_row_by_row() {
        let mut out = Vec::new();
        let basis = Basis::from_scale(Vector3::new(2.0, 3.0, 4.0));
        let t = Transform3D::new(basis, Vector3::new(5.0, 6.0, 7.0));
        push(
            &mut out,
            t,
            Color::from_rgb(0.1, 0.2, 0.3),
            [8.0, 0.0, 9.0, 1.0],
        );
        assert_eq!(out.len(), FLOATS);
        assert_eq!(out[..4], [2.0, 0.0, 0.0, 5.0]);
        assert_eq!(out[8..12], [0.0, 0.0, 4.0, 7.0]);
        assert_eq!(out[15..17], [1.0, 8.0]);
    }
}
