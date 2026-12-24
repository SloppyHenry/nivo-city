//! The lighting desk: what somebody at the desk sets instead of the automatic show. Every
//! value is optional and limited here, so a desk can never make the show unsafe.

use serde::Deserialize;

use super::scene::Scene;

#[derive(Clone, Debug, Default, Deserialize, PartialEq)]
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
    pub strobo: bool,
    pub blackout: bool,
}

impl Desk {
    /// Reads a wish; broken text is the automatic show.
    pub fn read(text: &str) -> Desk {
        let mut d: Desk = serde_json::from_str(text).unwrap_or_default();
        let limit = |v: &mut Option<f32>, lo: f32, hi: f32| {
            *v = v.filter(|x| x.is_finite()).map(|x| x.clamp(lo, hi));
        };
        limit(&mut d.bewegung, 0.0, 1.5);
        limit(&mut d.tempo, 0.25, 2.0);
        limit(&mut d.hell, 0.0, 1.0);
        d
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
