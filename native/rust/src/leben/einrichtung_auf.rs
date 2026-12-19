//! Small decor, lamps and plants on top of tables, chests and shelves (`Stueck::auf`).
//! The piece stands at the carrier's top height, inside its footprint, moves when the
//! carrier moves and leaves with it.

use super::einrichtung::{Stueck, half_size};
use super::moebel_katalog::{self as kat, MoebelDef};

const EPS: f64 = 0.04;

/// Validates a piece standing on a carrier: may stand on top, carrier exists and carries,
/// footprint inside the top, no overlap with other pieces on the same carrier.
pub fn pruefen_auf(
    st: &Stueck,
    def: &MoebelDef,
    alle: &[Stueck],
    ignore_uid: Option<&str>,
) -> Result<(), &'static str> {
    if !def.aufstellbar {
        return Err("Das kann nicht auf ein Möbel");
    }
    let carrier = alle
        .iter()
        .find(|o| o.uid == st.auf && o.uid != st.uid)
        .ok_or("Darunter steht nichts mehr")?;
    let cdef = kat::moebel_by_id(&carrier.teil).ok_or("Darunter steht nichts mehr")?;
    if cdef.ablage <= 0.0 || !carrier.auf.is_empty() {
        return Err("Darauf kann nichts stehen");
    }
    let (hx, hz) = half_size(def, st.rot);
    let (chx, chz) = half_size(cdef, carrier.rot);
    let inside = st.x - hx >= carrier.x - chx - EPS
        && st.x + hx <= carrier.x + chx + EPS
        && st.z - hz >= carrier.z - chz - EPS
        && st.z + hz <= carrier.z + chz + EPS;
    if !inside {
        return Err("Steht über die Kante");
    }
    for o in alle {
        if o.auf != st.auf || o.uid == st.uid || ignore_uid == Some(o.uid.as_str()) {
            continue;
        }
        let Some(odef) = kat::moebel_by_id(&o.teil) else {
            continue;
        };
        let (ohx, ohz) = half_size(odef, o.rot);
        if (st.x - o.x).abs() < hx + ohx - EPS && (st.z - o.z).abs() < hz + ohz - EPS {
            return Err("Dort steht schon etwas");
        }
    }
    Ok(())
}

/// Height of a piece on a carrier: the carrier's top (unchanged if the carrier is missing).
pub fn hoehe(st: &mut Stueck, alle: &[Stueck]) {
    if st.auf.is_empty() {
        return;
    }
    if let Some(c) = alle.iter().find(|o| o.uid == st.auf)
        && let Some(cdef) = kat::moebel_by_id(&c.teil)
    {
        st.y = round2(c.y + cdef.ablage);
    }
}

/// Moves the riders of `alt` (old carrier) along to `neu`: same offset, turned with it.
pub fn mitnehmen(alle: &mut [Stueck], alt: &Stueck, neu: &Stueck) {
    let turns = (neu.rot - alt.rot).rem_euclid(4);
    let top = kat::moebel_by_id(&neu.teil).map_or(0.0, |d| d.ablage);
    for r in alle.iter_mut().filter(|r| r.auf == neu.uid) {
        let (mut dx, mut dz) = (r.x - alt.x, r.z - alt.z);
        for _ in 0..turns {
            // a quarter turn as the client turns pieces (rotation.y += PI / 2)
            (dx, dz) = (dz, -dx);
        }
        r.x = round2(neu.x + dx);
        r.z = round2(neu.z + dz);
        r.y = round2(neu.y + top);
        r.rot = (r.rot + turns).rem_euclid(4);
    }
}

/// Uids standing on `uid`.
pub fn reiter(alle: &[Stueck], uid: &str) -> Vec<String> {
    alle.iter()
        .filter(|o| o.auf == uid)
        .map(|o| o.uid.clone())
        .collect()
}

fn round2(v: f64) -> f64 {
    (v * 100.0).round() / 100.0
}

#[cfg(test)]
mod tests {
    use serde_json::json;

    use super::super::einrichtung::{self, Wohnungen};
    use super::super::moebel_katalog as kat;

    const TYP: &str = "innen/wohnen/loft";

