//! A car going over an edge into the water: it tips over the edge on its wheels and belly,
//! falls with the speed and turn it had, dives in, comes up once, slowly and low, fills from the
//! first moment on (front and one side first), sinks nose first and comes to rest on the bed. One rigid body for the
//! player's car, a car left behind and the cars of the other players.
//!
//! All forces are per mass (m/s²). Angles in Godot's `rotation` sense (YXZ): pitch positive
//! = nose down, roll positive = the +x side up. Body axes: s = +x (left), u = up, f = front.

const G: f32 = 9.81;
/// Substeps per frame.
const SUBSTEPS: usize = 6;
/// Ground contact: spring and damping per point, and how deep a point may sit in the edge of
/// a street before that counts as a wall beside it (m).
const SPRING: f32 = 90.0;
const DAMP: f32 = 7.0;
const WALL: f32 = 0.45;
/// Friction of the rolling wheels, of the belly on an edge and of everything on the soft bed.
const ROLL: f32 = 0.02;
const SCRAPE: f32 = 0.25;
const BED: f32 = 0.9;
/// The most weight (m/s²) a point rubs with on the bed, for a calm landing.
const BED_MOST: f32 = 3.0;
/// Pushed away from a wall the car fell down beside (m/s).
const OFF_WALL: f32 = 1.6;
/// Water: lift of the whole hull over the weight while it is empty, and what is left of it in a
/// full car (shares of the weight): heavy, it lies low at once and goes down slowly.
const SPARE: f32 = 1.6;
const SUNK: f32 = 0.86;
/// Drag per metre (ahead, sideways, down) and the slow damping (1/s) the same ways.
const DRAG: [f32; 3] = [1.1, 1.2, 0.35];
const DAMP_WATER: [f32; 3] = [1.5, 1.6, 2.0];
/// Up it must drag all the water along: more damping (1/s) than any bouncing survives.
const DAMP_UP: f32 = 8.5;
/// Mass per area (kg/m²) of a car; what is heavier for its size is slower in everything.
const PLAIN: f32 = 193.0;
/// The soft bed takes the bounce out of a car.
const DAMP_BED: f32 = 22.0;
const SPIN_WATER: f32 = 2.6;
/// Height of the floating box over the wheels' contact and its own height (m).
const SILL: f32 = 0.2;
const HULL: f32 = 1.0;
/// Water runs in from the first moment, fast at first: time constant (s) of the front and the
/// rear, this share faster on the heavy side and slower on the other.
const FLOOD: [f32; 2] = [3.3, 5.4];
const FLOOD_SIDE: f32 = 0.14;
/// Under water the pressure drives it in: so much faster per metre over the roof, at most at 3 m.
const PRESSURE: f32 = 1.5;
/// Not yet while it dives in from the fall: from this time (s) on, fully after as long again.
const PRESSED_FROM: f32 = 3.5;
/// The flow goes on until the quarter is full, not for ever.
const BRIM: f32 = 1.03;
/// Steepest nose down or up (rad).
const STEEP: f32 = 1.35;
/// Lights: steady this long in the water (s), then flickering, then out.
const LIGHT_STEADY: f32 = 1.2;
const LIGHT_OUT: f32 = 5.5;

/// The current slows down towards the bed, from this height (m) over it on: a full car hardly
/// weighs anything there, yet the river must neither push it along nor tip it over.
const CURRENT_FROM: f32 = 3.0;

/// Lying still on the bed: slower than this (m/s, rad/s) for this long (s).
const STILL: f32 = 0.08;
const STILL_TURN: f32 = 0.05;
const STILL_FOR: f32 = 1.0;
/// A resting car wakes up when it is moved this far (m) or turned (rad), or when street, water
/// or bed under it change this much (m).
const MOVED: f32 = 0.3;
const TURNED: f32 = 0.1;
const CHANGED: f32 = 0.05;

/// Number of probed points: four wheels (front +x, front -x, rear +x, rear -x), two under the
/// belly (front, rear).
pub const POINTS: usize = 6;

#[derive(Clone, Copy, Debug, PartialEq)]
pub enum Phase {
    /// On its wheels or belly at the edge, or in the air.
    Fall,
    Float,
    Sink,
    Rest,
}

