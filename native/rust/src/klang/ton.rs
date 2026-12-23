//! Tones as finished samples. An organ tone swells up and then goes on in a loop without a seam:
//! every partial makes a whole number of turns in it. A piano tone rings out.

use std::f32::consts::TAU;

/// Samples per second.
pub const RATE: u32 = 44_100;
/// Lowest and highest key (MIDI), C2 to C7.
pub const TIEFSTER: i32 = 36;
pub const HOECHSTER: i32 = 96;
/// Partials above this (Hz) are left out.
const OBERGRENZE: f32 = 14_000.0;
/// Until the pipes stand (s); the loop starts here.
const ANSPRACHE: f32 = 0.24;
/// Shortest loop (s); ranks beat slightly against each other within it.
const SCHLEIFE: f32 = 1.4;

pub struct Ton {
    pub samples: Vec<i16>,
    /// Start of the loop; `None` rings out.
    pub schleife: Option<usize>,
}

/// Rows of pipes: pitch relative to the key, loudness, turns off per loop, partials.
type Reihe = (f32, f32, i32, &'static [f32]);

const PRINZIPAL: &[f32] = &[1.0, 0.55, 0.42, 0.25, 0.18, 0.1, 0.07, 0.05];
const FLOETE: &[f32] = &[1.0, 0.09, 0.2, 0.03, 0.05];
const ZUNGE: &[f32] = &[
    0.8, 0.85, 0.75, 0.62, 0.5, 0.42, 0.33, 0.26, 0.2, 0.15, 0.11, 0.08,
];

/// Stops of the organ, soft to full.
pub const REGISTER: [&[Reihe]; 3] = [
    &[(1.0, 1.0, 0, FLOETE), (2.0, 0.35, 1, FLOETE)],
    &[
        (1.0, 1.0, 0, PRINZIPAL),
        (2.0, 0.55, 1, PRINZIPAL),
        (4.0, 0.25, -1, PRINZIPAL),
    ],
    &[
        (0.5, 0.6, 0, FLOETE),
        (1.0, 1.0, 0, PRINZIPAL),
        (1.0, 0.45, 1, ZUNGE),
        (2.0, 0.7, -1, PRINZIPAL),
        (3.0, 0.3, 1, PRINZIPAL),
        (4.0, 0.4, 2, PRINZIPAL),
        (6.0, 0.2, -2, FLOETE),
        (8.0, 0.16, 1, FLOETE),
    ],
];
/// Loudness of the stops against each other.
const STAERKE: [f32; 3] = [0.16, 0.2, 0.28];

pub fn frequenz(note: i32) -> f32 {
    440.0 * 2f32.powf((note - 69) as f32 / 12.0)
}

/// Pseudo random -1..1, the same on every machine.
fn rauschen(i: usize) -> f32 {
    let mut x = (i as u32).wrapping_mul(0x9E37_79B9) ^ 0x5bd1_e995;
    x ^= x >> 15;
    x = x.wrapping_mul(0x85EB_CA6B);
    x ^= x >> 13;
    x as f32 / u32::MAX as f32 * 2.0 - 1.0
}

/// Turns the pointer (cos, sin) by a fixed angle per sample: far cheaper than a sine each.
struct Zeiger {
    c: f64,
    s: f64,
    dc: f64,
    ds: f64,
}

impl Zeiger {
    fn neu(phase: f64, schritt: f64) -> Zeiger {
        Zeiger {
            c: phase.cos(),
            s: phase.sin(),
            dc: schritt.cos(),
            ds: schritt.sin(),
        }
    }

    fn weiter(&mut self) -> f32 {
        let out = self.s as f32;
        let c = self.c * self.dc - self.s * self.ds;
        self.s = self.s * self.dc + self.c * self.ds;
        self.c = c;
        out
    }
}

/// The key `note` of the organ with stop `register`.
pub fn orgel(note: i32, register: usize) -> Ton {
    let register = register.min(REGISTER.len() - 1);
    let note = note.clamp(TIEFSTER, HOECHSTER);
    let f = frequenz(note);
    // An even number of turns, so the pipes an octave lower fit as well.
    let runden = ((f * SCHLEIFE / 2.0).ceil() * 2.0) as i32;
    let laenge = (runden as f32 * RATE as f32 / f).round() as usize;
    let anfang = (ANSPRACHE * RATE as f32) as usize;
    let mut out = vec![0f32; anfang + laenge];
    let mut summe = 0f32;
    for (r, (lage, laut, versatz, teile)) in REGISTER[register].iter().enumerate() {
        for (h, amp) in teile.iter().enumerate() {
            let turns = ((lage * runden as f32) as i32 + versatz) * (h as i32 + 1);
            let hz = turns as f32 * RATE as f32 / laenge as f32;
            if hz > OBERGRENZE {
                break;
            }
            let a = laut * amp;
            summe += a * a;
            let phase = f64::from(rauschen(r * 31 + h)) * 3.0;
            let step = std::f64::consts::TAU * f64::from(turns) / laenge as f64;
            let mut z = Zeiger::neu(phase, step);
            // High partials speak first, that is the little "chiff" of a pipe.
            let auf = anfang as f32 * (0.95 / (1.0 + h as f32 * 0.35)).max(0.25);
            for (i, x) in out.iter_mut().enumerate() {
                let t = (i as f32 / auf).min(1.0);
                *x += z.weiter() * a * t * t * (3.0 - 2.0 * t);
            }
        }
    }
    for (i, x) in out.iter_mut().take(anfang).enumerate() {
        let t = i as f32 / anfang as f32;
        *x += rauschen(i) * 0.06 * t.min(0.2) * 5.0 * (1.0 - t).powi(3);
    }
    let laut = STAERKE[register] / (summe * 0.5).sqrt() * tiefe(note);
    Ton {
        samples: wandeln(&out, laut),
        schleife: Some(anfang),
    }
}

/// The key `note` of the piano.
pub fn klavier(note: i32) -> Ton {
    let note = note.clamp(TIEFSTER, HOECHSTER);
    let f = frequenz(note);
    let hoch = (note - TIEFSTER) as f32 / (HOECHSTER - TIEFSTER) as f32;
    let klang = 5.5 - 3.7 * hoch;
    let n = (klang * RATE as f32) as usize;
    let mut out = vec![0f32; n];
    let steif = 0.00012 * 2f32.powf(hoch * 5.0);
    let mut summe = 0f32;
    for h in 1..=24 {
        let k = h as f32;
        let hz = f * k * (1.0 + steif * k * k).sqrt();
        if hz > OBERGRENZE {
            break;
        }
        // The hammer strikes at an eighth of the string.
        let a = ((TAU * k / 16.0).sin().abs() + 0.12) / k.powf(1.05 + hoch * 0.6);
        summe += a * a;
        let ab = klang * 0.42 / (1.0 + 0.32 * k);
        for (saite, cent) in [(0.6f32, 0.0f32), (0.4, 0.0006)] {
            let step = f64::from(TAU * hz * (1.0 + cent)) / f64::from(RATE);
            let mut z = Zeiger::neu(0.0, step);
            for (i, x) in out.iter_mut().enumerate() {
                let t = i as f32 / RATE as f32;
                *x += z.weiter()
                    * a
                    * saite
                    * (0.75 * (-t / ab).exp() + 0.25 * (-t / (ab * 3.0)).exp());
            }
        }
    }
    let aus = RATE as usize / 5;
    for (i, x) in out.iter_mut().enumerate() {
        let t = i as f32 / RATE as f32;
        *x += rauschen(i / 3) * 0.12 * (-t / 0.012).exp();
        *x *= (t / 0.002).min(1.0) * ((n - i) as f32 / aus as f32).min(1.0);
    }
    Ton {
        samples: wandeln(&out, 0.3 / (summe * 0.5).sqrt() * tiefe(note)),
        schleife: None,
    }
}

/// Low tones a little louder, high ones softer: the ear hears them equally loud.
fn tiefe(note: i32) -> f32 {
    1.25 - 0.6 * (note - TIEFSTER) as f32 / (HOECHSTER - TIEFSTER) as f32
}

fn wandeln(x: &[f32], laut: f32) -> Vec<i16> {
    x.iter()
        .map(|v| ((v * laut).tanh() * 32_000.0) as i16)
        .collect()
}

#[cfg(test)]
mod tests {
    use super::*;

    fn staerke(x: &[i16]) -> f32 {
        (x.iter().map(|v| f32::from(*v).powi(2)).sum::<f32>() / x.len() as f32).sqrt()
    }

    /// Turns per second around zero: the pitch of a tone with a strong first partial.
    fn gemessen(x: &[i16], hz: f32) -> f32 {
        let n = x.len().min(RATE as usize);
        let mut best = (0.0, 0.0);
        for k in -40..=40 {
            let f = hz * (1.0 + k as f32 * 0.0005);
            let (mut c, mut s) = (0f32, 0f32);
            for (i, v) in x[..n].iter().enumerate() {
                let w = TAU * f * i as f32 / RATE as f32;
                c += f32::from(*v) * w.cos();
                s += f32::from(*v) * w.sin();
            }
            if c.hypot(s) > best.0 {
                best = (c.hypot(s), f);
            }
        }
        best.1
    }

    #[test]
    fn organ_loops_have_no_seam() {
        for note in [TIEFSTER, 55, 69, 84, HOECHSTER] {
            for register in 0..REGISTER.len() {
                let t = orgel(note, register);
                let a = t.schleife.unwrap();
                let x = &t.samples;
                let groesster = x[a..]
                    .windows(2)
                    .map(|w| (i32::from(w[1]) - i32::from(w[0])).abs())
                    .max()
                    .unwrap();
                let naht = (i32::from(x[a]) - i32::from(*x.last().unwrap())).abs();
                assert!(
                    naht <= groesster + 40,
                    "{note}/{register}: {naht} > {groesster}"
                );
            }
        }
    }

    #[test]
    fn keys_are_in_tune() {
        for note in [48, 60, 69, 81] {
            let f = frequenz(note);
            let o = orgel(note, 0);
            let schief = gemessen(&o.samples[o.schleife.unwrap()..], f) / f - 1.0;
            assert!(schief.abs() < 0.0012, "organ {note}: {schief}");
            let k = gemessen(&klavier(note).samples, f) / f - 1.0;
            assert!(k.abs() < 0.0022, "piano {note}: {k}");
        }
    }

    #[test]
    fn tones_are_loud_enough_and_never_clip() {
        for note in (TIEFSTER..=HOECHSTER).step_by(6) {
            for ton in [
                orgel(note, 0),
                orgel(note, 1),
                orgel(note, 2),
                klavier(note),
            ] {
                let spitze = ton
                    .samples
                    .iter()
                    .map(|v| i32::from(*v).abs())
                    .max()
                    .unwrap();
                assert!((3_000..31_500).contains(&spitze), "{note}: {spitze}");
            }
        }
        assert!(staerke(&orgel(60, 2).samples) > staerke(&orgel(60, 0).samples) * 1.3);
    }

    #[test]
    fn piano_rings_out() {
        let x = klavier(60).samples;
        let n = RATE as usize / 2;
        assert!(staerke(&x[..n]) > 6.0 * staerke(&x[x.len() - n..]));
        assert_eq!(x.last().map(|v| v.abs() < 60), Some(true));
    }

    #[test]
    fn keys_outside_the_board_are_the_outermost() {
        assert_eq!(orgel(0, 9).samples.len(), orgel(TIEFSTER, 2).samples.len());
    }
}
