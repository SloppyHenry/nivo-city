//! Between the building session and the map: names, lines and stairs live in the document,
//! the shapes come from the session.

use super::MetroNative;
use super::doc::{Doc, Hall, Stretch};
use super::line::{Line, Obstacle};
use super::net::Net;
use godot::prelude::*;

impl Doc {
    /// This document with the stations and tracks of `net`. New stations get a name and all
    /// stairs; lines lose stops that are gone.
    pub fn merged(&self, net: &Net, water: &[Obstacle]) -> Self {
        let halls = net.stations.iter().map(|s| {
            let old = self.halls.iter().find(|h| h.station.id == s.id);
            let mut hall = old.cloned().unwrap_or_else(|| Hall {
                station: s.clone(),
                name: format!("Bahnhof {}", s.id),
                kind: "flach".into(),
                wall: "fliesen".into(),
                exits: ["a", "b", "c", "d"].map(String::from).to_vec(),
            });
            hall.station = s.clone();
            hall
        });
        let stretches = net.tracks.iter().map(|t| Stretch {
            track: t.clone(),
            profile: Line::new(net, t, water).profile.supports(),
        });
        let mut services = self.services.clone();
        for s in &mut services {
            s.stops.retain(|id| net.station(*id).is_some());
        }
        Self {
            services,
            halls: halls.collect(),
            stretches: stretches.collect(),
        }
    }
}

#[godot_api(secondary)]
impl MetroNative {
    /// Starts a session with the subway `json` of the map; false if it is broken.
    #[func]
    fn load_map(&mut self, json: GString) -> bool {
        let Ok(doc) = Doc::parse(&json.to_string()) else {
            return false;
        };
        self.edit.net = doc.net();
        self.edit.undo.clear();
        self.edit.redo.clear();
        self.edit.draft = None;
        self.edit.drag = None;
        self.edit.rest();
        true
    }

    /// The map's subway `json` with the stations and tracks of this session.
    #[func]
    fn map_json(&self, json: GString) -> GString {
        let old = Doc::parse(&json.to_string()).unwrap_or_default();
        let new = old.merged(&self.edit.net, &self.edit.obstacles);
        GString::from(&new.write().to_string())
    }

    /// Drops the running action.
    #[func]
    fn cancel(&mut self) {
        self.edit.draft = None;
        self.edit.drag = None;
        self.edit.rest();
    }

    #[func]
    fn undo(&mut self) -> bool {
        self.edit.step_back(false)
    }

    #[func]
    fn redo(&mut self) -> bool {
        self.edit.step_back(true)
    }
}
