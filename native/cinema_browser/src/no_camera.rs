//! The cinema needs no camera. Chromium still starts a process for it as soon as sound plays, on
//! macOS the only one without a sandbox. That process is this program again, so it ends itself
//! before any of Chromium is loaded.

const CAMERA_SERVICE: &str = "--utility-sub-type=video_capture.mojom.VideoCaptureService";

pub fn is_camera_service(mut args: impl Iterator<Item = String>) -> bool {
    args.any(|arg| arg == CAMERA_SERVICE)
}

/// First step of every process of the browser.
pub fn refuse() {
    let args = std::env::args_os().map(|a| a.to_string_lossy().into_owned());
    if is_camera_service(args) {
        std::process::exit(0);
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn only_the_camera_service_is_refused() {
        let args = |list: &[&str]| is_camera_service(list.iter().map(|a| a.to_string()));
        assert!(args(&["nivo", "--type=utility", CAMERA_SERVICE]));
        assert!(!args(&["nivo", "--type=utility"]));
        let audio = "--utility-sub-type=audio.mojom.AudioService";
        assert!(!args(&["nivo", audio]));
    }
}
