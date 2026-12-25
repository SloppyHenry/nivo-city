use super::super::einrichtung::{anwenden, lesen};
use super::super::moebel_katalog as kat;
use super::*;
use serde_json::{Value, json};

const HAUS: &str = "altstadt/haus_fachwerk@10,20#0.3";

/// Sold whole as well, but nobody opened it.
const ZU: &str = "haeuser/stadthaus_wohnen";

/// The table with a house in it that is not on the list.
pub(super) fn mit_fremdem(mut alle: BTreeMap<String, Vec<Etage>>) -> BTreeMap<String, Vec<Etage>> {
    let text = include_str!("../../../../resources/interiors/hausraeume.json");
    let mut noch: BTreeMap<String, Vec<Etage>> = serde_json::from_str(text).unwrap();
    let raeume = noch.remove(FREIGEGEBEN[3]).unwrap();
    alle.insert(ZU.to_string(), raeume);
    alle
}

fn schluessel(adresse: &str) -> String {
    wohnung_raum::schluessel("anna", adresse)
}

fn stueckzahl(w: &Wohnungen, wer: &str) -> i64 {
    w.lager
        .get(wer)
        .map_or(0, |l| l.iter().map(|p| p.anzahl).sum())
}

/// A house furnished in the generated plan, as a save from before holds it.
fn alter_stand() -> Value {
    let typ = format!("wohnung:{HAUS}~8.0x12.0");
    let moebel: Vec<Value> = ["stuhl_holz", "stuhl_holz", "sofa_solide", "stuhl_billig"]
        .iter()
        .filter(|t| kat::moebel_by_id(t).is_some())
        .enumerate()
        .map(|(i, t)| json!({"uid": format!("m{i}"), "teil": t, "x": i, "y": 0.05, "z": 1.0}))
        .collect();
    assert!(moebel.len() >= 3);
    json!({
        "eintraege": {
            schluessel(HAUS): {
                "typ": typ, "masse": 2, "rev": 7, "naechste_id": 20, "moebel": moebel,
                "wand": "wand_edel", "boden": "boden_spilunke", "besuch": "alle",
                "waende": [{"uid": "w9", "x0": 0.0, "z0": 1.0, "x1": 2.0, "z1": 1.0, "art": "voll"}],
            },
            "anna": {"typ": "innen/wohnen/loft", "masse": 2, "rev": 1, "moebel": []},
        },
        "lager": {"anna": [{"teil": "stuhl_holz", "farbe": "standard", "anzahl": 1}]},
    })
}

fn menge(v: &Value) -> usize {
    v["eintraege"][schluessel(HAUS)]["moebel"]
        .as_array()
        .unwrap()
        .len()
}

#[test]
fn every_storey_is_a_room_with_floor_to_stand_on() {
    for modell in FREIGEGEBEN {
        let etagen = &haeuser()[modell];
        let adresse = format!("{modell}@1,2#0.{}", etagen.len());
        assert_eq!(anzahl(&adresse), etagen.len(), "{modell}");
        assert_eq!(ebenen(&adresse).len(), etagen.len());
        for n in 0..etagen.len() {
            let typ = typ_von(&format!("{adresse}+{n}")).unwrap();
            let r = raum(&typ).unwrap();
            assert!(r.breite > 3.0 && r.tiefe > 4.0, "{typ}: {r:?}");
            assert_eq!(kat::raum(&typ).breite, r.breite);
            assert_eq!(r.tuer_z > KEINE_TUER, n == 0, "{typ}");
            let zu = sperren(&typ).unwrap().boden;
            let halb = [r.breite * 0.5, r.tiefe * 0.5];
            let frei = (0..400).filter(|i| {
                let x = -halb[0] + r.breite * (f64::from(i % 20) + 0.5) / 20.0;
                let z = -halb[1] + r.tiefe * (f64::from(i / 20) + 0.5) / 20.0;
                !zu.iter()
                    .any(|q| x > q[0] && x < q[2] && z > q[1] && z < q[3])
            });
            assert!(frei.count() > 20, "{typ} has no free floor");
        }
        assert!(typ_von(&format!("{adresse}+{}", etagen.len())).is_none());
    }
}

/// Everything goes into the storage, own walls and wallpapers are paid; a second load and a
/// save in between change nothing.
#[test]
fn an_old_furnishing_goes_into_the_storage_once() {
    let alt = alter_stand();
    let w = lesen(&alt);
    assert_eq!(stueckzahl(&w, "anna"), menge(&alt) as i64 + 1);
    let stand = &w.eintraege[&schluessel(HAUS)];
    assert_eq!(stand.typ, format!("wohnung:{HAUS}+0"));
    assert!(stand.moebel.is_empty() && stand.waende.is_empty());
    assert_eq!((stand.masse, stand.rev), (STAND_MASSE, 8));
    assert_eq!(stand.besuch, "alle");
    let u = &w.umstellung[&schluessel(HAUS)];
    assert_eq!(u.moebel, menge(&alt));
    let wand = kat::oberflaeche_by_id("wand_edel").unwrap().preis;
    assert_eq!(u.geld, wand + 2 * e::WAND_PREIS_PRO_M);
    assert_eq!(w.eintraege["anna"].typ, "innen/wohnen/loft");
    let noch = lesen(&json!(w));
    assert_eq!(noch, w, "nothing left to do");
}

