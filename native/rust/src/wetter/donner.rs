//! Thunder mixed from building blocks (crack, rumble, tail) cut from real recordings. Distance,
//! strength and seed decide what goes in: close a bright crack with a rumble behind it, far away
//! only dull, long, quiet rolling. The same strike sounds the same for the same distance.

use super::verlauf::hash;
use godot::prelude::*;

/// Sample rate of the blocks and of the mix (Hz).
pub const RATE: f64 = 22_050.0;
/// No thunder is longer than this (s).
pub const LAENGSTE: f64 = 16.0;
/// Within this distance the crack is heard at full strength, beyond the second not at all (m).
const KNALL: (f64, f64) = (350.0, 1900.0);
/// Loudest passage of a close thunder (dBFS, RMS).
const LAUT_DB: f64 = -14.0;
/// Every this many meters the air halves the highest frequency that gets through.
const DUMPF: f64 = 260.0;

#[derive(Default)]
pub struct Bausteine {
    pub knall: Vec<Vec<f32>>,
    pub grollen: Vec<Vec<f32>>,
    pub nachhall: Vec<Vec<f32>>,
}

/// One block in the mix: start (s), gain, speed.
struct Lage<'a> {
    klang: &'a [f32],
    ab: f64,
    staerke: f64,
    tempo: f64,
}

/// Random numbers of one thunder.
struct Wurf {
    keim: u32,
    n: i64,
}

impl Wurf {
    fn zwischen(&mut self, a: f64, b: f64) -> f64 {
        self.n += 1;
        a + (b - a) * hash(self.n, self.keim, 77)
    }

    fn aus<'a>(&mut self, liste: &'a [Vec<f32>]) -> &'a [f32] {
        let i = self.zwischen(0.0, liste.len() as f64) as usize;
        liste
            .get(i.min(liste.len().saturating_sub(1)))
            .map_or(&[], |v| v)
    }
}

/// Share 0..1 of the crack at [entfernung] meters.
pub fn knall_anteil(entfernung: f64) -> f64 {
    let t = ((KNALL.1 - entfernung) / (KNALL.1 - KNALL.0)).clamp(0.0, 1.0);
    t * t * (3.0 - 2.0 * t)
}

/// Level of the loudest passage at [entfernung] meters (dBFS, RMS).
pub fn pegel_db(entfernung: f64, staerke: f64) -> f64 {
    LAUT_DB - 20.0 * (1.0 + entfernung / 1000.0).log10() + 10.0 * staerke.max(0.1).log10()
}

fn lagen<'a>(b: &'a Bausteine, entfernung: f64, w: &mut Wurf) -> Vec<Lage<'a>> {
    let nah = knall_anteil(entfernung);
    let mut out = Vec::new();
    if nah > 0.02 {
        let mut ab = 0.0;
        for i in 0..w.zwischen(1.0, 3.99) as usize {
            out.push(Lage {
                klang: w.aus(&b.knall),
                ab,
                staerke: nah * if i == 0 { 1.3 } else { w.zwischen(0.35, 0.8) },
                tempo: w.zwischen(0.8, 1.2),
            });
            ab += w.zwischen(0.12, 0.7);
        }
    }
    // Sound from the far end of the channel arrives later: distant thunder is drawn out.
    let weite = 1.5 + 3.5 * (entfernung / 4000.0).min(1.0);
    // Close by, the first rumble swells below the run-up of the crack.
    let mut ab = 0.0;
    for _ in 0..w.zwischen(2.0, 4.99) as usize {
        out.push(Lage {
            klang: w.aus(&b.grollen),
            ab,
            staerke: w.zwischen(0.45, 1.0),
            tempo: w.zwischen(0.72, 1.12),
        });
        ab += w.zwischen(0.4, 1.0) * weite;
    }
    out.push(Lage {
        klang: w.aus(&b.nachhall),
        ab: w.zwischen(1.0, 3.0),
        staerke: w.zwischen(0.6, 1.0),
        tempo: w.zwischen(0.75, 1.0),
    });
    out
}

