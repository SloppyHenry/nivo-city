//! One hall of a cinema: who sits there, who may control the film, what runs and what comes next.
//! The server only keeps video id, position and list, never picture or sound. All times are
//! milliseconds of the server clock.

use std::collections::BTreeSet;

use serde_json::{Value, json};

use super::video_id::VideoId;

pub const MAX_QUEUE: usize = 50;
const MAX_TITLE: usize = 80;
const MAX_DURATION_MS: i64 = 48 * 3_600_000;
/// The next film waits this long after the end, so slower viewers see it, too.
const END_PAUSE_MS: i64 = 1500;

pub const ERR_INVALID: &str = "Diese Kino-Aktion ist ungültig";
pub const ERR_LINK: &str = "Das ist kein YouTube-Video";
pub const ERR_FULL: &str = "Die Playlist ist voll";
pub const ERR_CONTROL: &str = "Hier steuert nur der Gastgeber den Film";
pub const ERR_HOST: &str = "Das darf nur der Gastgeber";
pub const ERR_PRIVATE: &str = "Dieser Saal ist privat: Der Gastgeber muss dich einlassen";
pub const ERR_NOTHING: &str = "Es läuft gerade kein Film";

#[derive(Clone, Debug, PartialEq)]
pub struct Film {
    /// Names the entry in the list, unique within the hall.
    pub number: i64,
    pub video: VideoId,
    pub title: String,
    /// 0 = not known yet, or live.
    pub duration_ms: i64,
    pub from: String,
}

#[derive(Clone, Debug, PartialEq)]
pub struct Viewer {
    pub id: String,
    pub name: String,
}

#[derive(Debug, Default)]
pub struct Hall {
    /// In order of arrival; the first one there is the host, then the next.
    pub viewers: Vec<Viewer>,
    host: String,
    everyone: bool,
    private: bool,
    admitted: BTreeSet<String>,
    film: Option<Film>,
    position_ms: i64,
    at_ms: i64,
    playing: bool,
    queue: Vec<Film>,
    last_number: i64,
}

impl Hall {
    pub fn new(host: Viewer) -> Self {
        Self {
            host: host.id.clone(),
            viewers: vec![host],
            everyone: true,
            ..Self::default()
        }
    }

