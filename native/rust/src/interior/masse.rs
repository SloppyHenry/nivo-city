//! Sizes of the generated apartments and houses in one place. The camera hangs behind the
//! figure, so rooms, doors and ceilings are built larger than real ones: at true scale a
//! room feels like a box. Only what is built grows; the nominal cut (`wohnung.rs`) and with
//! it area, price and rent stay as they are, and furniture keeps its size.
//! The authored homes (`leben/moebel_katalog.rs`, `RAEUME`) follow the same scale.

use super::wohnung::Stil;

#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Masse {
    /// Built length per nominal length of a floor plan.
    pub raum: f64,
    /// The same for the front band (bath, kitchen, entrance passage): less, or the way in
    /// becomes a tunnel. The rooms behind get the rest.
    pub vorne: f64,
    /// Depth of the cross hall.
    pub flur: f64,
    /// Half width of the passage behind the entrance.
    pub gang: f64,
    /// Widths: entrance door, inner doors, bath doors, opening to the living room.
    pub tuer: f64,
    pub innentuer: f64,
    pub badtuer: f64,
    pub durchgang: f64,
    /// Height of all door openings.
    pub tuer_h: f64,
    /// Width of a flight of stairs in a house.
    pub treppe: f64,
    /// Least width of the bath and the kitchen beside the entrance.
    pub band_min: f64,
    /// Longest kitchen unit.
    pub kueche: f64,
    /// Storey heights: Kammer, Platte, Altbau, Haus, Glas (clear height: 0.35 less).
    pub hoehen: [f64; 5],
}

/// What the game builds.
pub const MASSE: Masse = Masse {
    raum: 1.3,
    vorne: 1.1,
    flur: 1.9,
    gang: 1.2,
    tuer: 1.5,
    innentuer: 1.4,
    badtuer: 1.4,
    durchgang: 2.4,
    tuer_h: 2.45,
    treppe: 1.4,
    band_min: 1.15,
    kueche: 3.6,
    hoehen: [3.65, 3.85, 4.15, 3.9, 4.1],
};

/// The sizes until December 2026: only to convert stored furnishings (`leben/umbau.rs`).
pub const ALTE_MASSE: Masse = Masse {
    raum: 1.0,
    vorne: 1.0,
    flur: 1.3,
    gang: 0.75,
    tuer: 1.0,
    innentuer: 0.9,
    badtuer: 0.8,
    durchgang: 1.8,
    tuer_h: 2.2,
    treppe: 1.0,
    band_min: 1.4,
    kueche: f64::INFINITY,
    hoehen: [2.6, 2.75, 3.4, 2.9, 3.2],
};

impl Default for Masse {
    fn default() -> Self {
        MASSE
    }
}

impl Masse {
    /// Storey height of `stil` (m).
    pub fn hoehe(&self, stil: Stil) -> f64 {
        self.hoehen[match stil {
            Stil::Kammer => 0,
            Stil::Platte => 1,
            Stil::Altbau => 2,
            Stil::Haus => 3,
            Stil::Glas => 4,
        }]
    }
}

#[cfg(test)]
mod tests {
    use super::super::grundriss::{plan, plan_mit};
    use super::super::layout::SLAB;
    use super::super::wohnung::{adresse, zuschnitt};
    use super::*;

    #[test]
    fn rooms_are_tall_and_a_third_longer_than_before() {
        for gruppe in [
            "slums",
            "hochhaeuser",
            "altstadt",
            "haeuser",
            "wolkenkratzer",
        ] {
            for nr in 1..12 {
                let z = zuschnitt(&adresse(&format!("{gruppe}/h@3,4#5.{nr}")).unwrap());
                let (neu, alt) = (plan(&z, 0.0, 0.0), plan_mit(&z, 0.0, 0.0, &ALTE_MASSE));
                let licht = neu.hoehe - SLAB - 0.1;
                assert!((3.29..3.81).contains(&licht), "{gruppe} {licht}");
                assert!((neu.breite / alt.breite - MASSE.raum).abs() < 1e-9);
                assert!((neu.tiefe / alt.tiefe - MASSE.raum).abs() < 1e-9);
                assert!(neu.raeume.len() >= alt.raeume.len(), "{gruppe} {nr}");
            }
        }
    }

    #[test]
    fn a_big_unit_never_gets_a_smaller_flat() {
        let z = zuschnitt(&adresse("hochhaeuser/h@3,4#5.1").unwrap());
        let (neu, alt) = (plan(&z, 25.0, 12.0), plan_mit(&z, 25.0, 12.0, &ALTE_MASSE));
        assert!(neu.breite >= alt.breite && neu.tiefe >= alt.tiefe);
        assert!(neu.raeume.len() >= alt.raeume.len());
    }
}
