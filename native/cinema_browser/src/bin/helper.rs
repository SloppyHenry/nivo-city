//! Start of Chromium's own processes on macOS, inside the sandbox.

#[cfg(target_os = "macos")]
#[path = "../no_camera.rs"]
mod no_camera;

#[cfg(target_os = "macos")]
fn main() {
    no_camera::refuse();
    let args = cef::args::Args::new();
    let mut sandbox = cef::sandbox::Sandbox::new();
    sandbox.initialize(args.as_main_args());
    let exe = std::env::current_exe().expect("own path");
    let loader = cef::library_loader::LibraryLoader::new(&exe, true);
    assert!(loader.load(), "cannot load Chromium");
    let _ = cef::api_hash(cef::sys::CEF_API_VERSION_LAST, 0);
    cef::execute_process(
        Some(args.as_main_args()),
        None::<&mut cef::App>,
        std::ptr::null_mut(),
    );
}

#[cfg(not(target_os = "macos"))]
fn main() {}
