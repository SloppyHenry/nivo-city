//! What a map changes about the standard of a shop.

use serde::Deserialize;
use serde_json::Value;

use super::standort::{LADEN, WOHNHAUS, hat_wohnfassung};
use super::{
    Art, FARBEN, KEY, Laden, MAX_TEXT, MAX_TEXT_SEITLICH, Schild, Standard, art, geschaefte,
};

/// Changes of one sign; what is missing stays as preselected.
#[derive(Clone, Debug, Default, Deserialize, PartialEq)]
#[serde(default, deny_unknown_fields)]
pub struct Schildwunsch {
    pub an: Option<bool>,
    pub motiv: Option<String>,
    pub text: Option<String>,
    pub farbe: Option<String>,
}

/// Changes of a shop, stored under [`KEY`] in the map entry of a building; empty = standard.
#[derive(Clone, Debug, Default, Deserialize, PartialEq)]
#[serde(default, deny_unknown_fields)]
pub struct Wunsch {
    /// `laden` or `wohnhaus` where the model exists as both; missing = the place decides.
    pub art: Option<String>,
    pub geschaeft: Option<String>,
    pub wohnungen: Option<bool>,
    pub vorne: Schildwunsch,
    pub seitlich: Schildwunsch,
}

/// Which wall a sign hangs on, with the kind of motif that fits there.
#[derive(Clone, Copy)]
enum Seite {
    Vorne,
    Seitlich,
}

impl Seite {
    /// Start of the names of fitting motifs in `city_neon_signs.json`.
    fn motive(self) -> &'static str {
        match self {
            Seite::Vorne => "quer_",
            Seite::Seitlich => "hoch_",
        }
    }

    fn max_text(self) -> usize {
        match self {
            Seite::Vorne => MAX_TEXT,
            Seite::Seitlich => MAX_TEXT_SEITLICH,
        }
    }
}

impl Schildwunsch {
    fn anwenden(&self, s: &Standard, art: &str, seite: Seite) -> Option<Schild> {
        let (an, wahl) = match seite {
            Seite::Vorne => (s.vorne, geschaefte().get(art).map(|g| &g.vorne)),
            Seite::Seitlich => (s.seitlich, geschaefte().get(art).map(|g| &g.seitlich)),
        };
        if !self.an.unwrap_or(an) {
            return None;
        }
        let motiv = self.motiv.as_ref().filter(|m| motiv_passt(m, seite));
        let motiv = motiv.or(wahl).cloned().unwrap_or_default();
        let farbe = self.farbe.as_ref().filter(|f| farbe_bekannt(f));
        let eigen = self.text.as_deref().map(str::trim);
        let eigen = eigen.filter(|t| text_passt(t, seite));
        // The name fits only above the door, and another business does not keep it. The upright
        // sign shows its motif, or the kind of business where there is none.
        let schmal = matches!(seite, Seite::Seitlich);
        let (de, en) = match (eigen, geschaefte().get(art)) {
            (Some(t), _) => (t, t),
            _ if schmal && !motiv.is_empty() => ("", ""),
            (None, Some(g)) if schmal || art != s.geschaeft => (g.de.as_str(), g.en.as_str()),
            _ => (s.de.as_str(), s.en.as_str()),
        };
        Some(Schild {
            motiv,
            de: de.into(),
            en: en.into(),
            farbe: farbe.unwrap_or(&s.farbe).clone(),
        })
    }

    fn fehler(&self, name: &str, seite: Seite, out: &mut Vec<String>) {
        if self.motiv.as_ref().is_some_and(|m| !motiv_passt(m, seite)) {
            out.push(format!("{KEY}.{name}.motiv: passt nicht an diese Stelle"));
        }
        if self.farbe.as_ref().is_some_and(|f| !farbe_bekannt(f)) {
            out.push(format!("{KEY}.{name}.farbe: unbekannt"));
        }
        if self
            .text
            .as_ref()
            .is_some_and(|t| !text_passt(t.trim(), seite))
        {
            out.push(format!(
                "{KEY}.{name}.text: 1 bis {} Zeichen erwartet",
                seite.max_text()
            ));
        }
    }
}

impl Wunsch {
    pub(super) fn anwenden(&self, s: &Standard) -> Laden {
        let bekannt = self.geschaeft.as_ref();
        let art = bekannt
            .filter(|g| geschaefte().contains_key(*g))
            .unwrap_or(&s.geschaeft);
        Laden {
            geschaeft: art.clone(),
            waren: geschaefte()
                .get(art)
                .map(|g| g.waren.clone())
                .unwrap_or_default(),
            wohnungen: s.wohnungen.is_some_and(|da| self.wohnungen.unwrap_or(da)),
            wohnungen_moeglich: s.wohnungen.is_some(),
            vorne: self.vorne.anwenden(s, art, Seite::Vorne),
            seitlich: self.seitlich.anwenden(s, art, Seite::Seitlich),
        }
    }
}

/// Everything wrong with the changes `v` of a house `modell`, for map check and server.
pub fn pruefen(modell: &str, v: &Value) -> Vec<String> {
    if art(modell) != Some(Art::Laden) {
        return vec![format!("{KEY}: nur bei Läden erlaubt")];
    }
    let w = match Wunsch::deserialize(v) {
        Ok(w) => w,
        Err(e) => return vec![format!("{KEY}: {e}")],
    };
    let mut out = Vec::new();
    let bekannt = |a: &String| hat_wohnfassung(modell) && [LADEN, WOHNHAUS].contains(&a.as_str());
    if w.art.as_ref().is_some_and(|a| !bekannt(a)) {
        out.push(format!("{KEY}.art: bei diesem Haus nicht wählbar"));
    }
    if (w.geschaeft.as_ref()).is_some_and(|g| !geschaefte().contains_key(g)) {
        out.push(format!("{KEY}.geschaeft: unbekannt"));
    }
    w.vorne.fehler("vorne", Seite::Vorne, &mut out);
    w.seitlich.fehler("seitlich", Seite::Seitlich, &mut out);
    out
}

/// Empty = lettering only. Whether the picture exists is checked where the atlas is known.
fn motiv_passt(m: &str, seite: Seite) -> bool {
    m.is_empty() || m.starts_with(seite.motive())
}

fn farbe_bekannt(f: &str) -> bool {
    FARBEN.contains(&f)
}

fn text_passt(t: &str, seite: Seite) -> bool {
    !t.is_empty() && t.chars().count() <= seite.max_text() && !t.chars().any(char::is_control)
}
