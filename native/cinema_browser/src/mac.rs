//! Chromium needs an own application class on macOS. The browser has no window and no Dock icon.

use std::cell::Cell;

use cef::application_mac::{CefAppProtocol, CrAppControlProtocol, CrAppProtocol};
use objc2::rc::Retained;
use objc2::runtime::Bool;
use objc2::{DefinedClass, MainThreadMarker, define_class, extern_methods, msg_send};
use objc2_app_kit::{NSApplication, NSApplicationActivationPolicy, NSEvent};

#[derive(Default)]
pub struct Ivars {
    handling: Cell<Bool>,
}

define_class!(
    // SAFETY: NSApplication may be subclassed, the class has no Drop.
    #[unsafe(super(NSApplication))]
    #[ivars = Ivars]
    pub struct CinemaApplication;

    impl CinemaApplication {
        #[unsafe(method(sendEvent:))]
        unsafe fn send_event(&self, event: &NSEvent) {
            let before = self.ivars().handling.replace(Bool::YES);
            let _: () = unsafe { msg_send![super(self), sendEvent: event] };
            self.ivars().handling.set(before);
        }
    }

    unsafe impl CrAppProtocol for CinemaApplication {
        #[unsafe(method(isHandlingSendEvent))]
        unsafe fn is_handling(&self) -> Bool {
            self.ivars().handling.get()
        }
    }

    unsafe impl CrAppControlProtocol for CinemaApplication {
        #[unsafe(method(setHandlingSendEvent:))]
        unsafe fn set_handling(&self, handling: Bool) {
            self.ivars().handling.set(handling);
        }
    }

    unsafe impl CefAppProtocol for CinemaApplication {}
);

impl CinemaApplication {
    extern_methods! {
        #[unsafe(method(sharedApplication))]
        fn shared(mtm: MainThreadMarker) -> Retained<Self>;
    }
}

pub fn prepare() {
    let mtm = MainThreadMarker::new().expect("main thread");
    CinemaApplication::shared(mtm).setActivationPolicy(NSApplicationActivationPolicy::Prohibited);
}
