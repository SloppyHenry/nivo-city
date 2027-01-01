use super::*;
use crate::einkauf::moebelliste::LISTEN;
use crate::einkauf::plan::plan;
use crate::einkauf::raeume;
use crate::hausart;
use crate::leben::geschaeft::art;

fn neue() -> impl Iterator<Item = (&'static String, &'static Raum)> {
    raeume().filter(|(_, r)| r.neu)
}

/// Every list is that of a business of the game and names furniture whose size is known.
#[test]
fn lists_name_known_businesses_and_furniture() {
    for (id, l) in LISTEN.iter() {
        assert!(hausart::geschaefte().contains_key(id), "{id}");
        let mut teile: Vec<&String> = vec![&l.theke, &l.licht];
        teile.extend(&l.hocker);
        for reihe in [&l.wand, &l.mitte, &l.ecke, &l.nische] {
            teile.extend(reihe.iter().map(|(t, _)| t));
        }
        teile.extend(l.bild.iter().map(|(t, _)| t));
        teile.extend(l.tische.iter().flat_map(|g| [&g.tisch, &g.stuhl]));
        teile.extend(l.spiegel.iter().flat_map(|s| [&s.stuhl, &s.spiegel]));
        for t in teile {
            assert!(STUECKE.contains_key(t), "{id}: {t}");
        }
    }
}

/// Whatever is chosen on the map: a till, goods or seats, and everything inside its rooms.
#[test]
fn every_room_becomes_the_chosen_business() {
    for (modell, raum) in neue() {
        for (id, l) in LISTEN.iter() {
            let a = art(&hausart::geschaefte()[id].waren).unwrap();
            let name = format!("{modell}={id}");
            let p = plan(&name, a).unwrap_or_else(|| panic!("{name}"));
            assert!(!p.kassen.is_empty(), "{name}: no till");
            if l.hocker.is_some() {
                assert!(p.sitze.len() >= 8, "{name}: {} seats", p.sitze.len());
                assert!(p.faecher.is_empty(), "{name}");
            } else if l.spiegel.is_some() {
                assert!(p.sitze.len() >= 3, "{name}: {} seats", p.sitze.len());
            } else {
                assert!(p.faecher.len() >= 12, "{name}: {}", p.faecher.len());
            }
            assert_eq!(p.weitere.len(), raum.weitere.len());
            for o in &p.orte {
                assert!(p.drin(o.x, o.z, 0.01), "{name}: {o:?}");
            }
            for f in &p.faecher {
                assert!(p.drin(f.x, f.z, 0.0) && f.platz > 0, "{name}: {f:?}");
            }
        }
    }
}

/// Another business gives other furniture; the same one always the same.
#[test]
fn the_choice_decides() {
    let teile = |id: &str| {
        let a = art(&hausart::geschaefte()[id].waren).unwrap();
        let p = plan(&format!("stadtbauten/gruenderzeit={id}"), a).unwrap();
        p.orte
    };
    assert_ne!(teile("spaeti"), teile("plattenladen"));
    assert_ne!(teile("spaeti"), teile("kneipe"));
    assert_eq!(teile("kneipe"), teile("kneipe"));
}
