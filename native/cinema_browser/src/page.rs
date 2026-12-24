//! Answers the request for the player page from memory.

use std::sync::{Arc, Mutex};

use cef::{rc::*, *};

const PAGE: &[u8] = include_bytes!("page.html");

/// Holds for the page and every frame in it, so Chromium never looks for devices.
const NO_DEVICES: &str = "camera=(), microphone=(), display-capture=(), geolocation=(), midi=(), usb=(), serial=(), hid=()";

wrap_resource_handler! {
    pub struct PageHandler {
        sent: Arc<Mutex<usize>>,
    }

    impl ResourceHandler {
        fn open(
            &self,
            _request: Option<&mut Request>,
            handle_request: Option<&mut i32>,
            _callback: Option<&mut Callback>,
        ) -> i32 {
            if let Some(now) = handle_request {
                *now = 1;
            }
            1
        }

        fn response_headers(
            &self,
            response: Option<&mut Response>,
            response_length: Option<&mut i64>,
            _redirect_url: Option<&mut CefString>,
        ) {
            if let Some(response) = response {
                response.set_status(200);
                response.set_mime_type(Some(&"text/html".into()));
                response.set_charset(Some(&"utf-8".into()));
                response.set_header_by_name(
                    Some(&"Permissions-Policy".into()),
                    Some(&NO_DEVICES.into()),
                    1,
                );
            }
            if let Some(length) = response_length {
                *length = PAGE.len() as i64;
            }
        }

        fn read(
            &self,
            data_out: *mut u8,
            bytes_to_read: i32,
            bytes_read: Option<&mut i32>,
            _callback: Option<&mut ResourceReadCallback>,
        ) -> i32 {
            let mut sent = self.sent.lock().unwrap_or_else(|e| e.into_inner());
            let count = (PAGE.len() - *sent).min(bytes_to_read.max(0) as usize);
            if let Some(read) = bytes_read {
                *read = count as i32;
            }
            if count == 0 || data_out.is_null() {
                return 0;
            }
            // SAFETY: Chromium provides `bytes_to_read` writable bytes, `count` is not larger.
            unsafe { std::ptr::copy_nonoverlapping(PAGE[*sent..].as_ptr(), data_out, count) };
            *sent += count;
            1
        }
    }
}

pub fn handler() -> ResourceHandler {
    PageHandler::new(Arc::new(Mutex::new(0)))
}
