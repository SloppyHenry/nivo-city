//! Lets the game end under Wayland. Godot 4.8 stops its event thread by waking it once and then
//! waits for it. If the thread is just on its way into `poll`, it misses the call and sleeps for
//! good, and the game never ends. A signal ends that `poll`; the thread then sees that it is done.

use std::ffi::c_int;
use std::{fs, mem, ptr};

/// Name of the event thread in Godot (`WaylandThread::_poll_events_thread`).
const THREAD: &str = "Wayland Events";
/// Time between two signals (s). Usually the thread is gone long before the first.
const EVERY: libc::time_t = 1;
/// Ignored by default and used by nobody here.
const SIGNAL: c_int = libc::SIGURG;

extern "C" fn nothing(_signal: c_int) {}

/// Thread id of the thread called [`THREAD`] in this process.
fn event_thread() -> Option<c_int> {
    let threads = fs::read_dir("/proc/self/task").ok()?;
    threads.flatten().find_map(|t| {
        let name = fs::read_to_string(t.path().join("comm")).ok()?;
        (name.trim_end() == THREAD).then(|| t.file_name().to_str()?.parse().ok())?
    })
}

/// From now on the kernel interrupts whatever the event thread waits for every [`EVERY`] s, until
/// the process ends. Without such a thread (X11, no window) nothing happens.
pub fn keep_awake() {
    let Some(thread) = event_thread() else {
        return;
    };
    // SAFETY: plain system calls on zeroed structs of libc. The handler does nothing, and only the
    // event thread gets the signal, so it never runs once that thread is gone.
    unsafe {
        let mut action: libc::sigaction = mem::zeroed();
        action.sa_sigaction = nothing as extern "C" fn(c_int) as libc::sighandler_t;
        if libc::sigaction(SIGNAL, &action, ptr::null_mut()) != 0 {
            return;
        }
        let mut event: libc::sigevent = mem::zeroed();
        event.sigev_notify = libc::SIGEV_THREAD_ID;
        event.sigev_signo = SIGNAL;
        event.sigev_notify_thread_id = thread;
        let mut timer: libc::timer_t = mem::zeroed();
        if libc::timer_create(libc::CLOCK_MONOTONIC, &mut event, &mut timer) != 0 {
            return;
        }
        let mut time: libc::itimerspec = mem::zeroed();
        time.it_value.tv_sec = EVERY;
        time.it_interval.tv_sec = EVERY;
        libc::timer_settime(timer, 0, &time, ptr::null_mut());
    }
}

#[cfg(test)]
mod tests {
    use std::sync::Arc;
    use std::sync::atomic::{AtomicBool, Ordering};
    use std::sync::mpsc::channel;
    use std::thread;
    use std::time::Duration;

    use super::*;

    /// Like the loop in Godot: the thread looks at `done` only after its `poll`.
    #[test]
    fn a_sleeping_event_thread_ends() {
        let done = Arc::new(AtomicBool::new(false));
        let (send, ended) = channel();
        let flag = done.clone();
        let body = move || {
            while !flag.load(Ordering::SeqCst) {
                // SAFETY: no file descriptors, so no memory is touched.
                unsafe { libc::poll(ptr::null_mut(), 0, -1) };
            }
            send.send(()).unwrap();
        };
        let name = THREAD.to_string();
        thread::Builder::new().name(name).spawn(body).unwrap();
        while event_thread().is_none() {
            thread::yield_now();
        }
        thread::sleep(Duration::from_millis(200));
        done.store(true, Ordering::SeqCst);
        let asleep = ended.recv_timeout(Duration::from_millis(200)).is_err();
        assert!(asleep, "it should have missed the call");
        keep_awake();
        assert!(ended.recv_timeout(Duration::from_secs(10)).is_ok());
    }
}
