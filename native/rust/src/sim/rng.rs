//! Godots `RandomNumberGenerator` (PCG32, `core/math/random_pcg.h`) bitgleich nachgebaut,
//! damit Rust- und GDScript-Simulation dieselben Würfe machen.

const MULT: u64 = 6364136223846793005;
/// `PCG_DEFAULT_INC_64` aus Godot.
const DEFAULT_INC: u64 = 1442695040888963407;

#[derive(Clone, Debug)]
pub struct GodotRng {
    state: u64,
    inc: u64,
}

impl GodotRng {
    /// Wie `rng.seed = seed` in GDScript.
    pub fn new(seed: u64) -> Self {
        let mut r = Self {
            state: 0,
            inc: (DEFAULT_INC << 1) | 1,
        };
        r.next_u32();
        r.state = r.state.wrapping_add(seed);
        r.next_u32();
        r
    }

    /// Aktueller Zustand (`rng.state`), zum Übergeben zwischen GDScript und Rust.
    pub fn state(&self) -> u64 {
        self.state
    }

    /// Wie `rng.state = state` (Inkrement bleibt der Standard).
    pub fn with_state(state: u64) -> Self {
        Self {
            state,
            inc: (DEFAULT_INC << 1) | 1,
        }
    }

    pub fn next_u32(&mut self) -> u32 {
        let old = self.state;
        self.state = old.wrapping_mul(MULT).wrapping_add(self.inc);
        let xorshifted = (((old >> 18) ^ old) >> 27) as u32;
        let rot = (old >> 59) as u32;
        xorshifted.rotate_right(rot)
    }

    fn bounded(&mut self, bound: u32) -> u32 {
        let threshold = bound.wrapping_neg() % bound;
        loop {
            let r = self.next_u32();
            if r >= threshold {
                return r % bound;
            }
        }
    }

    /// `randf()`: f32 in [0, 1), Godots Variante mit CLZ.
    pub fn randf(&mut self) -> f64 {
        let proto = self.next_u32();
        if proto == 0 {
            return 0.0;
        }
        let mant = (self.next_u32() | 0x8000_0001) as f32;
        let exp = -32 - proto.leading_zeros() as i32;
        (mant * 2f32.powi(exp)) as f64
    }

    /// `randf_range(from, to)`: Godot rechnet `from + (to - from) * randf()` in f32
    /// (gegen Godot 4.7 geprüft, tests/unit/test_lane_sim_rust.gd).
    pub fn randf_range(&mut self, from: f64, to: f64) -> f64 {
        let r = self.randf() as f32;
        (from as f32 + (to as f32 - from as f32) * r) as f64
    }

    /// `randi_range(from, to)` (beide Grenzen enthalten).
    pub fn randi_range(&mut self, from: i32, to: i32) -> i32 {
        if from == to {
            return from;
        }
        let bounds = (to as i64 - from as i64).unsigned_abs() as u32 + 1;
        let r = self.bounded(bounds) as i32;
        if from < to { from + r } else { to + r }
    }
}
