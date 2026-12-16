//! Weather situations and their visible values.

/// One weather situation; the order is the index into weight tables.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Lage {
    Klar,
    Leicht,
    Bedeckt,
    Nebel,
    Niesel,
    Regen,
    Sturm,
    Gewitter,
    Schnee,
    Schneesturm,
}

pub const ALLE: [Lage; 10] = [
    Lage::Klar,
    Lage::Leicht,
    Lage::Bedeckt,
    Lage::Nebel,
    Lage::Niesel,
    Lage::Regen,
    Lage::Sturm,
    Lage::Gewitter,
    Lage::Schnee,
    Lage::Schneesturm,
];

/// Continuous values of a moment (all 0..1).
#[derive(Debug, Clone, Copy, PartialEq, Default)]
pub struct Werte {
    pub wolken: f64,
    pub regen: f64,
    pub schnee: f64,
    pub wind: f64,
    pub nebel: f64,
    pub blitze: f64,
}

impl Werte {
    pub fn mix(a: Werte, b: Werte, t: f64) -> Werte {
        let m = |x: f64, y: f64| x + (y - x) * t;
        Werte {
            wolken: m(a.wolken, b.wolken),
            regen: m(a.regen, b.regen),
            schnee: m(a.schnee, b.schnee),
            wind: m(a.wind, b.wind),
            nebel: m(a.nebel, b.nebel),
            blitze: m(a.blitze, b.blitze),
        }
    }
}

impl Lage {
    pub fn index(self) -> usize {
        ALLE.iter().position(|l| *l == self).unwrap_or(0)
    }

    pub fn name(self) -> &'static str {
        match self {
            Lage::Klar => "klar",
            Lage::Leicht => "leicht_bewoelkt",
            Lage::Bedeckt => "bedeckt",
            Lage::Nebel => "nebel",
            Lage::Niesel => "niesel",
            Lage::Regen => "regen",
            Lage::Sturm => "sturm",
            Lage::Gewitter => "gewitter",
            Lage::Schnee => "schnee",
            Lage::Schneesturm => "schneesturm",
        }
    }

    pub fn from_name(name: &str) -> Option<Lage> {
        ALLE.iter().copied().find(|l| l.name() == name)
    }

    /// Bad weather (scaled by the frequency setting).
    pub fn ist_schlecht(self) -> bool {
        !matches!(self, Lage::Klar | Lage::Leicht | Lage::Bedeckt)
    }

    pub fn nur_winter(self) -> bool {
        matches!(self, Lage::Schnee | Lage::Schneesturm)
    }

    pub fn werte(self) -> Werte {
        let w = |wolken, regen, schnee, wind, nebel, blitze| Werte {
            wolken,
            regen,
            schnee,
            wind,
            nebel,
            blitze,
        };
        match self {
            Lage::Klar => w(0.05, 0.0, 0.0, 0.1, 0.0, 0.0),
            Lage::Leicht => w(0.35, 0.0, 0.0, 0.2, 0.05, 0.0),
            Lage::Bedeckt => w(0.85, 0.0, 0.0, 0.3, 0.15, 0.0),
            Lage::Nebel => w(0.6, 0.0, 0.0, 0.05, 1.0, 0.0),
            Lage::Niesel => w(0.9, 0.3, 0.0, 0.25, 0.35, 0.0),
            Lage::Regen => w(1.0, 0.7, 0.0, 0.4, 0.3, 0.0),
            Lage::Sturm => w(1.0, 0.85, 0.0, 1.0, 0.25, 0.05),
            Lage::Gewitter => w(1.0, 0.95, 0.0, 0.7, 0.2, 1.0),
            Lage::Schnee => w(0.95, 0.0, 0.6, 0.2, 0.3, 0.0),
            Lage::Schneesturm => w(1.0, 0.0, 1.0, 1.0, 0.5, 0.0),
        }
    }
}
