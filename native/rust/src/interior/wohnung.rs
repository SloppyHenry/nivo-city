//! Apartments in every upper floor of every building. An apartment is named by its
//! address `<house>#<floor>.<number>` (house = `group/model@x,z`). Everything else
//! follows from the address alone, so server and client always agree: the cut
//! (style, rooms, size), the price, the rent and the NPC living there.

pub use crate::namen::Wurf;

use super::ausblick::Ausblick;

/// Building style; it shapes ceilings, windows and the kind of cuts.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Stil {
    /// Slums: small rooms, small windows, low ceilings.
    Kammer,
    /// Towers and blocks: compact cuts, window bands.
    Platte,
    /// Old town and courtyards: high ceilings, tall narrow windows.
    Altbau,
    /// Houses: generous rooms.
    Haus,
    /// Skyscrapers: open plan, glass from floor to ceiling.
    Glas,
}

impl Stil {
    pub fn von_gruppe(gruppe: &str) -> Stil {
        match gruppe {
            "slums" | "industrie" | "werkviertel" => Stil::Kammer,
            "altstadt" | "hinterhoefe" | "kulturmeile" => Stil::Altbau,
            "haeuser" => Stil::Haus,
            "wolkenkratzer" | "wahrzeichen" => Stil::Glas,
            _ => Stil::Platte,
        }
    }

    pub fn name(self) -> &'static str {
        match self {
            Stil::Kammer => "Kammer",
            Stil::Platte => "Stadtwohnung",
            Stil::Altbau => "Altbau",
            Stil::Haus => "Hauswohnung",
            Stil::Glas => "Glas-Suite",
        }
    }

    /// CR per square metre.
    fn qm_preis(self) -> f64 {
        match self {
            Stil::Kammer => 25.0,
            Stil::Platte => 45.0,
            Stil::Altbau => 70.0,
            Stil::Haus => 60.0,
            Stil::Glas => 120.0,
        }
    }

    /// Possible room counts (living room included).
    fn zimmer(self) -> &'static [usize] {
        match self {
            Stil::Kammer => &[1, 1, 2],
            Stil::Platte => &[1, 2, 2, 3],
            Stil::Altbau => &[2, 3, 3, 4],
            Stil::Haus => &[2, 3, 3],
            Stil::Glas => &[2, 3, 4],
        }
    }
}

#[derive(Clone, Debug, PartialEq)]
pub struct Adresse {
    pub haus: String,
    pub stock: i64,
    pub nr: i64,
}

impl Adresse {
    pub fn gruppe(&self) -> &str {
        self.haus.split('/').next().unwrap_or("")
    }

    /// The whole house (`#0.<levels>`), not one apartment in it.
    pub fn ganz(&self) -> bool {
        self.stock == 0
    }

    /// Levels of the unit: a house its storeys, an apartment one.
    pub fn etagen(&self) -> usize {
        if self.ganz() { self.nr as usize } else { 1 }
    }

    pub fn text(&self) -> String {
        format!("{}#{}.{}", self.haus, self.stock, self.nr)
    }
}

/// `group/model@x,z#floor.number`; None for anything else.
pub fn adresse(text: &str) -> Option<Adresse> {
    if text.len() > 120 {
        return None;
    }
    let (haus, einheit) = text.split_once('#')?;
    let (name, at) = haus.split_once('@')?;
    let (gruppe, modell) = name.split_once('/')?;
    let (x, z) = at.split_once(',')?;
    let ok = |s: &str| !s.is_empty() && s.chars().all(|c| c.is_ascii_alphanumeric() || c == '_');
    if !ok(gruppe) || !ok(modell) || x.parse::<i64>().is_err() || z.parse::<i64>().is_err() {
        return None;
    }
    let (stock, nr) = einheit.split_once('.')?;
    let (stock, nr) = (stock.parse::<i64>().ok()?, nr.parse::<i64>().ok()?);
    let wohnung = (1..=199).contains(&stock) && (1..=99).contains(&nr);
    let ganz = stock == 0 && (1..=6).contains(&nr);
    (wohnung || ganz).then(|| Adresse {
        haus: haus.to_string(),
        stock,
        nr,
    })
}

