//! What the map editor asks beside building itself: stairs, advice, sizes.

use super::api_map::told;
use super::api_site::site_of;
use super::check::{Finding, check, place};
use super::doc::{Doc, Hall, TRAINS};
use super::hall::apart;
use super::line::bad_track;
use super::mend::headway_step;
use super::merge::new_hall;
use super::mouths::Mouth;
use super::net::Station;
use super::shafts::shafts;
use super::shift::{What, touches};
use super::words::words;
use super::{MetroNative, to_v2, xz};
use crate::underground::UndergroundNative;
use godot::prelude::*;

/// Longest name of a station or line.
const NAME: usize = 100;

fn from_what(w: What) -> [f64; 4] {
    match w {
        What::Station(id) => [1.0, f64::from(id), 0.0, 0.0],
        What::Point(id, i) => [2.0, f64::from(id), i as f64, 0.0],
        What::Track(id, i, s) => [3.0, f64::from(id), i as f64, s],
    }
}

#[godot_api(secondary)]
impl MetroNative {
    /// Like `set_map`; `others` holds what else lies below the ground (garages, cellars).
    #[func]
    fn set_surroundings(&mut self, map: VarDictionary, others: Option<Gd<UndergroundNative>>) {
        let mut site = site_of(&map);
        if let Some(o) = others {
            site.others.all.extend(o.bind().rooms.all.iter().cloned());
        }
        self.edit.site = site;
    }

    /// All places for stairs, eight numbers each: station, place 0..3 = a..d, x, y, z,
    /// `rotation.y`, what lies there (0 free, 1 roadway, 2 house, 3 water), 1 if used. With
    /// `changed` only those of the station the pointer changes right now.
    #[func]
    fn places(&self, changed: bool) -> PackedFloat64Array {
        let mut out = Vec::new();
        for s in &self.edit.shown.stations {
            if changed && self.edit.net.station(s.id) == Some(s) {
                continue;
            }
            for q in shafts(&self.hall_at(s)) {
                let mouth = match self.edit.site.mouth(&q) {
                    Mouth::Free => 0.0,
                    Mouth::Road => 1.0,
                    Mouth::House => 2.0,
                    Mouth::Water => 3.0,
                };
                let used = f64::from(u8::from(q.used));
                let (id, at) = (f64::from(s.id), q.place as f64);
                out.extend([id, at, q.x, q.y, q.z, q.turn, mouth, used]);
            }
        }
        PackedFloat64Array::from(out.as_slice())
    }

    /// What is wrong with the station the pointer shows: {text, advice, spot?}; {} if nothing.
    /// `reach` is how far a better place is looked for, 0 = not at all.
    #[func]
    fn trouble(&self, reach: f64) -> VarDictionary {
        let new = |s: &&Station| self.edit.net.station(s.id) != Some(*s);
        let Some(s) = self.edit.shown.stations.iter().find(new) else {
            return VarDictionary::new();
        };
        let hall = self.hall_at(s);
        let mut found: Vec<Finding> = Vec::new();
        place(&hall, &self.edit.site, &mut found);
        let doc = Doc {
            halls: vec![hall.clone()],
            ..Doc::default()
        };
        // Errors first, then hints.
        let all = found.iter().map(|f| words(&doc, f));
        let Some(w) = all.min_by_key(|w| !w.error) else {
            return VarDictionary::new();
        };
        // A station being placed has no name yet.
        let text = if self.edit.net.station(s.id).is_none() {
            w.text.replace(&format!("„{}“", hall.name), "Der Bahnhof")
        } else {
            w.text
        };
        let mut out = vdict! {
            "text" => text.as_str(), "advice" => w.advice, "error" => w.error
        };
        if reach > 0.0
            && let Some(q) = self.edit.site.next_spot(&self.edit.net, &hall, reach)
        {
            out.set("spot", to_v2([q.x, q.z]));
        }
        out
    }

    /// Gives station `id` a new length and turns it by `turn` rad; false if there is no room or
    /// a track could not follow.
    #[func]
    fn reshape(&mut self, id: u32, len: f64, turn: f64) -> bool {
        let mut net = self.edit.net.clone();
        let Some(mut s) = net.station(id).cloned() else {
            return false;
        };
        s.len = len;
        s.h = crate::alignment::fit::wrap(s.h + turn);
        s.y = self.edit.site.rail(&s);
        net.set_station(s.clone());
        let bad =
            |t: &super::net::Track| touches(t, id) && bad_track(&net, t, &self.edit.site) > 0.0;
        if apart(&net, &s, None) > 0.0 || net.tracks.iter().any(bad) {
            return false;
        }
        self.edit.commit(net);
        true
    }

    /// The map's subway after everything built and changed in this session, as JSON.
    #[func]
    fn stored(&mut self) -> GString {
        self.doc = self.doc.merged(&self.edit.net, &self.edit.site);
        GString::from(&self.doc.write().to_string())
    }

