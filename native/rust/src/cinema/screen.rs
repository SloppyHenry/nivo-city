//! One cinema screen for GDScript: names the wanted state, gets a texture and sound.

use std::time::{Duration, SystemTime, UNIX_EPOCH};

use godot::classes::{AudioStreamGeneratorPlayback, Image, ImageTexture, image::Format};
use godot::prelude::*;
use serde_json::Value;

use super::link::{Link, Picture};
use super::sync::{Playing, Seen, Sync, Wanted};
use super::video_id::VideoId;

/// Chromium may take a while for its first sign of life, after that ten reports come per second.
const START_TIME: Duration = Duration::from_secs(30);
const SILENCE: Duration = Duration::from_secs(8);
/// Attempts without a single report of the player in between.
const MAX_STARTS: u32 = 3;

#[derive(GodotClass)]
#[class(init, base = RefCounted)]
pub struct CinemaScreen {
    base: Base<RefCounted>,
    program: String,
    link: Option<Link>,
    starts: u32,
    sync: Sync,
    wanted: Option<Wanted>,
    seen: Option<Seen>,
    title: String,
    error: i64,
    texture: Option<Gd<ImageTexture>>,
}

#[godot_api]
impl CinemaScreen {
    /// The browser ended for good. The hall stays usable, only its screen is dark.
    #[signal]
    fn failed();

    /// YouTube refuses the video (error number of its player API).
    #[signal]
    fn refused(video: GString, error: i64);

    #[signal]
    fn ended(video: GString);

    /// Starts the browser program. False if there is none, for example not downloaded.
    #[func]
    fn start(&mut self, program: GString) -> bool {
        self.program = program.to_string();
        self.starts = 0;
        self.launch()
    }

    /// Ends the browser, for example when the player leaves the hall.
    #[func]
    fn stop(&mut self) {
        self.link = None;
        self.seen = None;
    }

    #[func]
    fn is_running(&self) -> bool {
        self.link.is_some()
    }

    /// What everybody should see: `position` seconds at the local Unix time `at`.
    /// False for anything that is no YouTube id.
    #[func]
    fn show(&mut self, video: GString, position: f64, at: f64, playing: bool) -> bool {
        let Some(video) = VideoId::parse(&video.to_string()) else {
            return false;
        };
        if !position.is_finite() || !at.is_finite() {
            return false;
        }
        let wanted = Wanted {
            video,
            position,
            at,
            playing,
        };
        if self.wanted.is_none_or(|old| wanted.differs(&old)) {
            self.error = 0;
            self.sync.reset();
        }
        self.wanted = Some(wanted);
        true
    }

    /// Once per frame: takes over the newest picture and events and corrects the player.
    #[func]
    fn update(&mut self) {
        let Some(link) = &self.link else { return };
        let (picture, events) = (link.picture(), link.events());
        if let Some(picture) = picture {
            self.paint(&picture);
        }
        let crashed = events.iter().any(|event| self.event(event));
        if crashed || self.is_stuck() {
            self.restart();
        }
        self.correct();
    }

    /// Fills the generator with the waiting sound.
    #[func]
    fn fill_sound(&self, mut playback: Gd<AudioStreamGeneratorPlayback>) {
        let Some(link) = &self.link else { return };
        let free = usize::try_from(playback.get_frames_available()).unwrap_or(0);
        let sound = link.sound(free);
        if !sound.is_empty() {
            let frames: PackedVector2Array =
                sound.iter().map(|s| Vector2::new(s[0], s[1])).collect();
            playback.push_buffer(&frames);
        }
    }

    /// Null until the first picture.
    #[func]
    fn get_texture(&self) -> Option<Gd<ImageTexture>> {
        self.texture.clone()
    }

    #[func]
    fn get_title(&self) -> GString {
        GString::from(&self.title)
    }

    #[func]
    fn get_duration(&self) -> f64 {
        self.seen.map_or(0.0, |s| s.duration)
    }

