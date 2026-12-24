//! Between the building session and the map (`merge` holds the rules).

use super::MetroNative;
use super::doc::Doc;
use godot::prelude::*;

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
        self.doc = doc;
        self.edit.rest();
        true
    }

    /// The map's subway `json` with the stations and tracks of this session.
    #[func]
    fn map_json(&self, json: GString) -> GString {
        let old = Doc::parse(&json.to_string()).unwrap_or_default();
        let new = old.merged(&self.edit.net, &self.edit.site);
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