#[test]
fn other_homes_and_generated_houses_stay_as_they_are() {
    let adressen = [
        "haeuser/stadthaus_wohnen@1,2#0.4",
        "hochhaeuser/mt_wohn@1,2#4.2",
    ];
    for adresse in adressen {
        assert_eq!(anzahl(adresse), 0);
        let mut w = Wohnungen::default();
        let typ = wohnung_raum::typ_mit_masse(adresse, 9.0, 12.0);
        e::sicherstellen(&mut w, &schluessel(adresse), &typ);
        assert_eq!(lesen(&json!(w)), w, "{adresse}");
    }
}

#[test]
fn a_moved_house_keeps_its_furniture_and_a_lost_storey_gives_it_back() {
    let mut w = Wohnungen::default();
    let oben = format!("{HAUS}+1");
    let typ = typ_von(&oben).unwrap();
    let r = raum(&typ).unwrap();
    let mut gestellt = 0;
    for i in 0..400 {
        let x = -r.breite * 0.5 + r.breite * f64::from(i % 20) / 20.0;
        let z = -r.tiefe * 0.5 + r.tiefe * f64::from(i / 20) / 20.0;
        let a = json!({"art": "setzen", "teil": "stuhl_holz", "x": x, "z": z});
        gestellt += i64::from(anwenden(&mut w, &schluessel(&oben), &typ, &a, 9999).is_ok());
    }
    assert!(gestellt > 0, "a chair fits on the first floor");
    let stand = w.eintraege[&schluessel(&oben)].clone();
    let neu = "altstadt/haus_fachwerk@50,60#0.3+1";
    w.eintraege.insert(schluessel(neu), stand.clone());
    umstellen(&mut w);
    let umgezogen = &w.eintraege[&schluessel(neu)];
    assert_eq!(umgezogen.typ, format!("wohnung:{neu}"));
    assert_eq!(umgezogen.moebel, stand.moebel);
    let weg = "haeuser/stadthaus_wohnen@1,2#0.4+1";
    w.eintraege.insert(schluessel(weg), stand);
    umstellen(&mut w);
    assert!(!w.eintraege.contains_key(&schluessel(weg)));
    assert_eq!(stueckzahl(&w, "anna"), gestellt);
}

/// Walls, stairs and the furniture of the house are in the way; its wallpapers stay.
#[test]
fn the_house_itself_stays_as_it_is() {
    let typ = typ_von(HAUS).unwrap();
    let mut w = Wohnungen::default();
    let zu = sperren(&typ).unwrap().boden;
    for q in &zu {
        let (x, z) = ((q[0] + q[2]) * 0.5, (q[1] + q[3]) * 0.5);
        let a = json!({"art": "setzen", "teil": "stuhl_holz", "x": x, "z": z});
        assert!(anwenden(&mut w, &schluessel(HAUS), &typ, &a, 9999).is_err());
    }
    for a in [
        json!({"art": "oberflaeche", "oberflaeche": "wand_edel"}),
        json!({"art": "wand_abreissen", "x0": 0.0, "z0": 0.0}),
        json!({"art": "wand_bauen", "x0": 0.0, "z0": 1.0, "x1": 1.0, "z1": 1.0}),
    ] {
        assert!(anwenden(&mut w, &schluessel(HAUS), &typ, &a, 9999).is_err());
    }
}

/// Nothing hangs in front of the windows, and every storey has a wall that takes a picture.
#[test]
fn pictures_hang_beside_the_windows() {
    use super::super::einrichtung_fenster::{Raum, verdeckt};
    // Between close windows only a narrow one hangs.
    let bilder = ["wandbild_billig", "plakat_rahmen"];
    let mut ohne = Vec::new();
    for modell in FREIGEGEBEN {
        let etagen = &haeuser()[modell];
        for n in 0..etagen.len() {
            let typ = typ_von(&format!("{modell}@1,2#0.{}+{n}", etagen.len())).unwrap();
            let r = Raum::von(&typ);
            assert!(r.loecher.iter().any(|l| l.hoehe[0] > 0.2), "{typ}: windows");
            let p = bilder.iter().find_map(|teil| {
                let bild = super::super::einrichtung::lesen_stueck(&json!({
                    "uid": "m1", "teil": teil, "x": 0.0, "y": 1.5, "z": 0.0, "wand": "-x",
                }))
                .unwrap();
                r.haengen(&bild, kat::moebel_by_id(teil).unwrap(), &[])
            });
            match p {
                Some(p) => assert!(!verdeckt(&r.loecher, &p)),
                None => ohne.push(format!("{modell}+{n}")),
            }
        }
    }
    // Window bands from corner to corner; pictures only hang on outer walls.
    let nur_fenster = [
        "villen/villa_artdeco+1",
        "villen/villa_artdeco+2",
        "villen/villa_modern+1",
    ];
    assert_eq!(ohne, nur_fenster, "storeys without a wall for a picture");
}

