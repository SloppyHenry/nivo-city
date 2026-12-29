//! Letters of the shop signs: measures from `resources/config/neon_letters.json`.

use serde::Deserialize;
use std::collections::HashMap;

/// Height of a capital letter as share of the em.
pub const CAPITAL: f32 = 0.7;

/// `glyphs`: place in the atlas (x, y, width, height), distance from the pen (right, up from
/// the baseline), advance; all in pixels at `em`.
#[derive(Deserialize, Default)]
pub struct Letters {
    pub size: [f32; 2],
    pub em: f32,
    pub glyphs: HashMap<char, [f32; 7]>,
}

/// One letter on a line: middle and size in units of the em, place in the atlas (0..1).
#[derive(Clone, Copy, Debug)]
pub struct Glyph {
    pub at: [f32; 2],
    pub size: [f32; 2],
    pub uv: [f32; 4],
}

impl Letters {
    /// The letters of `text` from the pen at 0 along the baseline, and the width of the line.
    /// Characters the atlas lacks are left out.
    pub fn line(&self, text: &str) -> (Vec<Glyph>, f32) {
        let mut out = Vec::new();
        let mut pen = 0.0;
        for g in text.chars().filter_map(|c| self.glyphs.get(&c)) {
            if g[2] > 0.0 {
                out.push(self.glyph(g, pen));
            }
            pen += g[6] / self.em;
        }
        (out, pen)
    }

    /// The letters of `text` for a column with their rows, and the number of rows. Every letter
    /// is centered on 0; capitals, so that all have one height.
    pub fn column(&self, text: &str) -> (Vec<(usize, Glyph)>, usize) {
        let mut out = Vec::new();
        let mut rows = 0;
        for c in text.chars().flat_map(char::to_uppercase) {
            let Some(g) = self.glyphs.get(&c) else {
                continue;
            };
            if g[2] > 0.0 {
                let mut l = self.glyph(g, 0.0);
                l.at = [0.0, l.at[1] - CAPITAL * 0.5];
                out.push((rows, l));
            }
            rows += 1;
        }
        (out, rows)
    }

    fn glyph(&self, g: &[f32; 7], pen: f32) -> Glyph {
        let [x, y, w, h, right, up, _] = *g;
        Glyph {
            at: [pen + (right + w * 0.5) / self.em, (up - h * 0.5) / self.em],
            size: [w / self.em, h / self.em],
            uv: [
                x / self.size[0],
                y / self.size[1],
                w / self.size[0],
                h / self.size[1],
            ],
        }
    }
}
