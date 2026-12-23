//! What the map editor asks beside building itself: stairs, advice, sizes.

use super::api_site::site_of;
use super::check::{Finding, place};
use super::doc::{Doc, Hall};
use super::hall::apart;
use super::line::bad_track;
use super::merge::new_hall;
use super::mouths::Mouth;
use super::net::Station;
use super::shafts::shafts;
use super::shift::touches;
use super::words::words;
use super::{MetroNative, to_v2, xz};
use crate::underground::UndergroundNative;
use godot::prelude::*;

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
        let Some(w) = found.first().map(|f| words(&doc, f)) else {
            return VarDictionary::new();
        };
        let mut out = vdict! { "text" => w.text.as_str(), "advice" => w.advice };
        if reach > 0.0
            && let Some(q) = self.edit.site.next_spot(&self.edit.net, &hall, reach)
        {
            out.set("spot", to_v2([q.x, q.z]));
        }
        out
    }

    /// Stairs of station `id` that come up on free ground.
    #[func]
    fn free_exits(&self, id: u32) -> PackedStringArray {
        let hall = self.doc.halls.iter().find(|h| h.station.id == id);
        let names = hall.map_or(Vec::new(), |h| self.edit.site.exits(h));
        names.iter().map(GString::from).collect()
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
