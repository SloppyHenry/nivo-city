//! Server weather settings and the default preset.

use super::lage::{ALLE, Lage};

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Jahreszeit {
    Fruehling,
    Sommer,
    Herbst,
    Winter,
}

impl Jahreszeit {
    pub fn name(self) -> &'static str {
        match self {
            Jahreszeit::Fruehling => "fruehling",
            Jahreszeit::Sommer => "sommer",
            Jahreszeit::Herbst => "herbst",
            Jahreszeit::Winter => "winter",
        }
    }

    pub fn from_name(name: &str) -> Option<Jahreszeit> {
        [Self::Fruehling, Self::Sommer, Self::Herbst, Self::Winter]
            .into_iter()
            .find(|j| j.name() == name)
    }

    /// Base weights per situation (order of [ALLE]): how often each
    /// situation comes up in this season before the frequency setting.
    pub fn gewichte(self) -> [f64; 10] {
        match self {
            //                     klar leicht bed nebel nies regen sturm gew schnee sstrm
            Jahreszeit::Fruehling => [3.0, 3.0, 2.0, 0.8, 1.2, 1.2, 0.3, 0.4, 0.0, 0.0],
            Jahreszeit::Sommer => [4.0, 3.0, 1.2, 0.3, 0.6, 0.8, 0.3, 1.0, 0.0, 0.0],
            Jahreszeit::Herbst => [2.0, 2.5, 3.0, 1.6, 1.4, 1.6, 0.8, 0.2, 0.0, 0.0],
            Jahreszeit::Winter => [2.0, 2.0, 3.0, 1.4, 0.6, 0.5, 0.4, 0.0, 1.6, 0.4],
        }
    }
}

/// Manually set situation from game second `ab` to `bis` (infinity = until revoked).
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct Manuell {
    pub lage: Lage,
    pub ab: f64,
    pub bis: f64,
}

#[derive(Debug, Clone, PartialEq)]
pub struct Einstellung {
    pub jahreszeit: Jahreszeit,
    /// Allowed situations; at least one stays allowed (else clear).
    pub erlaubt: [bool; 10],
    /// Frequency of bad weather: 0 = never, 1 = normal, 2 = often.
    pub haeufigkeit: f64,
    pub manuell: Option<Manuell>,
    pub seed: u32,
}

impl Default for Einstellung {
    /// Healthy preset: every situation of the season can happen, normal frequency,
    /// winter (the game calendar starts in December).
    fn default() -> Self {
        Einstellung {
            jahreszeit: Jahreszeit::Winter,
            erlaubt: [true; 10],
            haeufigkeit: 1.0,
            manuell: None,
            seed: 1,
        }
    }
}

impl Einstellung {
    /// Effective weights: season × allowed × frequency (bad weather only).
    pub fn gewichte(&self) -> [f64; 10] {
        let base = self.jahreszeit.gewichte();
        let mut out = [0.0; 10];
        for (i, lage) in ALLE.iter().enumerate() {
            if !self.erlaubt[i] || (lage.nur_winter() && self.jahreszeit != Jahreszeit::Winter) {
                continue;
            }
            let f = if lage.ist_schlecht() {
                self.haeufigkeit.clamp(0.0, 3.0)
            } else {
                1.0
            };
            out[i] = base[i] * f;
        }
        if out.iter().sum::<f64>() <= 0.0 {
            out[Lage::Klar.index()] = 1.0;
        }
        out
    }
}
