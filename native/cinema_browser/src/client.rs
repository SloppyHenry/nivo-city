//! Chromium's callbacks, passed on to [`Cinema`]. Whatever is not needed is refused.

use cef::{rc::*, *};

use crate::browser::{Cinema, HEIGHT, WIDTH};
use crate::filter::{PAGE_URL, may_open};

type Int = std::os::raw::c_int;

wrap_render_handler! {
    struct Pictures { cinema: Cinema }

    impl RenderHandler {
        fn view_rect(&self, _browser: Option<&mut Browser>, rect: Option<&mut Rect>) {
            if let Some(rect) = rect {
                *rect = Rect { x: 0, y: 0, width: WIDTH, height: HEIGHT };
            }
        }

        fn on_paint(
            &self,
            _browser: Option<&mut Browser>,
            kind: PaintElementType,
            _dirty: Option<&[Rect]>,
            buffer: *const u8,
            width: Int,
            height: Int,
        ) {
            if kind != PaintElementType::default() || buffer.is_null() || width <= 0 || height <= 0 {
                return;
            }
            // SAFETY: Chromium hands over width * height BGRA pixels for the time of this call.
            let pixels = unsafe { std::slice::from_raw_parts(buffer, width as usize * height as usize * 4) };
            self.cinema.picture(pixels, width, height);
        }
    }
}

wrap_audio_handler! {
    struct Sound { cinema: Cinema }

    impl AudioHandler {
        fn audio_parameters(&self, _browser: Option<&mut Browser>, params: Option<&mut AudioParameters>) -> Int {
            params.map(Cinema::sound_format).is_some().into()
        }

        fn on_audio_stream_packet(
            &self,
            _browser: Option<&mut Browser>,
            data: *mut *const f32,
            frames: Int,
            _pts: i64,
        ) {
            if data.is_null() || frames <= 0 {
                return;
            }
            // SAFETY: stereo was asked for in `audio_parameters`, so there are two channels.
            let (left, right) = unsafe { (*data, *data.add(1)) };
            if left.is_null() || right.is_null() {
                return;
            }
            let count = frames as usize;
            // SAFETY: each channel holds `frames` samples for the time of this call.
            let (left, right) =
                unsafe { (std::slice::from_raw_parts(left, count), std::slice::from_raw_parts(right, count)) };
            self.cinema.sound(left, right);
        }
    }
}

wrap_display_handler! {
    struct Console { cinema: Cinema }

    impl DisplayHandler {
        fn on_console_message(
            &self,
            _browser: Option<&mut Browser>,
            _level: LogSeverity,
            message: Option<&CefString>,
            source: Option<&CefString>,
            _line: Int,
        ) -> Int {
            if let (Some(message), Some(source)) = (message, source) {
                self.cinema.console(&source.to_string(), &message.to_string());
            }
            1
        }
    }
}

wrap_life_span_handler! {
    struct Life { cinema: Cinema }

    impl LifeSpanHandler {
        fn on_before_popup(
            &self,
            _browser: Option<&mut Browser>,
            _frame: Option<&mut Frame>,
            _popup_id: Int,
            _target_url: Option<&CefString>,
            _target_frame_name: Option<&CefString>,
            _target_disposition: WindowOpenDisposition,
            _user_gesture: Int,
            _popup_features: Option<&PopupFeatures>,
            _window_info: Option<&mut WindowInfo>,
            _client: Option<&mut Option<Client>>,
            _settings: Option<&mut BrowserSettings>,
            _extra_info: Option<&mut Option<DictionaryValue>>,
            _no_javascript_access: Option<&mut Int>,
        ) -> Int {
            1
        }

        fn on_after_created(&self, browser: Option<&mut Browser>) {
            self.cinema.created(browser);
        }

        fn on_before_close(&self, _browser: Option<&mut Browser>) {
            self.cinema.closed();
        }
    }
}

wrap_download_handler! {
    struct NoDownloads;

    impl DownloadHandler {
        fn can_download(
            &self,
            _browser: Option<&mut Browser>,
            _url: Option<&CefString>,
            _request_method: Option<&CefString>,
        ) -> Int {
            0
        }
    }
}