/// Under one point: street or land there (NAN: none), water level (NAN: dry), bed, flow.
#[derive(Clone, Copy, Debug)]
pub struct Probe {
    pub road: f32,
    pub level: f32,
    pub bed: f32,
    pub flow: [f32; 2],
}

/// Size of the car: mass (kg), width, length, wheelbase, track, height of the centre of mass.
#[derive(Clone, Copy, Debug)]
pub struct Size {
    pub mass: f32,
    pub width: f32,
    pub length: f32,
    pub base: f32,
    pub track: f32,
    pub cg: f32,
}

#[derive(Clone, Debug)]
pub struct Plunge {
    pub size: Size,
    pub phase: Phase,
    /// Centre of mass (x, y, z) and its velocity.
    pub at: [f32; 3],
    pub vel: [f32; 3],
    pub yaw: f32,
    pub pitch: f32,
    pub roll: f32,
    pub yaw_rate: f32,
    pub pitch_rate: f32,
    pub roll_rate: f32,
    /// How full the quarters are (0..1): front +x, front -x, rear +x, rear -x.
    pub flood: [f32; 4],
    /// Side that fills first: +x (1, the driver's) or -x (-1).
    heavy: f32,
    /// Seconds since it first touched the water; 0 before.
    pub wet_time: f32,
    /// Speed (m/s) it hit the water with in the last step; 0 otherwise.
    pub hit: f32,
    still: f32,
    /// Where a resting car lies; it is not computed until something wakes it.
    rest: Option<Lying>,
}

/// Place, heading and ground of a car at rest.
#[derive(Clone, Copy, Debug)]
struct Lying {
    at: V3,
    yaw: f32,
    ground: [Probe; POINTS],
}

impl Lying {
    fn same(&self, at: V3, yaw: f32, ground: &[Probe; POINTS]) -> bool {
        let near = |a: f32, b: f32| (a.is_nan() && b.is_nan()) || (a - b).abs() < CHANGED;
        let moved = [0, 1, 2].map(|i| (at[i] - self.at[i]).powi(2));
        moved.iter().sum::<f32>() < MOVED * MOVED
            && (yaw - self.yaw).abs() < TURNED
            && self
                .ground
                .iter()
                .zip(ground)
                .all(|(a, b)| near(a.road, b.road) && near(a.level, b.level) && near(a.bed, b.bed))
    }
}

type V3 = [f32; 3];

impl Plunge {
    /// Takes over a car with its origin (between the wheels, on the ground) at `origin`.
    pub fn new(size: Size, origin: V3, angles: V3, vel: V3, rates: V3) -> Self {
        let mut p = Plunge {
            size,
            phase: Phase::Fall,
            at: origin,
            vel,
            yaw: angles[0],
            pitch: angles[1],
            roll: angles[2],
            yaw_rate: rates[0],
            pitch_rate: rates[1],
            roll_rate: rates[2],
            flood: [0.0; 4],
            heavy: 1.0,
            wet_time: 0.0,
            hit: 0.0,
            still: 0.0,
            rest: None,
        };
        let up = p.turned([0.0, size.cg, 0.0]);
        p.at = [0, 1, 2].map(|i| origin[i] + up[i]);
        p
    }

    /// A car that has long been lying on the bed.
    pub fn sunk(size: Size, origin: V3, yaw: f32) -> Self {
        let mut p = Plunge::new(size, origin, [yaw, 0.05, 0.0], [0.0; 3], [0.0; 3]);
        p.flood = [1.0; 4];
        p.wet_time = 60.0;
        p.phase = Phase::Sink;
        p
    }

    /// Body offset (s, u, f) as an offset along (side, up, ahead) of the heading.
    fn leaned(&self, r: V3) -> V3 {
        let (sr, cr) = self.roll.sin_cos();
        let (sp, cp) = self.pitch.sin_cos();
        let (x, y) = (r[0] * cr - r[1] * sr, r[0] * sr + r[1] * cr);
        [x, y * cp - r[2] * sp, y * sp + r[2] * cp]
    }

    /// Side and ahead of the heading as a world direction (x, z).
    fn flat(&self, side: f32, ahead: f32) -> [f32; 2] {
        let (s, c) = self.yaw.sin_cos();
        [side * c + ahead * s, -side * s + ahead * c]
    }

