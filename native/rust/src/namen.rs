//! Names for NPCs: private people and companies, deterministic from a seed text, so the
//! server, the game and the phone always show the same names without storing them.

/// Small deterministic random source from a text (FNV-1a, then xorshift).
pub struct Wurf(u64);

impl Wurf {
    pub fn aus(text: &str, salz: u64) -> Wurf {
        let mut h: u64 = 0xcbf2_9ce4_8422_2325 ^ salz.wrapping_mul(0x9e37_79b9_7f4a_7c15);
        for b in text.bytes() {
            h ^= u64::from(b);
            h = h.wrapping_mul(0x0100_0000_01b3);
        }
        Wurf(h | 1)
    }

    pub fn zahl(&mut self) -> u64 {
        self.0 ^= self.0 << 13;
        self.0 ^= self.0 >> 7;
        self.0 ^= self.0 << 17;
        self.0
    }

    /// Uniform in [a, b).
    pub fn zwischen(&mut self, a: f64, b: f64) -> f64 {
        a + (b - a) * ((self.zahl() >> 11) as f64 / (1u64 << 53) as f64)
    }

    pub fn wahl<T: Copy>(&mut self, aus: &[T]) -> T {
        aus[(self.zahl() % aus.len() as u64) as usize]
    }

    /// True with probability `p`.
    pub fn chance(&mut self, p: f64) -> bool {
        self.zwischen(0.0, 1.0) < p
    }
}

const VORNAMEN: &[&str] = &[
    "Mira", "Jonas", "Ayla", "Theo", "Lena", "Karim", "Ida", "Milan", "Nora", "Emil", "Yuki",
    "Paul", "Sena", "Ole", "Frieda", "Malik", "Greta", "Luca", "Hanna", "Noah", "Zoe", "Anton",
    "Leyla", "Bruno", "Elif", "Viktor", "Maja", "Tariq", "Lotte", "Jasper", "Amara", "Kenji",
    "Rosa", "Dario", "Ines", "Fynn", "Selin", "Oskar", "Nele", "Rafael",
];
const NACHNAMEN: &[&str] = &[
    "Brandt",
    "Okafor",
    "Kessler",
    "Novak",
    "Yilmaz",
    "Hartmann",
    "Silva",
    "Lorenz",
    "Petrov",
    "Weiss",
    "Tanaka",
    "Krüger",
    "Morel",
    "Albers",
    "Haas",
    "Demir",
    "Vogt",
    "Rossi",
    "Lindqvist",
    "Mbeki",
    "Sommer",
    "Kowalski",
    "Reyes",
    "Falk",
    "Nakamura",
    "Böhm",
    "Adeyemi",
    "Winter",
    "Castillo",
    "Engel",
    "Horvat",
    "Stein",
    "Quist",
    "Arslan",
    "Wagner",
    "Ito",
];
/// First part of a company name: invented words that sound like the city.
const MARKEN: &[&str] = &[
    "Nordlicht",
    "Neonbogen",
    "Stadtkern",
    "Hafenblick",
    "Lumen",
    "Kupferdach",
    "Ostwind",
    "Glasturm",
    "Nachtfalke",
    "Ziegelrot",
    "Blauhaus",
    "Weitsicht",
    "Mondhof",
    "Stahlbrücke",
    "Funkenflug",
    "Altbaukunst",
    "Rheinglanz",
    "Vierstein",
    "Hochpunkt",
    "Grauwerk",
];
const BRANCHEN: &[&str] = &[
    "Immobilien",
    "Wohnbau",
    "Hausverwaltung",
    "Grundbesitz",
    "Wohnen",
    "Bauträger",
    "Estate",
    "Liegenschaften",
];
const FORMEN: &[&str] = &["GmbH", "AG", "KG", "GmbH & Co. KG", "eG", "Holding"];

/// A private person, e.g. "Mira Brandt".
pub fn person(seed: &str, runde: u64) -> String {
    let mut w = Wurf::aus(seed, 101 + runde);
    format!("{} {}", w.wahl(VORNAMEN), w.wahl(NACHNAMEN))
}

/// A company, e.g. "Nordlicht Wohnbau GmbH" or "Kessler & Novak Immobilien KG".
pub fn firma(seed: &str) -> String {
    let mut w = Wurf::aus(seed, 7001);
    let form = w.wahl(FORMEN);
    let branche = w.wahl(BRANCHEN);
    match w.zahl() % 3 {
        0 => format!(
            "{} & {} {branche} {form}",
            w.wahl(NACHNAMEN),
            w.wahl(NACHNAMEN)
        ),
        1 => format!("{} {branche} {form}", w.wahl(NACHNAMEN)),
        _ => format!("{} {branche} {form}", w.wahl(MARKEN)),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn names_stay_the_same_and_vary() {
        assert_eq!(person("a", 0), person("a", 0));
        assert_eq!(firma("a"), firma("a"));
        let people: std::collections::HashSet<String> =
            (0..200).map(|i| person(&format!("x{i}"), 0)).collect();
        let firms: std::collections::HashSet<String> =
            (0..200).map(|i| firma(&format!("x{i}"))).collect();
        assert!(people.len() > 150 && firms.len() > 150);
        assert!(
            firms
                .iter()
                .all(|f| FORMEN.iter().any(|form| f.ends_with(form)))
        );
    }

    #[test]
    fn a_new_round_gives_a_new_person() {
        let names: std::collections::HashSet<String> = (0..10).map(|r| person("a", r)).collect();
        assert!(names.len() > 5);
    }
}
