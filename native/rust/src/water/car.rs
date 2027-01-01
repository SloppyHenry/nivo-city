//! A car in shallow water: the deeper, the slower, until the engine dies at [`ENGINE_OFF`].
//! What happens then is in [`super::plunge`].

use godot::prelude::*;

/// Water depth (m) from which the car slows down, and where the engine dies.
pub const WET: f32 = 0.15;
pub const ENGINE_OFF: f32 = 0.8;
/// Share of the top speed left right before the engine dies.
const SLOWEST: f32 = 0.2;

/// Share of the top speed at water `depth`.
pub fn top_share(depth: f32) -> f32 {
    if depth <= WET {
        return 1.0;
    }
    let t = ((depth - WET) / (ENGINE_OFF - WET)).clamp(0.0, 1.0);
    1.0 + (SLOWEST - 1.0) * t
}

/// Static interface for GDScript (`ClassDB.class_call_static`).
#[derive(GodotClass)]
#[class(no_init, base = RefCounted)]
pub struct CarWaterNative;

#[godot_api]
impl CarWaterNative {
    #[func]
    fn top_share(depth: f32) -> f32 {
        top_share(depth)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn shallow_water_slows_the_car() {
        assert_eq!(top_share(0.1), 1.0);
        assert!(top_share(0.5) < 0.7 && top_share(0.5) > 0.3);
        assert!((top_share(3.0) - SLOWEST).abs() < 1e-6);
    }
}
