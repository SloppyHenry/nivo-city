//! Godot binding: `AmbienceNative` collects the map shapes, builds the sound grid and
//! hands GDScript the layer gains, events and car voices.

use godot::prelude::*;

use super::{
    Context, EventClock, Fader, Kind, LAYERS, Place, Sample, Season, SoundGrid, assign_voices,
    target_gains,
};

/// Grid cell edge in metres.
const CELL: f32 = 10.0;
/// Margin around the map shapes (m).
const MARGIN: f32 = 150.0;
/// Radius of the listener's surroundings (m): the width of a soft district border.
const RADIUS: f32 = 70.0;

pub(super) enum Shape {
    Area(Vec<(f32, f32)>, Kind),
    Water(Vec<(f32, f32)>),
    Green(Vec<(f32, f32)>),
    WaterLine(Vec<(f32, f32)>, f32),
    BusyLine(Vec<(f32, f32)>, f32),
    RailLine(Vec<(f32, f32)>, f32),
    Point(f32, f32, bool, bool),
}

/// District ambience of one map (see the module docs).
#[derive(GodotClass)]
#[class(init, base = RefCounted)]
pub struct AmbienceNative {
    shapes: Vec<Shape>,
    grid: Option<SoundGrid>,
    fader: Fader,
    events: EventClock,
    last: Option<(Sample, Context)>,
}

fn pts(p: &PackedVector2Array) -> Vec<(f32, f32)> {
    p.as_slice().iter().map(|v| (v.x, v.y)).collect()
}

#[godot_api]
impl AmbienceNative {
    /// A map area (district) by name with its outline.
    #[func]
    fn add_area(&mut self, name: GString, outline: PackedVector2Array) {
        self.shapes.push(Shape::Area(
            pts(&outline),
            Kind::from_name(&name.to_string()),
        ));
    }

    /// Water surface (lake, canal) as an outline.
    #[func]
    fn add_water(&mut self, outline: PackedVector2Array) {
        self.shapes.push(Shape::Water(pts(&outline)));
    }

    /// Green space as an outline.
    #[func]
    fn add_green(&mut self, outline: PackedVector2Array) {
        self.shapes.push(Shape::Green(pts(&outline)));
    }

    /// River, main road or track as a line with half width `half` (m).
    #[func]
    fn add_line(&mut self, what: GString, line: PackedVector2Array, half: f32) {
        let l = pts(&line);
        self.shapes.push(match what.to_string().as_str() {
            "wasser" => Shape::WaterLine(l, half),
            "gleis" => Shape::RailLine(l, half),
            _ => Shape::BusyLine(l, half),
        });
    }

    /// Single water or green points (cells of a height field).
    #[func]
    fn add_points(&mut self, points: PackedVector2Array, water: bool) {
        for p in points.as_slice() {
            self.shapes.push(Shape::Point(p.x, p.y, water, !water));
        }
    }

    /// Water and forest cells of a height field (`origin`, `cols` and edge `cell`): water
    /// where `water` is set or the height lies below `sea`, green where `soil == forest`.
    #[func]
    #[allow(clippy::too_many_arguments)]
    fn add_field(
        &mut self,
        origin: Vector2,
        cols: i64,
        cell: f32,
        water: PackedByteArray,
        heights: PackedFloat32Array,
        soil: PackedByteArray,
        sea: f32,
        forest: i64,
    ) {
        let cols = cols.max(1) as usize;
        let (w, h, s) = (water.as_slice(), heights.as_slice(), soil.as_slice());
        for (i, &height) in h.iter().enumerate() {
            let wet = w.get(i).is_some_and(|&v| v != 0) || height < sea;
            let green = s.get(i).is_some_and(|&v| i64::from(v) == forest);
            if wet || green {
                let x = origin.x + ((i % cols) as f32 + 0.5) * cell;
                let z = origin.y + ((i / cols) as f32 + 0.5) * cell;
                self.shapes.push(Shape::Point(x, z, wet, green && !wet));
            }
        }
    }

    /// Builds the grid from all shapes; without any area the whole map counts as downtown.
    #[func]
    fn build(&mut self) {
        self.grid = Some(build_grid(&self.shapes));
        self.shapes.clear();
    }

    /// Layer gains for the listener at (x, z) after `dt` seconds; `season` as in the weather
    /// settings, `place` 0 outside, 1 car, 2 indoors, 3 menu.
    #[func]
    #[allow(clippy::too_many_arguments)]
    fn update(
        &mut self,
        x: f32,
        z: f32,
        dt: f32,
        hours: f32,
        rain: f32,
        snow: f32,
        season: GString,
        place: i64,
    ) -> PackedFloat32Array {
        let ctx = Context {
            hours,
            rain,
            snow,
            season: Season::from_name(&season.to_string()),
            place: Place::from_index(place),
        };
        let sample = self.sample(x, z);
        let fast = self
            .last
            .as_ref()
            .is_some_and(|(_, c)| c.place != ctx.place);
        let target = target_gains(&sample, &ctx);
        self.last = Some((sample, ctx));
        PackedFloat32Array::from(&self.fader.step(&target, dt, fast)[..LAYERS])
    }