    pub fn enter(&mut self, viewer: Viewer) -> Result<(), &'static str> {
        if self.has(&viewer.id) {
            return Ok(());
        }
        if self.private && !self.admitted.contains(&viewer.id) {
            return Err(ERR_PRIVATE);
        }
        self.viewers.push(viewer);
        Ok(())
    }

    /// True if nobody is left.
    pub fn leave(&mut self, id: &str) -> bool {
        self.viewers.retain(|v| v.id != id);
        if self.host == id
            && let Some(next) = self.viewers.first()
        {
            self.host.clone_from(&next.id);
        }
        self.viewers.is_empty()
    }

    pub fn has(&self, id: &str) -> bool {
        self.viewers.iter().any(|v| v.id == id)
    }

    fn may_control(&self, id: &str) -> bool {
        self.everyone || self.host == id
    }

    pub fn position(&self, now: i64) -> i64 {
        let passed = if self.playing { now - self.at_ms } else { 0 };
        let position = (self.position_ms + passed).max(0);
        match self.duration() {
            0 => position,
            end => position.min(end),
        }
    }

    fn duration(&self) -> i64 {
        self.film.as_ref().map_or(0, |f| f.duration_ms)
    }

    /// Applies `{aktion, …}` of viewer `id`.
    pub fn change(&mut self, id: &str, change: &Value, now: i64) -> Result<(), &'static str> {
        let action = change["aktion"].as_str().unwrap_or_default();
        match action {
            "rechte" | "privat" | "einlassen" | "gastgeber" => self.manage(id, action, change),
            "gemeldet" | "fehler" => self.report(id, action, change, now),
            _ if !self.may_control(id) => Err(ERR_CONTROL),
            "teilen" => self.share(id, change, now),
            "spielen" | "pause" | "springen" | "weiter" => self.control(action, change, now),
            _ => self.edit_queue(action, change),
        }
    }

    fn manage(&mut self, id: &str, action: &str, change: &Value) -> Result<(), &'static str> {
        if self.host != id {
            return Err(ERR_HOST);
        }
        let other = change["spieler"].as_str().unwrap_or_default();
        match action {
            "rechte" => self.everyone = change["alle"].as_bool().ok_or(ERR_INVALID)?,
            "privat" => self.private = change["an"].as_bool().ok_or(ERR_INVALID)?,
            "einlassen" if !other.is_empty() && self.admitted.len() < 100 => {
                self.admitted.insert(other.to_owned());
            }
            "gastgeber" if self.has(other) => other.clone_into(&mut self.host),
            _ => return Err(ERR_INVALID),
        }
        Ok(())
    }

    /// What the player program of a viewer learned about the running film.
    fn report(
        &mut self,
        id: &str,
        action: &str,
        change: &Value,
        now: i64,
    ) -> Result<(), &'static str> {
        let trusted = self.may_control(id);
        let (host, video) = (self.host == id, change["video"].as_str());
        let Some(film) = &mut self.film else {
            return Ok(());
        };
        if !trusted || video != Some(film.video.as_str()) {
            return Ok(());
        }
        if action == "fehler" {
            if host {
                self.next(now);
            }
            return Ok(());
        }
        if film.duration_ms == 0 || host {
            let duration = whole(&change["dauer_ms"]).unwrap_or(0);
            film.duration_ms = duration.clamp(0, MAX_DURATION_MS);
            let title = clean_title(&change["titel"]);
            if !title.is_empty() {
                film.title = title;
            }
        }
        Ok(())
    }

    fn share(&mut self, id: &str, change: &Value, now: i64) -> Result<(), &'static str> {
        let link = change["link"].as_str().ok_or(ERR_INVALID)?;
        let (video, start) = VideoId::from_link(link).ok_or(ERR_LINK)?;
        let from = self.viewers.iter().find(|v| v.id == id);
        self.last_number += 1;
        let film = Film {
            number: self.last_number,
            video,
            title: clean_title(&change["titel"]),
            duration_ms: 0,
            from: from.map(|v| v.name.clone()).unwrap_or_default(),
        };
        if self.film.is_none() || change["jetzt"].as_bool() == Some(true) {
            self.start(Some(film), i64::from(start) * 1000, now);
        } else if self.queue.len() >= MAX_QUEUE {
            return Err(ERR_FULL);
        } else {
            self.queue.push(film);
        }
        Ok(())
    }

    fn control(&mut self, action: &str, change: &Value, now: i64) -> Result<(), &'static str> {
        if self.film.is_none() {
            return Err(ERR_NOTHING);
        }
        match action {
            "spielen" => self.set(self.position(now), true, now),
            "pause" => self.set(self.position(now), false, now),
            "springen" => {
                let wish = whole(&change["position_ms"]).ok_or(ERR_INVALID)?;
                let end = match self.duration() {
                    0 => MAX_DURATION_MS,
                    end => end,
                };
                self.set(wish.clamp(0, end), self.playing, now);
            }
            _ => self.next(now),
        }
        Ok(())
    }

    fn edit_queue(&mut self, action: &str, change: &Value) -> Result<(), &'static str> {
        if action == "liste_leeren" {
            self.queue.clear();
            return Ok(());
        }
        let number = whole(&change["nummer"]).ok_or(ERR_INVALID)?;
        let place = self.queue.iter().position(|f| f.number == number);
        let place = place.ok_or(ERR_INVALID)?;
        match action {
            "liste_entfernen" => {
                self.queue.remove(place);
            }
            "liste_verschieben" => {
                let to = whole(&change["nach"]).ok_or(ERR_INVALID)?;
                let film = self.queue.remove(place);
                let to = usize::try_from(to).unwrap_or(0).min(self.queue.len());
                self.queue.insert(to, film);
            }
            _ => return Err(ERR_INVALID),
        }
        Ok(())
    }

    fn set(&mut self, position_ms: i64, playing: bool, now: i64) {
        (self.position_ms, self.at_ms, self.playing) = (position_ms, now, playing);
    }

    fn start(&mut self, film: Option<Film>, position_ms: i64, now: i64) {
        let playing = film.is_some();
        self.film = film;
        self.set(position_ms, playing, now);
    }

    fn next(&mut self, now: i64) {
        let film = (!self.queue.is_empty()).then(|| self.queue.remove(0));
        self.start(film, 0, now);
    }

    /// Goes on with the list when the film is over; true if something changed.
    pub fn settle(&mut self, now: i64) -> bool {
        let end = self.duration();
        let over = self.playing && end > 0;
        if over && self.position_ms + now - self.at_ms >= end + END_PAUSE_MS {
            self.next(now);
            return true;
        }
        false
    }

    /// The hall as PC and phone of viewer `id` show it.
    pub fn view(&self, id: &str, now: i64) -> Value {
        let film = |f: &Film| {
            json!({"nummer": f.number, "video": f.video.as_str(), "titel": f.title,
                "dauer_ms": f.duration_ms, "von": f.from})
        };
        let viewer = |v: &Viewer| json!({"id": v.id, "name": v.name});
        json!({
            "film": self.film.as_ref().map_or_else(|| json!({}), film),
            "position_ms": self.position(now),
            "laeuft": self.playing,
            "liste": self.queue.iter().map(film).collect::<Vec<_>>(),
            "leute": self.viewers.iter().map(viewer).collect::<Vec<_>>(),
            "gastgeber": self.host,
            "alle_steuern": self.everyone,
            "privat": self.private,
            "darf_steuern": self.may_control(id),
        })
    }
}

/// Whole number; GDScript turns numbers of nested JSON into floats.
fn whole(value: &Value) -> Option<i64> {
    let float = || value.as_f64().filter(|n| n.is_finite()).map(|n| n as i64);
    value.as_i64().or_else(float)
}

fn clean_title(value: &Value) -> String {
    let text = value.as_str().unwrap_or_default();
    let visible = text.chars().filter(|c| !c.is_control());
    visible
        .take(MAX_TITLE)
        .collect::<String>()
        .trim()
        .to_owned()
}
