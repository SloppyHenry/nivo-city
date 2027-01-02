//! Stones in a running bond, all a bit different: height, lean, gloss, broken corners.

/// Edge of the texture (px); it covers as much ground as the slab texture with its 64 px.
pub const SIZE: usize = 512;
const TEXTURE: f32 = 64.0;
/// A stone and its joint in px of the slab texture; the joint lies at its left and upper edge.
const STONE: [f32; 2] = [16.0, 8.0];
const JOINT: f32 = 1.0;
/// Width of the rounded edge (px of the slab texture).
const EDGE: f32 = 0.6;
/// How much lower a stone may lie, and how much its ends may differ.
const LOWER: f32 = 0.3;
const ASKEW: f32 = 0.16;
/// Share of stones with a broken corner, and what is left of their height there.
const BROKEN: f32 = 0.3;
const STUMP: f32 = 0.45;
/// Share and depth of pits in the stones.
const PITS: f32 = 0.09;
const PIT: f32 = 0.05;
/// Lean of whole stones on top of their real one, which would be too small to see (1/m).
const LEAN: f32 = 2.4;
/// Steepest slope the texture can hold (heights per meter), pixels per meter.
const STEEPEST: f32 = 50.0;
const PER_METER: f32 = SIZE as f32 / 4.0;

struct Point {
    height: f32,
    lean: [f32; 2],
    gloss: f32,
}

/// Evenly spread value 0..1 of a stone or pixel.
fn roll(x: i32, y: i32, what: u32) -> f32 {
    let mut h = (x as u32).wrapping_mul(0x9E37_79B1)
        ^ (y as u32).wrapping_mul(0x85EB_CA77)
        ^ what.wrapping_mul(0xC2B2_AE3D);
    h = (h ^ (h >> 15)).wrapping_mul(0x2C1B_3C6D);
    h = (h ^ (h >> 12)).wrapping_mul(0x297A_2D39);
    ((h ^ (h >> 15)) >> 8) as f32 / (1 << 24) as f32
}

fn soft(x: f32) -> f32 {
    let x = x.clamp(0.0, 1.0);
    x * x * (3.0 - 2.0 * x)
}

/// What is left of the height near a broken corner: a block is missing, not a round bite.
fn corner(stone: [i32; 2], at: [f32; 2]) -> f32 {
    let [c, r] = stone;
    if roll(c, r, 5) >= BROKEN {
        return 1.0;
    }
    let size = [1.0 + (roll(c, r, 6) * 2.0).floor(), 1.0];
    let right = roll(c, r, 7) < 0.5;
    let low = roll(c, r, 8) < 0.5;
    let x = if right {
        STONE[0] - at[0]
    } else {
        at[0] - JOINT
    };
    let y = if low { STONE[1] - at[1] } else { at[1] - JOINT };
    let outside = (x - size[0]).max(y - size[1]);
    STUMP + (1.0 - STUMP) * soft(outside / (EDGE * 0.5))
}

/// `x`, `y` in px of the slab texture.
fn point(x: f32, y: f32) -> Point {
    let row = (y / STONE[1]).floor();
    let shifted = (x - row.rem_euclid(2.0) * STONE[0] * 0.5).rem_euclid(TEXTURE);
    let col = (shifted / STONE[0]).floor();
    let at = [shifted - col * STONE[0], y - row * STONE[1]];
    let (c, r) = (col as i32, row as i32);
    let inside = (at[0] - JOINT)
        .min(STONE[0] - at[0])
        .min(at[1] - JOINT)
        .min(STONE[1] - at[1]);
    let swing = |what: u32| roll(c, r, what) - 0.5;
    let mut top = 1.0 - LOWER * roll(c, r, 0) - ASKEW * 0.5;
    top += ASKEW * swing(1) * (at[0] / STONE[0] - 0.5) * 2.0;
    top += ASKEW * swing(2) * (at[1] / STONE[1] - 0.5) * 2.0;
    if roll(shifted as i32, y as i32, 3) < PITS {
        top -= PIT;
    }
    let edge = soft(inside / EDGE);
    Point {
        height: (top * edge * corner([c, r], at)).clamp(0.0, 1.0),
        lean: [swing(1) * 2.0 * LEAN * edge, swing(2) * 2.0 * LEAN * edge],
        gloss: 0.5 + swing(4) * edge,
    }
}

fn byte(x: f32) -> u8 {
    (x.clamp(0.0, 1.0) * 255.0).round() as u8
}

pub fn bake() -> Vec<u8> {
    let scale = TEXTURE / SIZE as f32;
    let points: Vec<Point> = (0..SIZE * SIZE)
        .map(|i| {
            let (x, y) = (i % SIZE, i / SIZE);
            point((x as f32 + 0.5) * scale, (y as f32 + 0.5) * scale)
        })
        .collect();
    let height = |x: usize, y: usize| points[(y % SIZE) * SIZE + x % SIZE].height;
    let mut out = Vec::with_capacity(SIZE * SIZE * 4);
    for y in 0..SIZE {
        for x in 0..SIZE {
            let p = &points[y * SIZE + x];
            let along = height(x + SIZE - 1, y) - height(x + 1, y);
            let across = height(x, y + SIZE - 1) - height(x, y + 1);
            let slope = |fall: f32, lean: f32| {
                byte(0.5 + (fall * 0.5 * PER_METER + lean) / (2.0 * STEEPEST))
            };
            out.extend([
                byte(p.height),
                slope(along, p.lean[0]),
                slope(across, p.lean[1]),
                byte(p.gloss),
            ]);
        }
    }
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    fn at(data: &[u8], x: f32, y: f32) -> [u8; 4] {
        let px = |v: f32| (v / TEXTURE * SIZE as f32) as usize;
        let i = (px(y) * SIZE + px(x)) * 4;
        [data[i], data[i + 1], data[i + 2], data[i + 3]]
    }

    #[test]
    fn joints_lie_deep_and_stones_differ() {
        let data = bake();
        assert_eq!(data.len(), SIZE * SIZE * 4);
        // The joints of the slab texture: first pixel of a stone, every other row shifted.
        assert_eq!(at(&data, 0.5, 4.0)[0], 0);
        assert_eq!(at(&data, 8.0, 0.5)[0], 0);
        assert_eq!(at(&data, 8.5, 12.0)[0], 0);
        let tops: Vec<u8> = (0..4)
            .map(|c| at(&data, c as f32 * 16.0 + 8.5, 4.5)[0])
            .collect();
        assert!(tops.iter().all(|h| *h > 130), "{tops:?}");
        assert!(
            tops.iter().max().unwrap() - tops.iter().min().unwrap() > 8,
            "{tops:?}"
        );
    }

    #[test]
    fn edges_lean_outwards() {
        let data = bake();
        // Beside the left joint the surface leans to -x, at the right end of the stone to +x.
        let left: Vec<u8> = (0..4)
            .map(|c| at(&data, c as f32 * 16.0 + 1.3, 4.5)[1])
            .collect();
        let right: Vec<u8> = (0..4)
            .map(|c| at(&data, c as f32 * 16.0 + 15.7, 4.5)[1])
            .collect();
        assert!(left.iter().all(|s| *s < 110), "{left:?}");
        assert!(right.iter().all(|s| *s > 146), "{right:?}");
    }

    #[test]
    fn some_corners_are_broken() {
        let broken = (0..8)
            .flat_map(|r| (0..4).map(move |c| roll(c, r, 5)))
            .filter(|x| *x < BROKEN)
            .count();
        assert!((3..=18).contains(&broken), "{broken} of 32");
    }
}
