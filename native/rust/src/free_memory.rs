//! Hands memory that is free inside the process back to the system. The allocators keep it after
//! a big city is gone, so the main menu would go on showing the size of the last game.

use godot::prelude::*;

/// Static interface for GDScript (`FreeMemory.give_back`).
#[derive(GodotClass)]
#[class(no_init, base = RefCounted)]
pub struct FreeMemoryNative;

#[godot_api]
impl FreeMemoryNative {
    /// Works on every allocator zone of the process; safe from any thread. Does nothing on
    /// systems whose allocator offers no such call
    /// (on macOS `malloc_zone_pressure_relief` was measured to free nothing).
    #[func]
    fn give_back() {
        give_back()
    }
}

#[cfg(all(target_os = "linux", target_env = "gnu"))]
fn give_back() {
    unsafe extern "C" {
        fn malloc_trim(pad: usize) -> std::ffi::c_int;
    }
    // SAFETY: malloc_trim(3) is thread-safe and takes only the size to keep.
    unsafe { malloc_trim(0) };
}

#[cfg(not(all(target_os = "linux", target_env = "gnu")))]
fn give_back() {}