/// Every piece goes in although the storage is full, nothing becomes money; reading it again
/// leaves all of it there.
#[test]
fn a_full_storage_takes_the_whole_house() {
    use super::super::moebel_lager::{MAX_ANZAHL, MAX_POSTEN};
    let mut alt = alter_stand();
    let mut voll = vec![json!({"teil": "stuhl_holz", "farbe": "standard", "anzahl": MAX_ANZAHL})];
    for i in 1..MAX_POSTEN {
        voll.push(json!({"teil": "stuhl_billig", "farbe": format!("#{i:06x}"), "anzahl": 1}));
    }
    alt["lager"]["anna"] = json!(voll);
    alt["eintraege"][schluessel(HAUS)]["wand"] = json!("wand_spilunke");
    alt["eintraege"][schluessel(HAUS)]["waende"] = json!([]);
    let vorher = MAX_ANZAHL + MAX_POSTEN as i64 - 1;
    let w = lesen(&alt);
    assert_eq!(stueckzahl(&w, "anna"), vorher + menge(&alt) as i64);
    let u = &w.umstellung[&schluessel(HAUS)];
    assert_eq!(
        (u.moebel, u.geld),
        (menge(&alt), 0),
        "no money for furniture"
    );
    let noch = lesen(&json!(w));
    assert_eq!(noch, w);
}

/// Rooms and furniture in the model do not open a house: without a place on the list it keeps its
/// plan and everything in it, on loading and after being furnished.
#[test]
fn a_house_that_is_not_on_the_list_keeps_plan_and_furniture() {
    assert!(haeuser().contains_key(ZU) && !FREIGEGEBEN.contains(&ZU));
    let adresse = format!("{ZU}@10,20#0.3");
    assert_eq!(anzahl(&adresse), 0);
    assert!(typ_von(&adresse).is_none() && ebenen(&adresse).is_empty());
    let mut alt = alter_stand();
    let mut stand = alt["eintraege"][schluessel(HAUS)].clone();
    let typ = format!("wohnung:{adresse}~8.0x12.0");
    stand["typ"] = json!(typ);
    alt["eintraege"] = json!({ schluessel(&adresse): stand });
    let w = lesen(&alt);
    let da = &w.eintraege[&schluessel(&adresse)];
    assert_eq!(da.typ, typ);
    assert_eq!(da.moebel.len(), 4);
    assert_eq!((da.waende.len(), da.wand.as_str()), (1, "wand_edel"));
    assert_eq!(stueckzahl(&w, "anna"), 1, "nothing new in the storage");
    assert!(w.umstellung.is_empty());
    assert_eq!(lesen(&json!(w)), w);
    let leben = json!({"eigentum": [{"adresse": adresse, "stand": "leer"}]});
    let erlaubt = wohnung_raum::einrichtbar(&leben, &adresse).unwrap();
    assert_eq!(erlaubt, format!("wohnung:{adresse}"), "the generated plan");
    assert!(wohnung_raum::einrichtbar(&leben, &format!("{adresse}+1")).is_err());
}

/// The owner's own furniture still finds a place: on every storey one large piece to lie or sit
/// on goes in beside the furniture of the house.
#[test]
fn a_bed_or_a_large_sofa_fits_on_every_storey() {
    let gross = [
        "bett_doppel_solide",
        "bett_einzel",
        "sofa_3sitzer_grau",
        "sofa_solide",
    ];
    let mut fehlt = Vec::new();
    for modell in FREIGEGEBEN {
        let etagen = haeuser()[modell].len();
        for n in 0..etagen {
            let adresse = format!("{modell}@1,2#0.{etagen}+{n}");
            let typ = typ_von(&adresse).unwrap();
            let r = raum(&typ).unwrap();
            let passt = |teil: &str| {
                (0..60 * 60 * 2).any(|i| {
                    let x = r.breite * (f64::from(i / 2 % 60) / 59.0 - 0.5);
                    let z = r.tiefe * (f64::from(i / 120) / 59.0 - 0.5);
                    let a = json!({"art": "setzen", "teil": teil, "x": x, "z": z, "rot": i % 2});
                    let mut w = Wohnungen::default();
                    anwenden(&mut w, &schluessel(&adresse), &typ, &a, 1_000_000).is_ok()
                })
            };
            if !gross.iter().any(|t| passt(t)) {
                fehlt.push(typ);
            }
        }
    }
    assert!(fehlt.is_empty(), "{fehlt:?}");
}
