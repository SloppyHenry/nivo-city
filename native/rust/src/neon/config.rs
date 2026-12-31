//! How much neon a house gets: levels, which building group has which level, and the quarters
//! with their factor and colors (`resources/config/city_neon.json`).

use crate::hausart;
use serde::Deserialize;
use std::collections::BTreeMap;

/// Chances 0..1 per kind of neon.
#[derive(Deserialize, Clone, Copy, Default, Debug)]
#[serde(default)]
pub struct Level {
    pub edge: f32,
    /// Roof levels that get a ring at most (whole number; JSON written by Godot has 1.0).
    pub rings: f32,
    pub corner: f32,
    /// Tube along the facade above the ground floor.
    pub strip: f32,
    pub blade: f32,
    pub band: f32,
    pub board: f32,
    pub roof: f32,
}

#[derive(Deserialize, Clone, Default, Debug)]
#[serde(default)]
pub struct Quarter {
    pub factor: f32,
    /// Colors by name ([`Config::colors`]).
    pub colors: Vec<String>,
}

#[derive(Deserialize, Clone, Default, Debug)]
#[serde(default)]
pub struct Config {
    /// Order of the color indices in the result.
    pub colors: Vec<String>,
    pub levels: BTreeMap<String, Level>,
    /// Building group or "group/model" to level; "" = all others.
    pub houses: BTreeMap<String, String>,
    /// Area name to quarter; "" = all others.
    pub quarters: BTreeMap<String, Quarter>,
}

/// One picture of the sign atlas.
#[derive(Deserialize, Clone, Default, Debug)]
#[serde(default)]
pub struct Motif {
    pub name: String,
    /// "band", "blade", "roof", "board" or "panel" (dark, behind lettering).
    pub kind: String,
    /// Roof letters and billboards: building groups or models it fits; empty = everywhere. The
    /// signs on the walls follow from what the house is ([`crate::hausart`]).
    pub houses: Vec<String>,
}

impl Config {
    /// Homes keep their tubes but get no advertising, whatever their group has.
    pub fn level(&self, model: &str) -> Level {
        let group = model.split('/').next().unwrap_or("");
        let level = [model, group, ""]
            .iter()
            .find_map(|k| self.houses.get(*k))
            .and_then(|n| self.levels.get(n))
            .copied()
            .unwrap_or_default();
        if hausart::art(model) == Some(hausart::Art::Laden) {
            // Its signs come from its business ([`super::shops`]), not from the dice.
            return Level {
                blade: 0.0,
                band: 0.0,
                ..level
            };
        }
        if hausart::reklame_erlaubt(model) {
            return level;
        }
        Level {
            blade: 0.0,
            band: 0.0,
            board: 0.0,
            roof: 0.0,
            ..level
        }
    }

    /// Factor and color indices of an area.
    pub fn quarter(&self, area: &str) -> (f32, Vec<usize>) {
        let Some(q) = self.quarters.get(area).or_else(|| self.quarters.get("")) else {
            return (1.0, (0..self.colors.len()).collect());
        };
        let index = |c: &String| self.colors.iter().position(|n| n == c);
        (q.factor, q.colors.iter().filter_map(index).collect())
    }
}

impl Motif {
    pub fn fits(&self, model: &str) -> bool {
        let group = model.split('/').next().unwrap_or("");
        self.houses.is_empty() || self.houses.iter().any(|h| h == model || h == group)
    }
}