    /// Body offset as a world offset.
    fn turned(&self, r: V3) -> V3 {
        let l = self.leaned(r);
        let w = self.flat(l[0], l[2]);
        [w[0], l[1], w[1]]
    }

    /// Where the origin of the car's model is now.
    pub fn origin(&self) -> V3 {
        let d = self.turned([0.0, -self.size.cg, 0.0]);
        [0, 1, 2].map(|i| self.at[i] + d[i])
    }

    /// Body offsets of the probed points from the centre of mass.
    fn offsets(&self) -> [V3; POINTS] {
        let (b, t, cg) = (self.size.base * 0.5, self.size.track * 0.5, self.size.cg);
        let belly = SILL - cg;
        [
            [t, -cg, b],
            [-t, -cg, b],
            [t, -cg, -b],
            [-t, -cg, -b],
            [0.0, belly, b * 0.45],
            [0.0, belly, -b * 0.45],
        ]
    }

    /// World positions of the points the next step needs probes for.
    pub fn points(&self) -> [V3; POINTS] {
        self.offsets().map(|r| {
            let w = self.turned(r);
            [0, 1, 2].map(|i| self.at[i] + w[i])
        })
    }

    /// Speed along the heading (m/s).
    pub fn ahead(&self) -> f32 {
        let (s, c) = self.yaw.sin_cos();
        self.vel[0] * s + self.vel[2] * c
    }

    /// Do the lamps shine? They flicker once water got in.
    pub fn lit(&self) -> bool {
        let t = self.wet_time;
        if t < LIGHT_STEADY {
            return true;
        }
        if t > LIGHT_OUT {
            return false;
        }
        let gone = (t - LIGHT_STEADY) / (LIGHT_OUT - LIGHT_STEADY);
        let noise = ((t * 9.0).floor() * 12.9898).sin() * 43_758.547;
        noise - noise.floor() > gone
    }

    /// How deep the roof is under water `level` (m, negative above).
    pub fn roof_under(&self, level: f32) -> f32 {
        level - (self.at[1] + self.turned([0.0, SILL + HULL + 0.1 - self.size.cg, 0.0])[1])
    }

    pub fn step(&mut self, probes: &[Probe; POINTS], dt: f32) {
        self.hit = 0.0;
        if let Some(lying) = &self.rest {
            if lying.same(self.at, self.yaw, probes) {
                self.wet_time += dt;
                return;
            }
            self.wake();
        }
        let was_wet = self.wet_time > 0.0;
        let fall = self.vel.iter().map(|v| v * v).sum::<f32>().sqrt();
        let h = dt / SUBSTEPS as f32;
        let mut wet = 0.0;
        let mut bed = false;
        for _ in 0..SUBSTEPS {
            let (w, b) = self.substep(probes, h);
            wet = w;
            bed = b;
        }
        if wet > 0.0 || was_wet {
            self.wet_time += dt;
            if !was_wet {
                self.hit = fall;
                self.heavy = if self.roll > 0.03 { -1.0 } else { 1.0 };
            }
            let level = probes.iter().map(|p| p.level).find(|l| l.is_finite());
            self.fill(level.map_or(0.0, |l| self.roof_under(l)), dt);
        }
        self.settle(wet, bed, dt);
        if self.phase == Phase::Rest {
            self.vel = [0.0; 3];
            (self.yaw_rate, self.pitch_rate, self.roll_rate) = (0.0, 0.0, 0.0);
            self.rest = Some(Lying {
                at: self.at,
                yaw: self.yaw,
                ground: *probes,
            });
        }
    }

    /// A resting car is computed again, until it has been lying still anew.
    pub fn wake(&mut self) {
        if self.rest.take().is_some() {
            self.still = 0.0;
            self.phase = Phase::Sink;
        }
    }

    /// Moves it from outside by `by` and turns it by `yaw`; more than a little wakes it.
    pub fn nudge(&mut self, by: V3, yaw: f32) {
        self.at = [0, 1, 2].map(|i| self.at[i] + by[i]);
        self.yaw += yaw;
    }

