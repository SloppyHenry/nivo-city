//! Browser of the Nivo City cinema. Runs next to the game, plays YouTube with the official
//! player and hands picture and sound to the game. See `docs/tech/ADR_CINEMA_BROWSER.md`.

use std::io::BufRead;
use std::path::PathBuf;
use std::time::Duration;

use cef::{App, CefString, ImplCommandLine, Settings, args::Args};

mod app;
mod browser;
mod client;
mod filter;
#[cfg(target_os = "macos")]
mod mac;
mod no_camera;
mod output;
mod page;
mod pipe;
#[allow(dead_code)] // the game also reads links
#[path = "../../rust/src/cinema/video_id.rs"]
mod video_id;
// Shared with the game, which uses the other half of it.
#[allow(dead_code)]
#[path = "../../rust/src/cinema/wire.rs"]
mod wire;

use browser::Cinema;
use wire::Command;

/// How long Chromium gets to close before the process ends anyway.
const CLOSE_TIME: Duration = Duration::from_secs(3);

fn main() -> Result<(), String> {
    no_camera::refuse();
    #[cfg(target_os = "macos")]
    let _library = load_chromium()?;
    let _ = cef::api_hash(cef::sys::CEF_API_VERSION_LAST, 0);
    let args = Args::new();
    if is_child(&args) {
        cef::execute_process(
            Some(args.as_main_args()),
            None::<&mut App>,
            std::ptr::null_mut(),
        );
        return Ok(());
    }
    #[cfg(target_os = "macos")]
    mac::prepare();
    #[cfg(unix)]
    remove_old_profiles();
    let pipe = pipe::take_stdout().map_err(|e| e.to_string())?;
    let output = output::Output::start(pipe, || leave());
    let result = run(&args, Cinema::new(output));
    remove_profile();
    result
}

/// Chromium's working folder. Nothing in it outlives the process.
fn profile() -> PathBuf {
    std::env::temp_dir().join(format!("nivo-cinema-{}", std::process::id()))
}

/// Folders of browsers that were killed and could not clean up.
#[cfg(unix)]
fn remove_old_profiles() {
    for entry in std::fs::read_dir(std::env::temp_dir())
        .into_iter()
        .flatten()
        .flatten()
    {
        let name = entry.file_name();
        let pid = name.to_str().and_then(|n| n.strip_prefix("nivo-cinema-"));
        let Some(pid) = pid.and_then(|p| p.parse::<i32>().ok()).filter(|p| *p > 0) else {
            continue;
        };
        // SAFETY: signal 0 only asks whether the process exists.
        if unsafe { libc::kill(pid, 0) } != 0 {
            let _ = std::fs::remove_dir_all(entry.path());
        }
    }
}

fn remove_profile() {
    let _ = std::fs::remove_dir_all(profile());
}

fn leave() -> ! {
    remove_profile();
    std::process::exit(0)
}

#[cfg(target_os = "macos")]
fn load_chromium() -> Result<cef::library_loader::LibraryLoader, String> {
    let exe = std::env::current_exe().map_err(|e| e.to_string())?;
    let loader = cef::library_loader::LibraryLoader::new(&exe, false);
    loader
        .load()
        .then_some(loader)
        .ok_or_else(|| "cannot load Chromium".into())
}

fn is_child(args: &Args) -> bool {
    args.as_cmd_line()
        .is_some_and(|line| line.has_switch(Some(&"type".into())) == 1)
}

fn run(args: &Args, cinema: Cinema) -> Result<(), String> {
    let settings = Settings {
        windowless_rendering_enabled: 1,
        command_line_args_disabled: 1,
        root_cache_path: CefString::from(profile().to_string_lossy().as_ref()),
        log_severity: cef::LogSeverity::ERROR,
        ..Default::default()
    };
    let mut app = app::CinemaApp::new(cinema.clone());
    if cef::initialize(
        Some(args.as_main_args()),
        Some(&settings),
        Some(&mut app),
        std::ptr::null_mut(),
    ) != 1
    {
        return Err("cannot start Chromium".into());
    }
    std::thread::spawn(move || read_commands(&cinema));
    cef::run_message_loop();
    cef::shutdown();
    Ok(())
}

/// Ends the browser when the game says so or is gone.
fn read_commands(cinema: &Cinema) {
    for line in std::io::stdin().lock().lines().map_while(Result::ok) {
        #[cfg(feature = "probe")]
        if let Some(script) = line.strip_prefix("probe ") {
            cinema.script(script.to_owned());
            continue;
        }
        match Command::parse(&line) {
            Some(Command::Quit) => break,
            Some(command) => app::post(cinema, command),
            None => eprintln!("cinema browser: unknown command"),
        }
    }
    app::post(cinema, Command::Quit);
    std::thread::sleep(CLOSE_TIME);
    leave();
}