    /// Seconds the player is ahead (negative: behind). NaN without a running video.
    #[func]
    fn get_gap(&self) -> f64 {
        match (self.wanted, self.seen) {
            (Some(w), Some(s)) if s.video == Some(w.video) && s.state != Playing::Waiting => {
                s.position - w.position_at(s.at)
            }
            _ => f64::NAN,
        }
    }
}

impl CinemaScreen {
    fn launch(&mut self) -> bool {
        self.starts += 1;
        self.seen = None;
        self.sync.reset();
        self.link = Link::start(&self.program)
            .inspect_err(|e| godot_warn!("Cinema browser: {e}"))
            .ok();
        self.link.is_some()
    }

    fn is_stuck(&self) -> bool {
        self.link.as_ref().is_some_and(|link| {
            let limit = if link.heard() && self.seen.is_some() {
                SILENCE
            } else {
                START_TIME
            };
            link.closed() || link.silence() > limit
        })
    }

    fn restart(&mut self) {
        self.link = None;
        if self.starts >= MAX_STARTS || !self.launch() {
            godot_warn!("Cinema browser: given up after {} starts", self.starts);
            self.signals().failed().emit();
        }
    }

    /// True if the page crashed.
    fn event(&mut self, json: &str) -> bool {
        let Ok(event) = serde_json::from_str::<Value>(json) else {
            return false;
        };
        match event["e"].as_str() {
            Some("ready") => self.seen = Some(nothing_seen()),
            Some("t") => self.report(&event),
            Some("state") if event["s"] == 0 => self.tell_end(),
            Some("error") => self.refuse(event["c"].as_i64().unwrap_or(-1)),
            Some("crashed") => return true,
            _ => {}
        }
        false
    }

    fn report(&mut self, event: &Value) {
        let number = |key: &str| event[key].as_f64().unwrap_or(0.0);
        self.starts = 0;
        self.title = event["n"].as_str().unwrap_or_default().to_owned();
        self.seen = Some(Seen {
            video: event["v"].as_str().and_then(VideoId::parse),
            position: number("t"),
            at: number("w"),
            state: Playing::from_youtube(event["s"].as_i64().unwrap_or(-1)),
            rate: number("r"),
            duration: number("d"),
        });
    }

    fn refuse(&mut self, error: i64) {
        if let Some(video) = self.wanted.map(|w| w.video) {
            self.error = error;
            let video = GString::from(video.as_str());
            self.signals().refused().emit(&video, error);
        }
    }

    fn tell_end(&mut self) {
        if let Some(video) = self.seen.and_then(|s| s.video) {
            self.signals().ended().emit(&GString::from(video.as_str()));
        }
    }

    fn correct(&mut self) {
        let (Some(link), Some(wanted), Some(seen)) = (&mut self.link, self.wanted, self.seen)
        else {
            return;
        };
        if self.error == 0
            && let Some(command) = self.sync.step(&wanted, &seen, unix_time())
        {
            link.send(command);
        }
    }

    fn paint(&mut self, picture: &Picture) {
        let data = PackedByteArray::from(picture.rgba.as_slice());
        let (w, h) = (i32::from(picture.width), i32::from(picture.height));
        let Some(image) = Image::create_from_data(w, h, false, Format::RGBA8, &data) else {
            return;
        };
        match &mut self.texture {
            Some(texture) if texture.get_size() == Vector2::new(w as f32, h as f32) => {
                texture.update(&image);
            }
            _ => self.texture = ImageTexture::create_from_image(&image),
        }
    }
}

fn nothing_seen() -> Seen {
    Seen {
        video: None,
        position: 0.0,
        at: 0.0,
        state: Playing::Waiting,
        rate: 1.0,
        duration: 0.0,
    }
}

/// The clock the page reports with, too.
fn unix_time() -> f64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map_or(0.0, |d| d.as_secs_f64())
}
