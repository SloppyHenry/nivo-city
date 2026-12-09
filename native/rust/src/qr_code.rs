//! QR codes for the game UI (the app download link in the settings): the module grid is
//! computed here, `QrImage` in GDScript only paints it.

use godot::prelude::*;
use qrcode::{Color, EcLevel, QrCode};

#[derive(GodotClass)]
#[class(no_init, base = RefCounted)]
pub struct QrCodeNative;

#[godot_api]
impl QrCodeNative {
    /// Square module grid of `text`, row by row: 1 dark, 0 light. Empty if it doesn't fit.
    /// The side length is the square root of the size.
    #[func]
    fn modules(text: GString) -> PackedByteArray {
        PackedByteArray::from(modules(&text.to_string()).as_slice())
    }
}

/// Module grid with error level M; empty if the text is too long for a QR code.
pub fn modules(text: &str) -> Vec<u8> {
    match QrCode::with_error_correction_level(text, EcLevel::M) {
        Ok(code) => code
            .to_colors()
            .into_iter()
            .map(|c| u8::from(c == Color::Dark))
            .collect(),
        Err(_) => Vec::new(),
    }
}

#[cfg(test)]
mod tests {
    use super::modules;

    #[test]
    fn a_url_gives_a_square_grid_with_finder_corners() {
        let grid = modules("https://www.nivo-game.de/app");
        let side = (grid.len() as f64).sqrt() as usize;
        assert_eq!(side * side, grid.len());
        assert!(side >= 21);
        // The top-left finder pattern: dark border row, light ring inside.
        assert!(grid[..7].iter().all(|&m| m == 1));
        assert_eq!(grid[side + 1], 0);
    }

    #[test]
    fn too_long_text_gives_nothing() {
        assert!(modules(&"x".repeat(5000)).is_empty());
    }
}