    /// Event that happens now as [index of [`super::Event`], gain of the place] or
    /// [-1, 0]; `roll` uniform 0..1 from the caller's RNG.
    #[func]
    fn next_event(&mut self, roll: f32, dt: f32) -> PackedFloat32Array {
        let hit = match &self.last {
            Some((s, c)) => self
                .events
                .pick(s, c, roll, dt)
                .map(|e| (e as i32 as f32, c.place.damping())),
            None => None,
        };
        let (index, gain) = hit.unwrap_or((-1.0, 0.0));
        PackedFloat32Array::from(&[index, gain][..])
    }

    /// Debug and tests: shares of the district kinds and flags at (x, z).
    #[func]
    fn sample_at(&self, x: f32, z: f32) -> VarDictionary {
        let s = self.sample(x, z);
        let mut d = VarDictionary::new();
        for (i, k) in s.kinds.iter().enumerate() {
            d.set(format!("{:?}", Kind::ALL[i]).to_lowercase(), *k);
        }
        d.set("water", s.water);
        d.set("green", s.green);
        d.set("busy", s.busy);
        d.set("rail", s.rail);
        d
    }

    /// Voice slots for the nearest moving cars (see [`assign_voices`]).
    #[func]
    fn voices(
        current: PackedInt32Array,
        positions: PackedVector2Array,
        speeds: PackedFloat32Array,
        listener: Vector2,
        reach: f32,
    ) -> PackedInt32Array {
        let out = assign_voices(
            current.as_slice(),
            &pts(&positions),
            speeds.as_slice(),
            (listener.x, listener.y),
            reach,
        );
        PackedInt32Array::from(&out[..])
    }
}

impl AmbienceNative {
    fn sample(&self, x: f32, z: f32) -> Sample {
        match &self.grid {
            Some(g) => g.sample(x, z, RADIUS),
            None => {
                let mut s = Sample::default();
                s.kinds[Kind::Downtown as usize] = 1.0;
                s
            }
        }
    }
}

/// The grid over all shapes (bounds plus margin), areas painted first-wins.
pub(super) fn build_grid(shapes: &[Shape]) -> SoundGrid {
    let (mut x0, mut z0, mut x1, mut z1) = (f32::MAX, f32::MAX, f32::MIN, f32::MIN);
    let mut grow = |x: f32, z: f32| {
        x0 = x0.min(x);
        z0 = z0.min(z);
        x1 = x1.max(x);
        z1 = z1.max(z);
    };
    let mut any_area = false;
    for s in shapes {
        match s {
            Shape::Area(p, _) => {
                any_area = true;
                p.iter().for_each(|&(x, z)| grow(x, z));
            }
            Shape::Water(p) | Shape::Green(p) => p.iter().for_each(|&(x, z)| grow(x, z)),
            Shape::WaterLine(p, _) | Shape::BusyLine(p, _) | Shape::RailLine(p, _) => {
                p.iter().for_each(|&(x, z)| grow(x, z))
            }
            Shape::Point(x, z, _, _) => grow(*x, *z),
        }
    }
    if x0 > x1 {
        (x0, z0, x1, z1) = (-500.0, -500.0, 500.0, 500.0);
    }
    let mut g = SoundGrid::new(x0 - MARGIN, z0 - MARGIN, x1 + MARGIN, z1 + MARGIN, CELL);
    if !any_area {
        g.paint_area(
            &[
                (x0 - MARGIN, z0 - MARGIN),
                (x1 + MARGIN, z0 - MARGIN),
                (x1 + MARGIN, z1 + MARGIN),
                (x0 - MARGIN, z1 + MARGIN),
            ],
            Kind::Downtown,
        );
    }
    for s in shapes {
        match s {
            Shape::Area(p, k) => g.paint_area(p, *k),
            Shape::Water(p) => g.paint_water(p),
            Shape::Green(p) => g.paint_green(p),
            Shape::WaterLine(p, h) => g.paint_water_line(p, *h),
            Shape::BusyLine(p, h) => g.paint_busy_line(p, *h),
            Shape::RailLine(p, h) => g.paint_rail_line(p, *h),
            Shape::Point(x, z, w, gr) => g.mark_point(*x, *z, *w, *gr),
        }
    }
    g
}