    /// Water runs in, the roof `under` m below the surface.
    fn fill(&mut self, under: f32, dt: f32) {
        let pressed = (self.wet_time / PRESSED_FROM - 1.0).clamp(0.0, 1.0);
        let big = self.light() * (1.0 + PRESSURE * pressed * under.clamp(0.0, 3.0));
        for (i, full) in self.flood.iter_mut().enumerate() {
            let side = if i % 2 == 0 { self.heavy } else { -self.heavy };
            let rate = (1.0 + side * FLOOD_SIDE) * big / FLOOD[i / 2];
            *full = (*full + (BRIM - *full) * rate * dt).min(1.0);
        }
    }

    /// How light it is for its size: 1 = a car, a bus or truck less.
    fn light(&self) -> f32 {
        let s = &self.size;
        (PLAIN * s.width * s.length / s.mass).clamp(0.3, 1.1)
    }

    /// Share of water inside (0..1).
    pub fn filled(&self) -> f32 {
        self.flood.iter().sum::<f32>() * 0.25
    }

    fn settle(&mut self, wet: f32, bed: bool, dt: f32) {
        let turning = [self.yaw_rate, self.pitch_rate, self.roll_rate];
        let slow = self.vel.iter().all(|v| v.abs() < STILL)
            && turning.iter().all(|r| r.abs() < STILL_TURN);
        self.still = if slow && bed { self.still + dt } else { 0.0 };
        self.phase = if self.wet_time <= 0.0 {
            Phase::Fall
        } else if self.still > STILL_FOR && self.filled() >= 1.0 {
            Phase::Rest
        } else if wet > 0.97 && self.filled() > 0.5 {
            Phase::Sink
        } else {
            Phase::Float
        };
    }

    /// Returns the share of the hull under water and whether it touches the bed.
    fn substep(&mut self, probes: &[Probe; POINTS], h: f32) -> (f32, bool) {
        let mut acc = [0.0, -G, 0.0];
        let mut spin = [0.0; 3];
        let mut bed = false;
        let offsets = self.offsets();
        for (i, p) in probes.iter().enumerate() {
            let r = self.leaned(offsets[i]);
            bed |= self.contact(i, r, p, &mut acc, &mut spin);
        }
        let wet = self.water(probes, &mut acc, &mut spin);
        // Turning inertia of the box, per mass.
        let s = &self.size;
        let tall = 1.4f32.powi(2);
        let kp = (s.length * s.length + tall) / 12.0;
        let kr = (s.width * s.width + tall) / 12.0;
        let ky = (s.length * s.length + s.width * s.width) / 12.0;
        let calm = (-SPIN_WATER * wet * h).exp();
        self.pitch_rate = (self.pitch_rate + spin[0] / kp * h) * calm;
        self.yaw_rate = (self.yaw_rate + spin[1] / ky * h) * calm;
        self.roll_rate = (self.roll_rate + spin[2] / kr * h) * calm;
        self.pitch += self.pitch_rate * h;
        if self.pitch.abs() > STEEP {
            self.pitch = STEEP.copysign(self.pitch);
            self.pitch_rate = 0.0;
        }
        self.roll += self.roll_rate * h;
        self.yaw += self.yaw_rate * h;
        for (i, a) in acc.iter().enumerate() {
            self.vel[i] += a * h;
            self.at[i] += self.vel[i] * h;
        }
        (wet, bed)
    }

    /// Velocity of the point at the leaned offset `r` along (side, up, ahead).
    fn speed_at(&self, r: V3) -> V3 {
        let (s, c) = self.yaw.sin_cos();
        let side = self.vel[0] * c - self.vel[2] * s;
        let ahead = self.vel[0] * s + self.vel[2] * c;
        [
            side - self.roll_rate * r[1] + self.yaw_rate * r[2],
            self.vel[1] + self.roll_rate * r[0] - self.pitch_rate * r[2],
            ahead + self.pitch_rate * r[1] - self.yaw_rate * r[0],
        ]
    }

    /// Adds the force `f` (side, up, ahead) at the leaned offset `r`.
    fn push(&self, r: V3, f: V3, acc: &mut V3, spin: &mut V3) {
        let w = self.flat(f[0], f[2]);
        acc[0] += w[0];
        acc[1] += f[1];
        acc[2] += w[1];
        spin[0] += r[1] * f[2] - r[2] * f[1];
        spin[1] += r[2] * f[0] - r[0] * f[2];
        spin[2] += r[0] * f[1] - r[1] * f[0];
    }