    fn leer() -> Wohnungen {
        let mut w = Wohnungen::default();
        let st = einrichtung::sicherstellen(&mut w, "a", TYP);
        st.moebel.clear();
        st.waende.clear();
        w
    }

    fn tun(w: &mut Wohnungen, a: serde_json::Value) -> Result<einrichtung::Ergebnis, &'static str> {
        einrichtung::anwenden(w, "a", TYP, &a, 100_000)
    }

    #[test]
    fn catalog_marks_carriers_and_small_pieces() {
        let tisch = kat::moebel_by_id("esstisch_rund").unwrap();
        assert!(tisch.ablage > 0.7 && !tisch.aufstellbar);
        let lampe = kat::moebel_by_id("tischlampe_rund").unwrap();
        assert!(lampe.aufstellbar && lampe.ablage == 0.0);
        assert!(!kat::moebel_by_id("sofa_solide").unwrap().aufstellbar);
        assert_eq!(kat::moebel_by_id("stuhl_holz").unwrap().ablage, 0.0);
    }

    #[test]
    fn lamp_stands_on_table_at_its_top_and_moves_and_leaves_with_it() {
        let mut w = leer();
        tun(
            &mut w,
            json!({"art": "setzen", "teil": "esstisch_rund", "x": 0.0, "z": 1.0}),
        )
        .unwrap();
        let t = w.eintraege["a"].moebel[0].uid.clone();
        let lamp =
            json!({"art": "setzen", "teil": "tischlampe_rund", "x": 0.2, "z": 1.1, "auf": t});
        let r = tun(&mut w, lamp).unwrap();
        let l = r.stand.moebel.last().unwrap().clone();
        assert_eq!(l.auf, t);
        assert!(
            (l.y - (kat::BODEN_Y + 0.75)).abs() < 0.011,
            "on the top, got {}",
            l.y
        );
        // a second lamp on the same spot is refused, a sofa can't go on top
        let again =
            json!({"art": "setzen", "teil": "tischlampe_rund", "x": 0.2, "z": 1.1, "auf": t});
        assert_eq!(tun(&mut w, again).unwrap_err(), "Dort steht schon etwas");
        let sofa = json!({"art": "setzen", "teil": "sofa_solide", "x": 0.0, "z": 1.0, "auf": t});
        assert!(
            tun(&mut w, sofa).is_err(),
            "sofa ignores auf and collides on the floor"
        );
        // moving and turning the table takes the lamp along
        let mv = json!({"art": "bewegen", "uid": t, "x": 1.0, "z": -1.0, "rot": 1});
        let r = tun(&mut w, mv).unwrap();
        let l2 = r.stand.moebel.iter().find(|m| m.uid == l.uid).unwrap();
        assert!(
            (l2.x - 1.1).abs() < 0.011 && (l2.z - -1.2).abs() < 0.011,
            "{l2:?}"
        );
        assert_eq!(l2.rot, 1);
        // selling the table sells the lamp too, both refunded
        let r = tun(&mut w, json!({"art": "entfernen", "uid": t})).unwrap();
        assert!(r.stand.moebel.is_empty());
        assert_eq!(r.erstattung, (110 * 70) / 100 + (110 * 70) / 100);
    }

    #[test]
    fn piece_must_fit_on_top_and_floor_pieces_ignore_riders() {
        let mut w = leer();
        tun(
            &mut w,
            json!({"art": "setzen", "teil": "nachttisch_offen", "x": 0.0, "z": 1.0}),
        )
        .unwrap();
        let t = w.eintraege["a"].moebel[0].uid.clone();
        let edge = json!({"art": "setzen", "teil": "pflanze_ficus", "x": 0.3, "z": 1.0, "auf": t});
        assert_eq!(tun(&mut w, edge).unwrap_err(), "Steht über die Kante");
        let ok = json!({"art": "setzen", "teil": "tischlampe_kerze", "x": 0.0, "z": 1.0, "auf": t});
        tun(&mut w, ok).unwrap();
        let nowhere =
            json!({"art": "setzen", "teil": "tischlampe_kerze", "x": 1.5, "z": 1.0, "auf": "m99"});
        assert_eq!(
            tun(&mut w, nowhere).unwrap_err(),
            "Darunter steht nichts mehr"
        );
    }
}
