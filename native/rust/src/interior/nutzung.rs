//! Which buildings hold apartments. The house models of hotels, the hospital, town halls and
//! the Broadway blocks also have numbered units on their floors, but nobody rents or buys
//! one there: hotel rooms, wards and offices.

/// Models with units that are no apartments; hotels are known by their name.
const KEINE_WOHNUNGEN: [&str; 4] = [
    "bahnhofsviertel/motel",
    "kulturmeile/rathaus_klein",
    "oeffentlich/krankenhaus",
    "wahrzeichen/rathaus",
];

/// Whether `haus` (`group/model`, with or without its place `@x,z`) has apartments to rent,
/// buy or live in.
pub fn hat_wohnungen(haus: &str) -> bool {
    let modell = haus.split('@').next().unwrap_or(haus);
    let (gruppe, name) = modell.split_once('/').unwrap_or(("", modell));
    !(gruppe == "broadway" || name.starts_with("hotel_") || KEINE_WOHNUNGEN.contains(&modell))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn hotels_hospital_town_halls_and_broadway_have_no_apartments() {
        for id in [
            "hochhaeuser/hotel_neon@10,-20",
            "bahnhofsviertel/hotel_luna",
            "oeffentlich/krankenhaus@1,2",
            "wahrzeichen/rathaus",
            "broadway/insel_trapez_l@0,0",
        ] {
            assert!(!hat_wohnungen(id), "{id}");
        }
        for id in ["hochhaeuser/mt_wohn@10,-20", "altstadt/haus_erker", ""] {
            assert!(hat_wohnungen(id), "{id}");
        }
    }
}
