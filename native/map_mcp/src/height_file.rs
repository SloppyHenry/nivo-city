//! Terrain from a height field file (`terrain_from_file`): raw little-endian float32 samples.

use crate::map::Map;
use crate::sculpt;
use crate::terrain::{MAX_CELLS, MAX_HEIGHT, MIN_HEIGHT};
use crate::water::grid::Grid;
use serde_json::{Value, json};
use std::path::Path;

/// Ground below this height is sea.
const SEA: f32 = crate::map_check::water::SEA_LEVEL;

pub struct HeightFile {
    heights: Vec<f32>,
    first: [f32; 2],
    step: f32,
    size: [usize; 2],
}

impl HeightFile {
    /// `first` = (x, z) of the first sample, `size` = samples per row and rows.
    pub fn read(
        path: &Path,
        first: [f32; 2],
        step: f32,
        size: [usize; 2],
    ) -> Result<HeightFile, String> {
        let n = size[0].saturating_mul(size[1]);
        if size[0] < 2 || size[1] < 2 || n > MAX_CELLS {
            return Err(format!(
                "cols and rows: at least 2, together at most {MAX_CELLS} samples"
            ));
        }
        if !(1.0..=100.0).contains(&step) {
            return Err("step: 1-100 m".into());
        }
        // Size first: a wrong file is refused without reading it.
        let meta = std::fs::symlink_metadata(path).map_err(|e| format!("file: {e}"))?;
        if !meta.is_file() || meta.len() != n as u64 * 4 {
            return Err(format!(
                "file: {} bytes, expected {} ({} x {} samples of 4 bytes)",
                meta.len(),
                n * 4,
                size[0],
                size[1]
            ));
        }
        let bytes = std::fs::read(path).map_err(|e| format!("file: {e}"))?;
        let heights: Vec<f32> = bytes
            .as_chunks::<4>()
            .0
            .iter()
            .map(|c| f32::from_le_bytes(*c))
            .collect();
        if heights.len() != n || heights.iter().any(|h| !h.is_finite()) {
            return Err("file: holds samples that are no numbers".into());
        }
        Ok(HeightFile {
            heights,
            first,
            step,
            size,
        })
    }

    /// Replaces heights and water of the map; ground under streets and houses stays.
    pub fn apply(&self, map: &mut Map) -> Result<Value, String> {
        map.terrain_mut(sculpt::margin())?;
        let mut t = map.terrain.take().expect("terrain");
        let keep = sculpt::keep_mask(map, &t);
        let src = Grid {
            heights: &self.heights,
            cols: self.size[0] as i32,
            rows: self.size[1] as i32,
            // The grid keeps its heights at the cell centres.
            ox: self.first[0] - self.step * 0.5,
            oz: self.first[1] - self.step * 0.5,
            cell: self.step,
        };
        let last = [0, 1].map(|k| self.first[k] + (self.size[k] - 1) as f32 * self.step);
        let (mut lo, mut hi, mut sea, mut kept) = (f32::MAX, f32::MIN, 0, 0);
        for (i, k) in keep.iter().enumerate() {
            if *k != 0 {
                kept += 1;
                continue;
            }
            let c = t.center(i);
            let h = src
                .height_at(
                    c.0.clamp(self.first[0], last[0]),
                    c.1.clamp(self.first[1], last[1]),
                )
                .clamp(MIN_HEIGHT, MAX_HEIGHT);
            t.heights[i] = h;
            t.water[i] = u8::from(h < SEA);
            sea += usize::from(h < SEA);
            lo = lo.min(h);
            hi = hi.max(h);
        }
        t.rivers.clear();
        t.lakes.clear();
        map.terrain = Some(t);
        sculpt::refit_streets(map);
        Ok(
            json!({"ok": true, "min_height": lo, "max_height": hi, "sea_cells": sea, "kept_cells": kept}),
        )
    }
}
