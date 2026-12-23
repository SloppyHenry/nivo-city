//! Ground of the preview: shaded terrain, water and contour lines.

use crate::map::Map;
use crate::preview::{GROUND, Image, Rgb, WATER};

const LOW: Rgb = [22, 34, 30];
const HIGH: Rgb = [92, 84, 70];
const CONTOUR: Rgb = [150, 138, 110];

/// Height between two contour lines: at most 12 lines over the heights inside the picture;
/// None on flat ground.
pub fn contour_step(map: &Map, box_: [f32; 4]) -> Option<f32> {
    let t = map.terrain.as_ref()?;
    let (mut lo, mut hi) = (f32::MAX, f32::MIN);
    for (i, h) in t.heights.iter().enumerate() {
        let c = t.center(i);
        if c.0 >= box_[0] && c.0 <= box_[2] && c.1 >= box_[1] && c.1 <= box_[3] {
            (lo, hi) = (lo.min(*h), hi.max(*h));
        }
    }
    let steps = [1.0, 2.0, 5.0, 10.0, 20.0, 50.0];
    (hi - lo > 2.0).then(|| {
        let fits = |s: &&f32| (hi - lo) / **s <= 12.0;
        *steps.iter().find(fits).unwrap_or(&50.0)
    })
}

pub fn draw(map: &Map, img: &mut Image, contours: Option<f32>) {
    let Some(t) = &map.terrain else {
        return;
    };
    let water = t.water_view(map.canal());
    let (lo, hi) = t
        .heights
        .iter()
        .fold((f32::MAX, f32::MIN), |a, h| (a.0.min(*h), a.1.max(*h)));
    let span = (hi - lo).max(1.0);
    for y in 0..img.h {
        for x in 0..img.w {
            let p = img.world(x, y);
            if water.is_water(p[0], p[1]) {
                img.set(x as i64, y as i64, WATER, 1.0);
                continue;
            }
            let h = t.height_at(p[0], p[1]);
            let e = img.mpp.max(2.0);
            let gx = t.height_at(p[0] + e, p[1]) - t.height_at(p[0] - e, p[1]);
            let gz = t.height_at(p[0], p[1] + e) - t.height_at(p[0], p[1] - e);
            let shade = (1.0 - (gx + gz) / (2.0 * e) * 0.9).clamp(0.4, 1.6);
            let k = (h - lo) / span;
            let c = match contours {
                Some(_) => mix(LOW, HIGH, k).map(f32::from),
                None => GROUND.map(|v| f32::from(v) * (0.6 + 0.8 * k)),
            };
            let c = c.map(|v| (v * shade).clamp(0.0, 255.0) as u8);
            img.set(x as i64, y as i64, c, 1.0);
            let line = |s: f32| {
                let band = |h: f32| (h / s).floor();
                band(h) != band(t.height_at(p[0] + img.mpp, p[1]))
                    || band(h) != band(t.height_at(p[0], p[1] + img.mpp))
            };
            if let Some(s) = contours.filter(|s| line(*s)) {
                // Every fifth line is stronger.
                let a = if line(s * 5.0) { 0.85 } else { 0.4 };
                img.set(x as i64, y as i64, CONTOUR, a);
            }
        }
    }
}

fn mix(a: Rgb, b: Rgb, t: f32) -> Rgb {
    std::array::from_fn(|i| (f32::from(a[i]) + (f32::from(b[i]) - f32::from(a[i])) * t) as u8)
}
