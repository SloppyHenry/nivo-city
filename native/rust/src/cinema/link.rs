//! Connection to the running browser program: commands in, pictures, sound and events out.

use std::collections::VecDeque;
use std::io::{self, BufReader, Read, Write};
use std::process::{Child, ChildStdin, Command as Program, Stdio};
use std::sync::{Arc, Mutex, MutexGuard};
use std::time::{Duration, Instant};

use super::wire::{Command, Message};

/// More sound than this is late already, the oldest is dropped.
const MAX_SOUND: usize = 48_000 / 4;
const MAX_EVENTS: usize = 256;
/// Time for the program to end on its own.
const END_TIME: Duration = Duration::from_secs(4);

pub struct Picture {
    pub width: u16,
    pub height: u16,
    pub rgba: Vec<u8>,
}

#[derive(Default)]
struct Inbox {
    picture: Option<Picture>,
    sound: VecDeque<[f32; 2]>,
    events: VecDeque<String>,
    last: Option<Instant>,
    closed: bool,
}

pub struct Link {
    child: Option<Child>,
    commands: Option<ChildStdin>,
    inbox: Arc<Mutex<Inbox>>,
    started: Instant,
}

impl Link {
    pub fn start(program: &str) -> io::Result<Self> {
        let mut program = Program::new(program);
        program.stdin(Stdio::piped()).stdout(Stdio::piped());
        #[cfg(windows)]
        {
            use std::os::windows::process::CommandExt;
            const CREATE_NO_WINDOW: u32 = 0x0800_0000;
            program.creation_flags(CREATE_NO_WINDOW);
        }
        let mut child = program.spawn()?;
        let (commands, output) = (child.stdin.take(), child.stdout.take());
        let inbox = Arc::new(Mutex::new(Inbox::default()));
        if let Some(output) = output {
            let inbox = inbox.clone();
            std::thread::spawn(move || receive(BufReader::new(output), &inbox));
        }
        Ok(Self {
            child: Some(child),
            commands,
            inbox,
            started: Instant::now(),
        })
    }

    /// A failed write shows up as a closed connection.
    pub fn send(&mut self, command: Command) {
        if let Some(pipe) = &mut self.commands
            && pipe.write_all(command.to_line().as_bytes()).is_err()
        {
            self.commands = None;
            lock(&self.inbox).closed = true;
        }
    }

    pub fn picture(&self) -> Option<Picture> {
        lock(&self.inbox).picture.take()
    }

    /// At most `count` stereo samples.
    pub fn sound(&self, count: usize) -> Vec<[f32; 2]> {
        let mut inbox = lock(&self.inbox);
        let count = count.min(inbox.sound.len());
        inbox.sound.drain(..count).collect()
    }

    pub fn events(&self) -> Vec<String> {
        lock(&self.inbox).events.drain(..).collect()
    }

    pub fn closed(&self) -> bool {
        lock(&self.inbox).closed
    }

    /// Time since the last sign of life.
    pub fn silence(&self) -> Duration {
        lock(&self.inbox).last.unwrap_or(self.started).elapsed()
    }

    pub fn heard(&self) -> bool {
        lock(&self.inbox).last.is_some()
    }
}

/// Closing its input ends the program. A thread waits for it, so the game does not stutter.
impl Drop for Link {
    fn drop(&mut self) {
        self.commands = None;
        if let Some(mut child) = self.child.take() {
            std::thread::spawn(move || end(&mut child));
        }
    }
}

fn end(child: &mut Child) {
    let started = Instant::now();
    while started.elapsed() < END_TIME {
        if !matches!(child.try_wait(), Ok(None)) {
            return;
        }
        std::thread::sleep(Duration::from_millis(20));
    }
    let _ = child.kill();
    let _ = child.wait();
}

fn receive(mut pipe: impl Read, inbox: &Mutex<Inbox>) {
    while let Ok(message) = Message::read(&mut pipe) {
        let mut inbox = lock(inbox);
        inbox.last = Some(Instant::now());
        match message {
            Message::Picture(width, height, rgba) => {
                inbox.picture = Some(Picture {
                    width,
                    height,
                    rgba,
                });
            }
            Message::Sound(_, bytes) => add_sound(&mut inbox.sound, &bytes),
            Message::Event(json) => {
                if inbox.events.len() >= MAX_EVENTS {
                    inbox.events.pop_front();
                }
                inbox.events.push_back(json);
            }
        }
    }
    lock(inbox).closed = true;
}

fn add_sound(sound: &mut VecDeque<[f32; 2]>, bytes: &[u8]) {
    let sample = |b: &[u8; 4]| {
        let value = f32::from_le_bytes(*b);
        if value.is_finite() {
            value.clamp(-1.0, 1.0)
        } else {
            0.0
        }
    };
    for [left, right] in bytes.as_chunks::<4>().0.as_chunks::<2>().0 {
        sound.push_back([sample(left), sample(right)]);
    }
    let late = sound.len().saturating_sub(MAX_SOUND);
    sound.drain(..late);
}

fn lock(inbox: &Mutex<Inbox>) -> MutexGuard<'_, Inbox> {
    inbox.lock().unwrap_or_else(|e| e.into_inner())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn received_messages_wait_for_the_game() {
        let mut pipe = Vec::new();
        for byte in [1, 2] {
            Message::Picture(1, 1, vec![byte; 4])
                .write(&mut pipe)
                .unwrap();
        }
        Message::Event("a".into()).write(&mut pipe).unwrap();
        let inbox = Mutex::new(Inbox::default());
        receive(pipe.as_slice(), &inbox);
        let inbox = inbox.into_inner().unwrap();
        assert_eq!(inbox.picture.unwrap().rgba, [2; 4]);
        assert_eq!(inbox.events, ["a"]);
        assert!(inbox.closed && inbox.last.is_some());
    }

    #[test]
    fn late_and_broken_sound_is_dropped() {
        let mut sound = VecDeque::new();
        let one = [2.0f32.to_le_bytes(), f32::NAN.to_le_bytes()].concat();
        add_sound(&mut sound, &one.repeat(MAX_SOUND + 10));
        assert_eq!(sound.len(), MAX_SOUND);
        assert_eq!(sound[0], [1.0, 0.0]);
    }

    #[cfg(unix)]
    #[test]
    fn a_program_that_ends_closes_the_link() {
        let link = Link::start("true").unwrap();
        let started = Instant::now();
        while !link.closed() && started.elapsed() < Duration::from_secs(5) {
            std::thread::sleep(Duration::from_millis(5));
        }
        assert!(link.closed() && !link.heard());
        assert!(Link::start("/does/not/exist").is_err());
    }
}
