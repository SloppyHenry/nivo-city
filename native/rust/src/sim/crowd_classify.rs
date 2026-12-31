//! Sorts the models standing in the city into the [`Kind`]s of places people use.

use super::crowd_places::Kind;
use crate::hausart::{self, Art};

/// Model groups that are no buildings (plants, vehicles, street parts, interiors …).
const NOT_BUILDINGS: [&str; 20] = [
    "baustelle",
    "baeume",
    "blumen",
    "buesche",
    "gras",
    "fahrzeuge",
    "menschen",
    "strasse",
    "strassenkehren",
    "bruecke",
    "dachbausatz",
    "innen",
    "unterwelt",
    "park",
    "parken",
    "plaetze",
    "props",
    "pflanzen",
    "kleinkram",
    "garten",
];

/// Plants and the video boards on the walls: nobody goes there, but their names may contain the
/// words of a shop or a venue ("buchs", "buche", the motif "kino").
const NO_PLACES: [&str; 6] = [
    "baeume",
    "bildschirme",
    "blumen",
    "buesche",
    "gras",
    "pflanzen",
];

/// Fence and wall of the power station, its ruin, the footbridge of the canal and the big wheel,
/// whose own bridge no walker knows: nobody goes there on their way.
const BARRIERS: [&str; 5] = ["kanalbruecke", "kw_mauer", "kw_zaun", "mondrad", "ruine_"];

/// Kind of a model ("group/name" or just the name); `None` for everything else.
pub fn classify(model: &str) -> Option<Kind> {
    let name = model.rsplit('/').next().unwrap_or(model);
    if model
        .split_once('/')
        .is_some_and(|(g, _)| NO_PLACES.contains(&g))
    {
        return None;
    }
    if BARRIERS.iter().any(|b| name.starts_with(b)) {
        return None;
    }
    // Before any word in the name: the home version of a bar is no bar.
    if hausart::art(model) == Some(Art::Wohnhaus) {
        return Some(Kind::Home);
    }
    if let Some(venue) = super::crowd_venue::classify(model) {
        return Some(venue);
    }
    let has = |words: &[&str]| words.iter().any(|w| name.contains(w));
    Some(
        if has(&["laden", "baecker", "buch", "galerie", "pfandhaus"]) {
            Kind::Shop
        } else if has(&["imbiss", "pommes", "budenzeile", "currywurst"]) {
            Kind::Snack
        } else if has(&["cafe", "diner"]) {
            Kind::Food
        } else if has(&["parkbank"]) {
            Kind::Bench
        } else if has(&["picknicktisch"]) {
            Kind::Table
        } else if has(&["bushaltestelle"]) {
            Kind::Stop
        } else if has(&["litfass"]) {
            Kind::Poster
        } else if has(&["muelleimer"]) {
            Kind::Bin
        } else if has(&["trinkbrunnen"]) {
            Kind::Fountain
        } else if has(&["marktstand", "kiosk"]) {
            Kind::Stall
        } else if has(&["brunnen", "denkmal", "uhrensaeule"]) {
            Kind::Sight
        } else if has(&[
            "rutsche",
            "schaukel",
            "wippe",
            "sandkasten",
            "tischtennis",
            "pavillon",
        ]) {
            Kind::Play
        } else if has(&[
            "wohn",
            "reihenhaus",
            "landhaus",
            "holzhaus",
            "bungalow",
            "villa",
            "veranda",
            "vorstadt_",
            "mietshaus",
            "altbau",
            "zeilenbau",
        ]) {
            Kind::Home
        } else {
            // Buildings come as "group/name", street furniture as a bare name.
            match model.split_once('/') {
                Some((group, _)) if !NOT_BUILDINGS.contains(&group) => Kind::Building,
                _ => return None,
            }
        },
    )
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn models_are_sorted_into_kinds() {
        assert_eq!(classify("haeuser/stadthaus_laden"), Some(Kind::Shop));
        assert_eq!(classify("altstadt/haus_bar"), Some(Kind::Bar));
        assert_eq!(classify("altstadt/haus_bar_wohnen"), Some(Kind::Home));
        assert_eq!(classify("altstadt/haus_baecker_wohnen"), Some(Kind::Home));
        assert_eq!(classify("kulturmeile/cafe"), Some(Kind::Food));
        assert_eq!(classify("pommesbude/pommesbude_aussen"), Some(Kind::Snack));
        assert_eq!(classify("bahnhofsviertel/imbiss_zeile"), Some(Kind::Snack));
        assert_eq!(classify("parkbank"), Some(Kind::Bench));
        assert_eq!(classify("haeuser/wohnhaus"), Some(Kind::Home));
        assert_eq!(classify("haeuser/reihenhaus2_1"), Some(Kind::Home));
        assert_eq!(classify("ortsbau/zeilenbau_riegel"), Some(Kind::Home));
        assert_eq!(classify("ortsbau/reihenhaus_schmal_a"), Some(Kind::Home));
        assert_ne!(classify("ortsbau/flachbau_kita"), Some(Kind::Home));
        assert_ne!(classify("ortsbau/einzelgarage_kurz"), Some(Kind::Home));
        assert_eq!(classify("baeume/eiche"), None);
        assert_eq!(classify("buesche/buchs_kugel_s0"), None);
        assert_eq!(classify("altstadt/buchladen"), Some(Kind::Shop));
        assert_eq!(classify("strassenlaterne"), None);
        assert_eq!(classify("aemter/rathaus"), Some(Kind::Building));
        assert_eq!(classify("hochhaeuser/turm_3"), Some(Kind::Building));
        assert_eq!(classify("plaetze/zeitungskiosk"), Some(Kind::Stall));
        assert_eq!(classify("plaetze/brunnen"), Some(Kind::Sight));
        assert_eq!(classify("park/trinkbrunnen"), Some(Kind::Fountain));
        assert_eq!(classify("props/parkbank_klassisch_neon"), Some(Kind::Bench));
        assert_eq!(classify("parken/park_garage_multi"), None);
        assert_eq!(classify("props/baustelle_barke"), None);
        assert_eq!(classify("props/e_ladesaeule_neon"), None);
        assert_eq!(classify("pflanzen/busch_rund"), None);
        assert_eq!(classify("bildschirme/quer_10x6_kino"), None);
        assert_eq!(classify("bildschirme/dach_16x9_burger"), None);
        assert_eq!(classify("kraftwerk/kw_mauer_gerade"), None);
        assert_eq!(classify("kraftwerk/kw_zaun_ecke"), None);
        assert_eq!(classify("ruine/ruine_halle"), None);
        assert_eq!(classify("hafen/kanalbruecke"), None);
        assert_eq!(classify("fahrgeschaefte/mondrad_uferplatz"), None);
        assert_eq!(classify("kraftwerk/kw_kontrolle"), Some(Kind::Building));
    }
}
