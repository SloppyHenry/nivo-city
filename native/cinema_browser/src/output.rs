//! Sends pictures, sound and events to the game on an own thread.
//! If the game is slow, old pictures are dropped and sound is shortened, the browser never waits.

use std::collections::VecDeque;
use std::fs::File;
use std::io::BufWriter;
use std::sync::{Arc, Condvar, Mutex, MutexGuard};

use crate::wire::Message;

const MAX_WAITING: usize = 400;

#[derive(Default)]
struct Waiting {
    picture: Option<Message>,
    others: VecDeque<Message>,
}

#[derive(Clone, Default)]
pub struct Output(Arc<(Mutex<Waiting>, Condvar)>);

impl Output {
    /// `on_closed` runs when the game no longer reads.
    pub fn start(pipe: File, on_closed: impl FnOnce() + Send + 'static) -> Self {
        let output = Self::default();
        let source = output.clone();
        std::thread::spawn(move || {
            let mut pipe = BufWriter::with_capacity(1 << 16, pipe);
            while source.next().write(&mut pipe).is_ok() {}
            on_closed();
        });
        output
    }

    pub fn send(&self, message: Message) {
        let mut waiting = self.lock();
        if matches!(message, Message::Picture(..)) {
            waiting.picture = Some(message);
        } else {
            if waiting.others.len() >= MAX_WAITING {
                waiting.others.pop_front();
            }
            waiting.others.push_back(message);
        }
        self.0.1.notify_one();
    }

    fn next(&self) -> Message {
        let mut waiting = self.lock();
        loop {
            if let Some(message) = waiting.others.pop_front() {
                return message;
            }
            if let Some(picture) = waiting.picture.take() {
                return picture;
            }
            waiting = self.0.1.wait(waiting).unwrap_or_else(|e| e.into_inner());
        }
    }

    fn lock(&self) -> MutexGuard<'_, Waiting> {
        self.0.0.lock().unwrap_or_else(|e| e.into_inner())
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn only_the_newest_picture_waits() {
        let output = Output::default();
        output.send(Message::Picture(1, 1, vec![1; 4]));
        output.send(Message::Picture(1, 1, vec![2; 4]));
        output.send(Message::Event("a".into()));
        assert_eq!(output.next(), Message::Event("a".into()));
        assert_eq!(output.next(), Message::Picture(1, 1, vec![2; 4]));
        assert!(output.lock().picture.is_none());
    }
}
