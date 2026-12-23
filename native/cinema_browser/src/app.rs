//! Start-up settings of Chromium.

use cef::{rc::*, *};

use crate::browser::Cinema;
use crate::wire::Command;

wrap_browser_process_handler! {
    struct Start { cinema: Cinema }

    impl BrowserProcessHandler {
        fn on_context_initialized(&self) {
            self.cinema.open();
        }
    }
}

wrap_app! {
    pub struct CinemaApp { cinema: Cinema }

    impl App {
        fn on_before_command_line_processing(
            &self,
            _process_type: Option<&CefString>,
            command_line: Option<&mut cef::CommandLine>,
        ) {
            let Some(line) = command_line else { return };
            // The browser keeps no secrets, so it never asks for the user's keychain.
            line.append_switch(Some(&"use-mock-keychain".into()));
            line.append_switch_with_value(Some(&"password-store".into()), Some(&"basic".into()));
            line.append_switch_with_value(
                Some(&"autoplay-policy".into()),
                Some(&"no-user-gesture-required".into()),
            );
            line.append_switch_with_value(
                Some(&"host-resolver-rules".into()),
                Some(&crate::filter::resolver_rules().as_str().into()),
            );
            // No direct connections to other computers past the name resolution.
            line.append_switch_with_value(
                Some(&"force-webrtc-ip-handling-policy".into()),
                Some(&"disable_non_proxied_udp".into()),
            );
            // Chromium would copy its own app into the temporary folder at every start.
            line.append_switch_with_value(
                Some(&"disable-features".into()),
                Some(&"MacAppCodeSignClone".into()),
            );
        }

        fn browser_process_handler(&self) -> Option<BrowserProcessHandler> {
            Some(Start::new(self.cinema.clone()))
        }
    }
}

wrap_task! {
    struct RunCommand { cinema: Cinema, command: Command }

    impl Task {
        fn execute(&self) {
            self.cinema.run(self.command);
        }
    }
}

/// Hands a command to Chromium's main thread.
pub fn post(cinema: &Cinema, command: Command) {
    post_task(
        ThreadId::UI,
        Some(&mut RunCommand::new(cinema.clone(), command)),
    );
}
