//! Places, residents and spawn spots of the crowd ([`CrowdSimNative`]).

use godot::prelude::*;

use super::crowd_node::CrowdSimNative;
use super::crowd_places;
use super::crowd_routine;
use super::crowd_visits;

#[godot_api(secondary)]
impl CrowdSimNative {
    /// Places people stop by: model names and `x, z, facing x, facing z` per model
    /// (buildings, street furniture, park pieces); unknown models are skipped.
    #[func]
    fn set_places(&mut self, models: PackedStringArray, data: PackedFloat32Array) {
        self.plan_places(models, data);
        self.use_places();
    }

    /// First half of [`Self::set_places`]: works out the places; [`Self::use_places`] follows
    /// (in a later frame), so that neither takes long.
    #[func]
    fn plan_places(&mut self, models: PackedStringArray, data: PackedFloat32Array) {
        let Some(c) = self.crowd.as_mut() else {
            return;
        };
        let names: Vec<String> = models.as_slice().iter().map(|m| m.to_string()).collect();
        let list = crowd_visits::places(&names, data.as_slice(), &c.graph);
        let list = super::crowd_roads::reachable(list, &c.graph, &c.way, &c.places.roads);
        self.planned_places = Some(list);
    }

    /// Second half: people leave the old places and live by the planned ones.
    #[func]
    fn use_places(&mut self) {
        let (Some(c), Some(list)) = (self.crowd.as_mut(), self.planned_places.take()) else {
            return;
        };
        for i in 0..c.walkers.len() {
            crowd_visits::cancel(c, i);
        }
        super::wishes::drop_rides(c);
        let rain = c.places.rain;
        let roads = std::mem::take(&mut c.places.roads);
        c.places = crowd_places::Places::new(list, &c.graph, c.places.hours);
        c.places.rain = rain;
        c.places.roads = roads;
        // New map or city changed: homes and jobs anew from what stands there now.
        crowd_routine::assign(c, 0..c.walkers.len());
    }

    /// Gives about `share` (0..1) of the people a home, a job and a day plan; returns how many.
    #[func]
    fn make_residents(&mut self, share: f32) -> i64 {
        self.crowd
            .as_mut()
            .map_or(0, |c| crowd_routine::make_residents(c, share) as i64)
    }

    /// Per person: routine index (-1 = passer-by), current place (-1 = walking around).
    #[func]
    fn resident_info(&self) -> PackedInt32Array {
        let mut out = Vec::new();
        if let Some(c) = self.crowd.as_ref() {
            for w in &c.walkers {
                let r = w.resident.as_ref();
                out.push(r.map_or(-1, |r| r.routine as i32));
                out.push(r.map_or(-1, |r| r.place));
            }
        }
        PackedInt32Array::from(out)
    }

    /// Time of day the people live by (h).
    #[func]
    fn hours(&self) -> f32 {
        self.crowd.as_ref().map_or(0.0, |c| c.places.hours)
    }

    /// Venues within `radius` of `at` short of people in front: index, x, z per place.
    #[func]
    fn short_venues(&self, at: Vector2, radius: f32) -> PackedFloat32Array {
        let Some(c) = self.crowd.as_ref() else {
            return PackedFloat32Array::new();
        };
        let short = c.short_venues([at.x, at.y], radius).into_iter();
        let row = |k: usize| [k as f32, c.places.list[k].spot[0], c.places.list[k].spot[1]];
        PackedFloat32Array::from_iter(short.flat_map(row))
    }

    /// Person `i` becomes a guest in front of place `k` ([`super::crowd_guests`]).
    #[func]
    fn bring_guest(&mut self, i: i64, k: i64, from: i32, seen: bool) -> bool {
        self.crowd
            .as_mut()
            .is_some_and(|c| c.bring_guest(i as usize, k as usize, from, seen))
    }

    /// Time of day in hours: shops by day, pubs at night.
    #[func]
    fn set_hours(&mut self, hours: f32) {
        if let Some(c) = self.crowd.as_mut() {
            c.places.set_hours(hours, &c.graph);
        }
    }

    /// Number of known places (for tests and measurements).
    #[func]
    fn place_count(&self) -> i64 {
        self.crowd
            .as_ref()
            .map_or(0, |c| c.places.list.len() as i64)
    }

    /// Per place kind (order of `Kind`): number of places, then people at them now.
    #[func]
    fn place_stats(&self) -> PackedInt32Array {
        const KINDS: usize = crowd_places::Kind::Club as usize + 1;
        let mut out = vec![0; KINDS * 2];
        if let Some(c) = self.crowd.as_ref() {
            for p in &c.places.list {
                out[p.kind as usize] += 1;
                out[KINDS + p.kind as usize] += p.users as i32;
            }
        }
        PackedInt32Array::from(out)
    }

    /// Every place as kind, spot x, spot z (for measurements).
    #[func]
    fn place_spots(&self) -> PackedFloat32Array {
        let mut out = Vec::new();
        if let Some(c) = self.crowd.as_ref() {
            for p in &c.places.list {
                out.extend_from_slice(&[p.kind as u8 as f32, p.spot[0], p.spot[1]]);
            }
        }
        PackedFloat32Array::from(out)
    }

    /// One of `spots` (sidewalk nodes), busy ones much more likely: where people reappear.
    #[func]
    fn pick_spot(&mut self, spots: PackedInt32Array) -> i32 {
        let Some(c) = self.crowd.as_mut() else {
            return -1;
        };
        c.pick_busy(spots.as_slice())
    }

    /// A start node for a new person: anywhere, busy ones much more likely.
    #[func]
    fn spawn_node(&mut self) -> i32 {
        let Some(c) = self.crowd.as_mut() else {
            return -1;
        };
        let all: Vec<i32> = (0..c.graph.nodes.len() as i32).collect();
        c.pick_busy(&all)
    }
}