/// The nominal cut of an apartment, before it is scaled (`masse.rs`) and fitted to the space.
#[derive(Clone, Debug, PartialEq)]
pub struct Zuschnitt {
    pub stil: Stil,
    pub zimmer: usize,
    /// Storeys (houses); 1 for an apartment.
    pub etagen: usize,
    pub ganz: bool,
    pub breite: f64,
    pub tiefe: f64,
    /// Depth of the front band (bath, kitchen, entrance).
    pub vorne: f64,
    /// Entrance door position along the front, 0..1.
    pub tuer: f64,
    pub bad_links: bool,
    /// Kitchen open to the hall.
    pub offen: bool,
    /// Widths of the back rooms as shares (sum 1); first is the living room.
    pub teilung: Vec<f64>,
    /// Its windows on the facade; none: windows by style.
    pub ausblick: Option<Ausblick>,
}

/// Nominal depth of the cross hall (built: `masse.rs`).
const FLUR: f64 = 1.3;

pub fn zuschnitt(a: &Adresse) -> Zuschnitt {
    let stil = Stil::von_gruppe(a.gruppe());
    let mut w = Wurf::aus(&a.text(), 7);
    if a.ganz() && a.etagen() > 1 {
        return haus(a, stil, &mut w);
    }
    let zimmer = w.wahl(stil.zimmer());
    let gross = if stil == Stil::Glas { 1.25 } else { 1.0 };
    let (breite, tiefe, vorne) = if zimmer == 1 {
        let k = if stil == Stil::Kammer { 0.9 } else { 1.0 };
        (w.zwischen(5.6, 7.0) * k, w.zwischen(6.6, 7.8) * k, 0.0)
    } else {
        let back = w.zwischen(3.8, 5.0) * gross;
        let vorne = w.zwischen(2.5, 3.2);
        let per = w.zwischen(3.2, 4.4) * gross;
        (per * zimmer as f64 + 1.5, vorne + FLUR + back, vorne)
    };
    let mut teilung: Vec<f64> = (0..zimmer)
        .map(|i| if i == 0 { 1.5 } else { w.zwischen(0.9, 1.2) })
        .collect();
    let summe: f64 = teilung.iter().sum();
    teilung.iter_mut().for_each(|t| *t /= summe);
    if w.zahl() % 2 == 1 {
        teilung.reverse();
    }
    Zuschnitt {
        stil,
        zimmer,
        etagen: 1,
        ganz: a.ganz(),
        breite,
        tiefe,
        vorne,
        tuer: w.wahl(&[0.25, 0.5, 0.75, 0.3, 0.7]),
        bad_links: w.zahl().is_multiple_of(2),
        offen: stil == Stil::Glas || w.zahl().is_multiple_of(3),
        teilung,
        ausblick: Ausblick::von(a),
    }
}

/// A whole house of several storeys: rooms on every level, stairs between them.
fn haus(a: &Adresse, stil: Stil, w: &mut Wurf) -> Zuschnitt {
    let etagen = a.etagen();
    Zuschnitt {
        stil,
        zimmer: 2 * etagen,
        etagen,
        ganz: true,
        breite: w.zwischen(6.6, 8.4),
        tiefe: w.zwischen(10.6, 12.4),
        vorne: 0.0,
        tuer: w.wahl(&[0.3, 0.5, 0.7]),
        bad_links: w.zahl().is_multiple_of(2),
        offen: true,
        teilung: vec![1.0],
        ausblick: Ausblick::von(a),
    }
}

impl Zuschnitt {
    pub fn flaeche(&self) -> f64 {
        (self.breite * self.tiefe * self.etagen as f64).round()
    }

    pub fn name(&self) -> String {
        if self.ganz {
            let art = match self.stil {
                Stil::Kammer => "Hütte",
                Stil::Glas => "Villa",
                _ => "Stadthaus",
            };
            return format!("{}-Zimmer-{art}", self.zimmer);
        }
        if self.zimmer == 1 {
            format!("1-Zimmer-{}", self.stil.name())
        } else {
            format!("{}-Zimmer-{}", self.zimmer, self.stil.name())
        }
    }
}