    /// Point `i` on street, edge or bed; true if it is the bed.
    fn contact(&self, i: usize, r: V3, p: &Probe, acc: &mut V3, spin: &mut V3) -> bool {
        let y = self.at[1] + r[1];
        let (ground, on_bed) = if p.road.is_finite() && p.road - y < WALL {
            (p.road, false)
        } else if p.level.is_finite() {
            (p.bed, true)
        } else {
            self.off_wall(r, acc);
            return false;
        };
        let deep = ground - y;
        if deep <= 0.0 {
            return false;
        }
        let v = self.speed_at(r);
        let damp = if on_bed { DAMP_BED } else { DAMP };
        let up = (SPRING * deep.min(0.5) - damp * v[1]).clamp(0.0, 60.0);
        let grip = match (on_bed, i < 4) {
            (true, _) => [BED, BED],
            (false, true) => [0.8, ROLL],
            (false, false) => [SCRAPE, SCRAPE],
        };
        // Full friction from this speed (m/s) on.
        let (weight, slip) = if on_bed {
            (up.min(BED_MOST), 0.1)
        } else {
            (up, 0.3)
        };
        let rub = |v: f32, k: f32| -weight * k * (v / slip).clamp(-1.0, 1.0);
        self.push(r, [rub(v[0], grip[0]), up, rub(v[2], grip[1])], acc, spin);
        on_bed
    }

    /// Beside a quay the land is higher than the point: away from it, never through it.
    fn off_wall(&self, r: V3, acc: &mut V3) {
        let out = self.flat(-r[0], -r[2]);
        let len = out[0].hypot(out[1]).max(0.01);
        let n = [out[0] / len, out[1] / len];
        let into = OFF_WALL - (self.vel[0] * n[0] + self.vel[2] * n[1]);
        if into > 0.0 {
            acc[0] += n[0] * into * 12.0;
            acc[2] += n[1] * into * 12.0;
        }
    }

    /// Lift and drag of the four quarters of the hull; the share of it under water.
    fn water(&self, probes: &[Probe; POINTS], acc: &mut V3, spin: &mut V3) -> f32 {
        let s = &self.size;
        let light = self.light();
        let empty = 1.0 + SPARE * light;
        let mut share = 0.0;
        for (i, p) in probes.iter().enumerate().take(4) {
            if !p.level.is_finite() {
                continue;
            }
            let side = if i % 2 == 0 { 0.25 } else { -0.25 } * s.width;
            let front = if i < 2 { 0.27 } else { -0.27 } * s.length;
            let r = self.leaned([side, SILL + HULL * 0.5 - s.cg, front]);
            let under = ((p.level - self.at[1] - r[1]) / HULL + 0.5).clamp(0.0, 1.0);
            if under <= 0.0 {
                continue;
            }
            share += under * 0.25;
            let v = self.speed_at(r);
            let (sn, cs) = self.yaw.sin_cos();
            let near = ((self.at[1] + r[1] - p.bed) / CURRENT_FROM).clamp(0.0, 1.0);
            let flow = [
                (p.flow[0] * cs - p.flow[1] * sn) * near,
                0.0,
                (p.flow[0] * sn + p.flow[1] * cs) * near,
            ];
            let order = [DRAG[1], DRAG[2], DRAG[0]];
            let slow = [DAMP_WATER[1], DAMP_WATER[2], DAMP_WATER[0]];
            let mut f = [0.0; 3];
            for k in 0..3 {
                let rel = v[k] - flow[k];
                let damp = if k == 1 && rel > 0.0 {
                    DAMP_UP
                } else {
                    (order[k] * rel.abs() + slow[k]) * light
                };
                f[k] = -damp * rel * under * 0.25;
            }
            f[1] += (empty + (SUNK - empty) * self.flood[i]) * G * under * 0.25;
            self.push(r, f, acc, spin);
        }
        share
    }
}

#[cfg(test)]
#[path = "plunge_tests.rs"]
mod tests;
