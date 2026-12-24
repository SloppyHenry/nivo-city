//! The lighting desk: what somebody at the desk sets instead of the automatic show. Every
//! value is optional and limited here, so a desk can never make the show unsafe.

use serde::{Deserialize, Serialize};

use super::lamp::PALETTE;
use super::scene::Scene;

#[derive(Clone, Debug, Default, Deserialize, Serialize, PartialEq)]
#[serde(default)]
pub struct Desk {
    pub szene: Option<Scene>,
    /// Index in the palette of the show, for both colors.
    pub farbe: Option<usize>,
    /// Width of the movements, 1 = automatic.
    pub bewegung: Option<f32>,
    /// Speed of the movements, 1 = automatic.
    pub tempo: Option<f32>,
    /// Brightness of all lamps, 1 = automatic.
    pub hell: Option<f32>,
    /// Haze in the beams, 0.5 = automatic.
    pub nebel: Option<f32>,
    /// How far the trusses are lowered, 0 = up.
    pub rig: Option<f32>,
    pub strobo: bool,
    pub blackout: bool,
    /// Where the movements were when somebody changed `tempo`.
    pub anker: Option<Anchor>,
}

/// The movements go on from here in the new tempo, so no lamp jumps.
#[derive(Clone, Debug, Default, Deserialize, Serialize, PartialEq)]
pub struct Anchor {
    pub titel: String,
    /// Beats of the track, and beats of the movements by then.
    pub takt: f64,
    pub fahrt: f64,
}

impl Desk {
    /// Reads a wish; broken text is the automatic show.
    pub fn read(text: &str) -> Desk {
        serde_json::from_str::<Desk>(text)
            .unwrap_or_default()
            .limited()
    }

    /// Every value within what is safe and possible.
    pub fn limited(self) -> Desk {
        let mut d = self;
        let limit = |v: &mut Option<f32>, lo: f32, hi: f32| {
            *v = v.filter(|x| x.is_finite()).map(|x| x.clamp(lo, hi));
        };
        limit(&mut d.bewegung, 0.0, 1.5);
        limit(&mut d.tempo, 0.25, 2.0);
        limit(&mut d.hell, 0.0, 1.0);
        limit(&mut d.nebel, 0.0, 1.0);
        limit(&mut d.rig, 0.0, 1.0);
        d.farbe = d.farbe.map(|c| c.min(PALETTE - 1));
        d.anker = d
            .anker
            .filter(|a| a.titel.len() < 80 && a.takt.is_finite() && a.fahrt.is_finite());
        d
    }

    /// Beats of the movements at beat `beats` of `titel`.
    pub fn ride(&self, titel: &str, beats: f64) -> f64 {
        let tempo = f64::from(self.tempo.unwrap_or(1.0));
        match &self.anker {
            Some(a) if a.titel == titel => a.fahrt + (beats - a.takt) * tempo,
            _ => beats * tempo,
        }
    }

    /// The scene the desk asks for, if any.
    pub fn scene(&self) -> Option<Scene> {
        if self.blackout {
            Some(Scene::Blackout)
        } else if self.strobo {
            Some(Scene::Strobo)
        } else {
            self.szene
        }
    }
}
