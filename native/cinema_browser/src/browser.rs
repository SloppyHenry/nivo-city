//! The single page of the browser and everything it may not do.

use std::sync::{Arc, Mutex};

use cef::*;

use crate::filter::{self, PAGE_URL};
use crate::output::Output;
use crate::video_id::VideoId;
use crate::wire::{Command, Message};

pub const WIDTH: i32 = 1280;
pub const HEIGHT: i32 = 720;
const FRAME_RATE: i32 = 30;
const SAMPLE_RATE: i32 = 48_000;
const MAX_EVENT: usize = 4096;
const EVENT_MARK: &str = "nivo:";

#[derive(Default)]
struct State {
    browser: Option<Browser>,
    ready: bool,
    waiting: Vec<String>,
}

/// Shared between Chromium's threads and the thread that reads the commands.
#[derive(Clone)]
pub struct Cinema {
    state: Arc<Mutex<State>>,
    output: Output,
}

impl Cinema {
    pub fn new(output: Output) -> Self {
        Self {
            state: Arc::default(),
            output,
        }
    }

    /// Creates the page. Runs on Chromium's main thread.
    pub fn open(&self) {
        let window = WindowInfo {
            bounds: Rect {
                x: 0,
                y: 0,
                width: WIDTH,
                height: HEIGHT,
            },
            windowless_rendering_enabled: 1,
            ..Default::default()
        };
        let settings = BrowserSettings {
            windowless_frame_rate: FRAME_RATE,
            background_color: 0xFF00_0000,
            ..Default::default()
        };
        let mut client = crate::client::build(self);
        let url = PAGE_URL.into();
        browser_host_create_browser(
            Some(&window),
            Some(&mut client),
            Some(&url),
            Some(&settings),
            None,
            None,
        );
    }

    /// Runs on Chromium's main thread.
    pub fn run(&self, command: Command) {
        let script = match command {
            Command::Load(id, at) => load_script(&id, at),
            Command::Play => "nivo.play()".into(),
            Command::Pause => "nivo.pause()".into(),
            Command::Seek(at) => format!("nivo.seek({at:.3})"),
            Command::Rate(rate) => format!("nivo.rate({rate:.3})"),
            Command::Quit => return self.close(),
        };
        self.script(script);
    }

    /// Scripts wait until the player is there.
    pub fn script(&self, script: String) {
        let mut state = self.lock();
        if state.ready {
            let browser = state.browser.clone();
            drop(state);
            execute(browser, &script);
        } else {
            state.waiting.push(script);
        }
    }

    pub fn created(&self, browser: Option<&mut Browser>) {
        self.lock().browser = browser.cloned();
    }

    pub fn closed(&self) {
        self.lock().browser = None;
        quit_message_loop();
    }

    fn close(&self) {
        let browser = self.lock().browser.clone();
        match browser.and_then(|b| b.host()) {
            Some(host) => host.close_browser(1),
            None => quit_message_loop(),
        }
    }

    pub fn console(&self, source: &str, text: &str) {
        let Some(event) = text.strip_prefix(EVENT_MARK) else {
            return;
        };
        if source != PAGE_URL || event.len() > MAX_EVENT {
            return;
        }
        if event == r#"{"e":"ready"}"# {
            let mut state = self.lock();
            state.ready = true;
            let (browser, waiting) = (state.browser.clone(), std::mem::take(&mut state.waiting));
            drop(state);
            waiting
                .iter()
                .for_each(|script| execute(browser.clone(), script));
        }
        self.event(event.to_owned());
    }

    pub fn event(&self, json: String) {
        self.output.send(Message::Event(json));
    }

    /// Tells the game that an address was refused. The host only goes to the log.
    pub fn refused(&self, url: &str) {
        let scheme: String = url
            .chars()
            .take_while(char::is_ascii_alphanumeric)
            .take(20)
            .collect();
        let origin: Vec<_> = url.split('/').take(3).collect();
        eprintln!("cinema browser: refused {}", origin.join("/"));
        self.event(format!(r#"{{"e":"refused","scheme":"{scheme}"}}"#));
    }

    pub fn picture(&self, bgra: &[u8], width: i32, height: i32) {
        let (Ok(w), Ok(h)) = (u16::try_from(width), u16::try_from(height)) else {
            return;
        };
        let mut rgba = bgra.to_vec();
        for pixel in rgba.as_chunks_mut::<4>().0 {
            pixel.swap(0, 2);
            pixel[3] = 255;
        }
        self.output.send(Message::Picture(w, h, rgba));
    }

    pub fn sound(&self, left: &[f32], right: &[f32]) {
        let samples = left
            .iter()
            .zip(right)
            .flat_map(|(l, r)| [l.to_le_bytes(), r.to_le_bytes()]);
        self.output.send(Message::Sound(
            SAMPLE_RATE as u32,
            samples.flatten().collect(),
        ));
    }

    pub fn sound_format(params: &mut AudioParameters) {
        params.channel_layout = ChannelLayout::LAYOUT_STEREO;
        params.sample_rate = SAMPLE_RATE;
        params.frames_per_buffer = SAMPLE_RATE / 100;
    }

    pub fn allows(&self, url: &str) -> bool {
        let allowed = filter::may_load(url);
        if !allowed {
            self.refused(url);
        }
        allowed
    }

    fn lock(&self) -> std::sync::MutexGuard<'_, State> {
        self.state.lock().unwrap_or_else(|e| e.into_inner())
    }
}

fn load_script(id: &VideoId, at: f64) -> String {
    format!("nivo.load(\"{id}\", {at:.3})")
}

fn execute(browser: Option<Browser>, script: &str) {
    if let Some(frame) = browser.and_then(|b| b.main_frame()) {
        frame.execute_java_script(Some(&script.into()), Some(&PAGE_URL.into()), 0);
    }
}