/// Purchase price in CR: area, style, and higher floors cost more.
pub fn preis(a: &Adresse) -> i64 {
    let z = zuschnitt(a);
    let lage = 1.0 + 0.015 * a.stock.min(80) as f64;
    ((z.flaeche() * z.stil.qm_preis() * lage) / 10.0).round() as i64 * 10
}

/// Rent per real hour in CR.
pub fn miete(a: &Adresse) -> i64 {
    (preis(a) / 300).max(1)
}

/// NPC owner of an apartment before any player bought it.
#[derive(Clone, Debug, PartialEq)]
pub struct Eigner {
    pub besitzer: String,
    pub firma: bool,
    /// `leer` (for sale, empty), `vermietet` (for sale with tenant) or `selbst`
    /// (the owner lives there and does not sell).
    pub stand: &'static str,
    pub mieter: String,
}

impl Eigner {
    pub fn zu_verkaufen(&self) -> bool {
        self.stand != "selbst"
    }
}

/// Who owns and who lives in the apartment: companies own most rented flats, people
/// live in their own. Whole houses often belong to one company.
pub fn eigner(a: &Adresse) -> Eigner {
    let mut w = Wurf::aus(&a.text(), 31);
    let roll = w.zwischen(0.0, 1.0);
    let stand = if roll < 0.3 {
        "leer"
    } else if roll < 0.8 {
        "vermietet"
    } else {
        "selbst"
    };
    let firma = stand != "selbst" && w.chance(0.65);
    let besitzer = if firma {
        // One company per house in most cases, sometimes one per floor.
        let seed = if w.chance(0.7) {
            a.haus.clone()
        } else {
            format!("{}#{}", a.haus, a.stock)
        };
        crate::namen::firma(&seed)
    } else {
        crate::namen::person(&a.text(), 50)
    };
    let mieter = if stand == "vermietet" {
        crate::namen::person(&a.text(), 0)
    } else {
        String::new()
    };
    Eigner {
        besitzer,
        firma,
        stand,
        mieter,
    }
}

/// Name of a new tenant after `runde` changes of tenant.
pub fn npc_name(text: &str, runde: u64) -> String {
    crate::namen::person(text, runde)
}

#[cfg(test)]
mod tests {
    use super::*;

    fn a(t: &str) -> Adresse {
        adresse(t).expect("valid")
    }

    #[test]
    fn reads_and_rejects_addresses() {
        let x = a("hochhaeuser/mt_wohn@120,-40#7.2");
        assert_eq!((x.stock, x.nr, x.gruppe()), (7, 2, "hochhaeuser"));
        assert_eq!(x.text(), "hochhaeuser/mt_wohn@120,-40#7.2");
        for bad in [
            "x#1.1",
            "a/b@1,2#0.7",
            "a/b@1,2#1.0",
            "a/b@1,q#1.1",
            "a/b c@1,2#1.1",
            "a/b@1,2",
        ] {
            assert!(adresse(bad).is_none(), "{bad}");
        }
    }

    #[test]
    fn cuts_differ_and_stay_the_same() {
        let one = zuschnitt(&a("altstadt/eck@0,0#1.1"));
        assert_eq!(one, zuschnitt(&a("altstadt/eck@0,0#1.1")));
        let mut kinds = std::collections::HashSet::new();
        for nr in 1..30 {
            let z = zuschnitt(&a(&format!("altstadt/eck@0,0#2.{nr}")));
            kinds.insert((z.zimmer, (z.breite * 2.0) as i64, z.bad_links));
            assert!((z.teilung.iter().sum::<f64>() - 1.0).abs() < 1e-9);
        }
        assert!(kinds.len() > 8, "only {} cuts", kinds.len());
    }

    #[test]
    fn style_and_floor_set_the_price() {
        let low = preis(&a("slums/huette@0,0#1.1"));
        let glass = preis(&a("wolkenkratzer/wk_glas@0,0#1.1"));
        assert!(glass > low * 3, "{glass} vs {low}");
        assert!(preis(&a("hochhaeuser/x@0,0#40.1")) > 0);
        assert!(miete(&a("slums/huette@0,0#1.1")) >= 1);
    }
}