wrap_permission_handler! {
    struct NoPermissions;

    impl PermissionHandler {
        fn on_request_media_access_permission(
            &self,
            _browser: Option<&mut Browser>,
            _frame: Option<&mut Frame>,
            _requesting_origin: Option<&CefString>,
            _requested_permissions: u32,
            callback: Option<&mut MediaAccessCallback>,
        ) -> Int {
            if let Some(callback) = callback {
                callback.cancel();
            }
            1
        }

        fn on_show_permission_prompt(
            &self,
            _browser: Option<&mut Browser>,
            _prompt_id: u64,
            _requesting_origin: Option<&CefString>,
            _requested_permissions: u32,
            callback: Option<&mut PermissionPromptCallback>,
        ) -> Int {
            if let Some(callback) = callback {
                callback.cont(PermissionRequestResult::DENY);
            }
            1
        }
    }
}

wrap_resource_request_handler! {
    struct Requests { cinema: Cinema }

    impl ResourceRequestHandler {
        fn on_before_resource_load(
            &self,
            _browser: Option<&mut Browser>,
            _frame: Option<&mut Frame>,
            request: Option<&mut Request>,
            _callback: Option<&mut Callback>,
        ) -> ReturnValue {
            match request {
                Some(request) if self.cinema.allows(&url_of(request)) => ReturnValue::CONTINUE,
                _ => ReturnValue::CANCEL,
            }
        }

        fn resource_handler(
            &self,
            _browser: Option<&mut Browser>,
            _frame: Option<&mut Frame>,
            request: Option<&mut Request>,
        ) -> Option<ResourceHandler> {
            (url_of(request?) == PAGE_URL).then(crate::page::handler)
        }

        fn on_protocol_execution(
            &self,
            _browser: Option<&mut Browser>,
            _frame: Option<&mut Frame>,
            _request: Option<&mut Request>,
            allow_os_execution: Option<&mut Int>,
        ) {
            if let Some(allow) = allow_os_execution {
                *allow = 0;
            }
        }
    }
}

wrap_request_handler! {
    struct Navigation { cinema: Cinema }

    impl RequestHandler {
        fn on_before_browse(
            &self,
            _browser: Option<&mut Browser>,
            frame: Option<&mut Frame>,
            request: Option<&mut Request>,
            _user_gesture: Int,
            _is_redirect: Int,
        ) -> Int {
            let (Some(frame), Some(request)) = (frame, request) else { return 1 };
            let url = url_of(request);
            let allowed = may_open(&url, frame.is_main() == 1);
            if !allowed {
                self.cinema.refused(&url);
            }
            (!allowed).into()
        }

        fn on_open_urlfrom_tab(
            &self,
            _browser: Option<&mut Browser>,
            _frame: Option<&mut Frame>,
            _target_url: Option<&CefString>,
            _target_disposition: WindowOpenDisposition,
            _user_gesture: Int,
        ) -> Int {
            1
        }

        fn resource_request_handler(
            &self,
            _browser: Option<&mut Browser>,
            _frame: Option<&mut Frame>,
            _request: Option<&mut Request>,
            _is_navigation: Int,
            _is_download: Int,
            _request_initiator: Option<&CefString>,
            _disable_default_handling: Option<&mut Int>,
        ) -> Option<ResourceRequestHandler> {
            Some(Requests::new(self.cinema.clone()))
        }

        fn on_render_process_terminated(
            &self,
            _browser: Option<&mut Browser>,
            _status: TerminationStatus,
            _error_code: Int,
            _error_string: Option<&CefString>,
        ) {
            self.cinema.event(r#"{"e":"crashed"}"#.into());
        }
    }
}

wrap_client! {
    struct Handlers { cinema: Cinema }

    impl Client {
        fn audio_handler(&self) -> Option<AudioHandler> {
            Some(Sound::new(self.cinema.clone()))
        }

        fn display_handler(&self) -> Option<DisplayHandler> {
            Some(Console::new(self.cinema.clone()))
        }

        fn download_handler(&self) -> Option<DownloadHandler> {
            Some(NoDownloads::new())
        }

        fn life_span_handler(&self) -> Option<LifeSpanHandler> {
            Some(Life::new(self.cinema.clone()))
        }

        fn permission_handler(&self) -> Option<PermissionHandler> {
            Some(NoPermissions::new())
        }

        fn render_handler(&self) -> Option<RenderHandler> {
            Some(Pictures::new(self.cinema.clone()))
        }

        fn request_handler(&self) -> Option<RequestHandler> {
            Some(Navigation::new(self.cinema.clone()))
        }
    }
}

pub fn build(cinema: &Cinema) -> Client {
    Handlers::new(cinema.clone())
}

fn url_of(request: &Request) -> String {
    CefString::from(&request.url()).to_string()
}
