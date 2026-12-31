//! The business of a single house, for everybody who only knows it by a name: a house whose
//! business does not follow from its model carries it along as "group/model=business".

use serde::{Deserialize, Serialize};

use super::{DATEI, Geschaeft, Wunsch, geschaefte, haus, ohne_ort};

/// What people on the street come to a business for.
#[derive(Clone, Copy, Debug, Default, Deserialize, PartialEq, Eq, Serialize)]
#[serde(rename_all = "lowercase")]
pub enum Ziel {
    #[default]
    Shop,
    /// Served over a counter, eaten standing.
    Snack,
    /// Eaten at a table inside.
    Food,
    Stall,
    Bar,
    Club,
}

/// The name of house `modell` ("group/model@x,z") with its business there; the bare model
/// where the business is the one of the model anyway.
pub fn mit_geschaeft(modell: &str, wunsch: &Wunsch) -> String {
    let nur = ohne_ort(modell);
    let hier = haus(modell, wunsch).and_then(|h| h.laden);
    match (hier, DATEI.laeden.get(nur)) {
        (Some(l), Some(s)) if l.geschaeft != s.geschaeft => format!("{nur}={}", l.geschaeft),
        _ => nur.to_string(),
    }
}

/// Id of the business in the house `modell` ("group/model" or "group/model=business").
pub fn geschaeft_id(modell: &str) -> Option<&str> {
    let standard = DATEI.laeden.get(ohne_ort(modell))?;
    let eigen = modell.split_once('=').map(|(_, g)| g);
    Some(
        eigen
            .filter(|g| geschaefte().contains_key(*g))
            .unwrap_or(&standard.geschaeft),
    )
}

/// Business in the house `modell` ("group/model" or "group/model=business"); `None` for all
/// that is no shop.
pub fn geschaeft(modell: &str) -> Option<&'static Geschaeft> {
    let standard = DATEI.laeden.get(ohne_ort(modell))?;
    let eigen = modell
        .split_once('=')
        .and_then(|(_, g)| geschaefte().get(g));
    eigen.or_else(|| geschaefte().get(&standard.geschaeft))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_house_carries_the_business_of_its_place() {
        let ohne = Wunsch::default();
        assert_eq!(
            mit_geschaeft("altstadt/haus_buch@3,4", &ohne),
            "altstadt/haus_buch"
        );
        assert_eq!(
            mit_geschaeft("haeuser/wohnhaus@3,4", &ohne),
            "haeuser/wohnhaus"
        );
        let namen: Vec<String> = (0..60)
            .map(|x| mit_geschaeft(&format!("altstadt/haus_erker@{x},0"), &ohne))
            .collect();
        for art in ["", "=buchladen", "=friseur", "=baeckerei", "=plattenladen"] {
            let name = format!("altstadt/haus_erker{art}");
            assert!(namen.contains(&name), "{name}");
        }
        let blumen = Wunsch {
            geschaeft: Some("blumen".into()),
            ..Wunsch::default()
        };
        let name = mit_geschaeft("altstadt/haus_buch@3,4", &blumen);
        assert_eq!(name, "altstadt/haus_buch=blumen");
        assert_eq!(geschaeft(&name), geschaefte().get("blumen"));
        assert_eq!(
            geschaeft("altstadt/haus_buch"),
            geschaefte().get("buchladen")
        );
        assert_eq!(geschaeft("haeuser/wohnhaus=blumen"), None);
    }
}