    /// What lies under the view ray from `from` along `dir`: like `pick`, then its height.
    #[func]
    fn pick_ray(&self, from: Vector3, dir: Vector3, radius: f64) -> PackedFloat64Array {
        let [f, d] = [from, dir].map(|v| [v.x, v.y, v.z].map(f64::from));
        if d[1].abs() < 1e-6 {
            return PackedFloat64Array::new();
        }
        let at = |y: f64| {
            let t = (y - f[1]) / d[1];
            [f[0] + d[0] * t, f[2] + d[2] * t]
        };
        let hit = self.view.pick(&self.edit.net.stations, &at, radius);
        let v = hit.map_or(Vec::new(), |(w, y)| {
            let mut v = from_what(w).to_vec();
            v.push(y);
            v
        });
        PackedFloat64Array::from(v.as_slice())
    }

    /// Track `id` for the long section, five numbers each: distance, rail top, surface, x, z.
    #[func]
    fn section(&self, id: u32) -> PackedFloat64Array {
        let own = self.view.strips.iter().filter(|s| s.track == id);
        let site = &self.edit.site;
        let row = |q: &super::line::Section| [q.s, q.y, site.surface(q.x, q.z), q.x, q.z];
        let all: Vec<f64> = own.flat_map(|s| &s.sections).flat_map(row).collect();
        PackedFloat64Array::from(all.as_slice())
    }

    /// Place on track `id` at distance `s` as `pick` gives it.
    #[func]
    fn place_at(&self, id: u32, s: f64) -> PackedFloat64Array {
        let what = self.view.place(id, s);
        PackedFloat64Array::from(
            what.map_or(Vec::new(), |w| from_what(w).to_vec())
                .as_slice(),
        )
    }

    #[func]
    fn hall_set(&mut self, id: u32, name: GString, wall: GString) -> bool {
        let Some(h) = self.doc.hall_mut(id) else {
            return false;
        };
        h.name = name.to_string().chars().take(NAME).collect();
        h.wall = wall.to_string();
        true
    }

    /// Opens or closes the stairs at `place` 0..3 of station `id`.
    #[func]
    fn exit_toggle(&mut self, id: u32, place: i64) -> bool {
        self.doc.toggle_exit(id, place.max(0) as usize)
    }

    /// Opens the stairs of station `id` that come up on free ground, closes all others.
    #[func]
    fn exits_auto(&mut self, id: u32) -> bool {
        let Some(h) = self.doc.hall_mut(id) else {
            return false;
        };
        h.exits = self.edit.site.exits(h);
        true
    }

    /// A new line that starts at `station`; its id, 0 if there are too many.
    #[func]
    fn line_new(&mut self, station: u32) -> u32 {
        self.doc.start(vec![station]).unwrap_or(0)
    }

    #[func]
    fn line_remove(&mut self, id: u32) {
        self.doc.services.retain(|l| l.id != id);
    }

    #[func]
    fn line_stop(&mut self, id: u32, station: u32) -> bool {
        self.doc.toggle_stop(id, station)
    }

    #[func]
    fn line_look(&mut self, id: u32, name: GString, color: GString) -> bool {
        let Some(l) = self.doc.line_mut(id) else {
            return false;
        };
        l.name = name.to_string().chars().take(NAME).collect();
        l.color = color.to_string();
        true
    }

    /// Changes how often trains run by one step and their length by `cars`.
    #[func]
    fn line_run(&mut self, id: u32, headway: i64, cars: i64) -> bool {
        let stops = self.doc.line_mut(id).map(|l| l.stops.clone());
        let most = stops.map_or(1, |s| self.doc.most_cars(&s));
        let Some(l) = self.doc.line_mut(id) else {
            return false;
        };
        if headway != 0 {
            l.headway = headway_step(l.headway, headway);
        }
        l.cars = (i64::from(l.cars) + cars).clamp(1, i64::from(most)) as u32;
        true
    }

    /// The line gets trains of kind `train` (`doc::TRAINS`).
    #[func]
    fn line_train(&mut self, id: u32, train: GString) -> bool {
        let train = train.to_string();
        let known = TRAINS.contains(&train.as_str());
        let Some(l) = self.doc.line_mut(id).filter(|_| known) else {
            return false;
        };
        l.train = train;
        true
    }

    /// Findings of the whole subway like `MetroMapNative.check`, with `fix`: true if `mend` can
    /// put it right.
    #[func]
    fn findings(&self) -> Array<VarDictionary> {
        let one = |f: &Finding| {
            let mut d = told(&self.doc, f);
            d.set("fix", self.doc.clone().mend(f, &self.edit.site));
            d
        };
        check(&self.doc, &self.edit.site).iter().map(one).collect()
    }

    /// Puts finding `i` of `findings` right.
    #[func]
    fn mend(&mut self, i: i64) -> bool {
        let all = check(&self.doc, &self.edit.site);
        let f = usize::try_from(i).ok().and_then(|i| all.get(i));
        f.is_some_and(|f| self.doc.mend(f, &self.edit.site))
    }

    /// Height of the surface as the subway sees it.
    #[func]
    fn surface(&self, p: Vector2) -> f64 {
        let p = xz(p);
        self.edit.site.surface(p[0], p[1])
    }
}

impl MetroNative {
    /// The hall of the map with the shape shown now, or a new one.
    fn hall_at(&self, s: &Station) -> Hall {
        let old = self.doc.halls.iter().find(|h| h.station.id == s.id);
        old.map_or_else(
            || new_hall(s, &self.edit.site),
            |h| h.moved(s, &self.edit.site),
        )
    }
}