fn dazu(mix: &mut [f32], l: &Lage) {
    let ab = (l.ab * RATE) as usize;
    let Some(ziel) = mix.get_mut(ab..) else {
        return;
    };
    for (i, m) in ziel.iter_mut().enumerate() {
        let ort = i as f64 * l.tempo;
        let k = ort as usize;
        let (Some(&a), Some(&b)) = (l.klang.get(k), l.klang.get(k + 1)) else {
            return;
        };
        *m += (a + (b - a) * (ort - k as f64) as f32) * l.staerke as f32;
    }
}

/// The air swallows the highs: two gentle low passes.
fn daempfen(mix: &mut [f32], entfernung: f64) {
    let grenze = 9000.0 / (1.0 + entfernung / DUMPF);
    let k = (1.0 - (-std::f64::consts::TAU * grenze / RATE).exp()) as f32;
    let (mut a, mut b) = (0.0f32, 0.0f32);
    for m in mix {
        a += (*m - a) * k;
        b += (a - b) * k;
        *m = b;
    }
}

/// RMS of the loudest 0.4 s.
pub fn lauteste(mix: &[f32]) -> f64 {
    mix.chunks((RATE * 0.4) as usize)
        .map(|c| c.iter().map(|x| f64::from(x * x)).sum::<f64>() / c.len() as f64)
        .fold(0.0, f64::max)
        .sqrt()
}

/// One thunder, samples within -1..1.
pub fn mischen(b: &Bausteine, entfernung: f64, staerke: f64, keim: u32) -> Vec<f32> {
    let mut w = Wurf { keim, n: 0 };
    let teile = lagen(b, entfernung, &mut w);
    let ende = teile
        .iter()
        .map(|l| l.ab + l.klang.len() as f64 / RATE / l.tempo)
        .fold(0.0, f64::max)
        .min(LAENGSTE);
    let mut mix = vec![0.0f32; (ende * RATE) as usize];
    for l in &teile {
        dazu(&mut mix, l);
    }
    daempfen(&mut mix, entfernung);
    let laut = lauteste(&mix);
    if laut <= 0.0 {
        return Vec::new();
    }
    let g = (10f64.powf(pegel_db(entfernung, staerke) / 20.0) / laut) as f32;
    let aus = (1.5 * RATE) as usize;
    let n = mix.len();
    for (i, m) in mix.iter_mut().enumerate() {
        let rest = ((n - 1 - i) as f32 / aus as f32).min(1.0);
        *m = (*m * g).tanh() * rest; // round peaks instead of clipping
    }
    mix
}

fn aus_bytes(daten: &PackedByteArray) -> Vec<f32> {
    daten
        .as_slice()
        .as_chunks::<2>()
        .0
        .iter()
        .map(|p| f32::from(i16::from_le_bytes(*p)) / 32768.0)
        .collect()
}

/// Mixes thunders for GDScript; [mix] may run on a worker thread once all blocks are added.
#[derive(GodotClass)]
#[class(init, base = RefCounted)]
pub struct ThunderNative {
    bausteine: Bausteine,
}

#[godot_api]
impl ThunderNative {
    /// Adds a block (16 bit, mono, 22,05 kHz) of [kind] "knall", "grollen" or "nachhall".
    #[func]
    fn add_block(&mut self, kind: GString, data: PackedByteArray) {
        let klang = aus_bytes(&data);
        match kind.to_string().as_str() {
            "knall" => self.bausteine.knall.push(klang),
            "grollen" => self.bausteine.grollen.push(klang),
            _ => self.bausteine.nachhall.push(klang),
        }
    }

    /// The thunder of a strike as 16 bit mono samples.
    #[func]
    fn mix(&self, distance: f64, strength: f64, seed_value: i64) -> PackedByteArray {
        let mix = mischen(&self.bausteine, distance, strength, seed_value as u32);
        let bytes: Vec<u8> = mix
            .iter()
            .flat_map(|x| ((x.clamp(-1.0, 1.0) * 32767.0) as i16).to_le_bytes())
            .collect();
        PackedByteArray::from(bytes.as_slice())
    }

    /// Sample rate of blocks and mixes (Hz).
    #[func]
    fn rate() -> i64 {
        RATE as i64
    }
}
