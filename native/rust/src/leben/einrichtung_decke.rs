//! Pieces hung from the ceiling (mounting `"decke"`: lamps, extractor hoods). One rule for
//! all: `Stueck::y` is the fixing point on the visible underside of the ceiling slab
//! ([`RaumSpec::decke`]), the rules set it, never the client; the piece hangs down from
//! there by its height. It does not block the way, so people must fit under it.

use super::einrichtung::{self as e, Stueck, WohnungStand, Wohnungen, half_size};
use super::moebel_katalog::{self as kat, BODEN_Y, MoebelDef, RaumSpec};
use super::{moebel_lager as lager, umbau, wohnung_raum};

/// Mounting of these pieces in the catalog.
pub const DECKE: &str = "decke";
/// Clear height under a hanging piece (m).
const KOPFFREI: f64 = 1.9;
const EPS: f64 = 0.04;

/// Puts a ceiling piece at the height of the ceiling (others stay).
pub fn hoehe(st: &mut Stueck, def: &MoebelDef, spec: RaumSpec) {
    if def.montage == DECKE {
        st.y = spec.decke;
    }
}

/// Lower and upper end of a placed piece.
fn spanne(st: &Stueck, def: &MoebelDef) -> (f64, f64) {
    if def.montage == DECKE {
        (st.y - def.hoehe, st.y)
    } else {
        (st.y, st.y + def.hoehe)
    }
}

/// Checks a piece against everything on another layer: who hangs must leave headroom and
/// touches neither furniture nor wall pieces nor other lamps, and nothing is put into it.
pub fn pruefen(
    st: &Stueck,
    def: &MoebelDef,
    spec: RaumSpec,
    alle: &[Stueck],
    ignore_uid: Option<&str>,
) -> Result<(), &'static str> {
    let haengt = def.montage == DECKE;
    let (unten, oben) = spanne(st, def);
    if haengt && unten < BODEN_Y + KOPFFREI - EPS {
        return Err("Hängt zu tief für diesen Raum");
    }
    let (hx, hz) = half_size(def, st.rot);
    if haengt && st.z + hz > spec.decke_bis + EPS {
        return Err("Dort ist keine Decke");
    }
    for o in alle.iter().filter(|o| ignore_uid != Some(o.uid.as_str())) {
        let Some(odef) = kat::moebel_by_id(&o.teil) else {
            continue;
        };
        if !haengt && odef.montage != DECKE {
            continue;
        }
        let (ohx, ohz) = half_size(odef, o.rot);
        let (ounten, ooben) = spanne(o, odef);
        if (st.x - o.x).abs() < hx + ohx - EPS
            && (st.z - o.z).abs() < hz + ohz - EPS
            && unten < ooben - EPS
            && ounten < oben - EPS
        {
            return Err(match (haengt, odef.montage == DECKE) {
                (true, true) => "Dort hängt schon etwas",
                (true, false) => "Darunter steht etwas zu Hohes",
                _ => "Dort hängt etwas von der Decke",
            });
        }
    }
    Ok(())
}

/// Hangs up the ceiling pieces of stored homes that are not at the ceiling (lamps used to
/// stand on the floor): above their spot, else at the nearest free one, else into the storage.
pub fn aufhaengen(w: &mut Wohnungen) {
    for (schluessel, stand) in &mut w.eintraege {
        let runter = umhaengen(stand);
        for m in &runter {
            let l = w
                .lager
                .entry(wohnung_raum::spieler_von(schluessel).to_string());
            lager::einlagern_vom_umzug(l.or_default(), &m.teil, &m.farbe, 1);
        }
    }
}

fn umhaengen(stand: &mut WohnungStand) -> Vec<Stueck> {
    let haengt = |m: &Stueck| kat::moebel_by_id(&m.teil).filter(|d| d.montage == DECKE);
    if !stand.moebel.iter().any(|m| haengt(m).is_some()) {
        return Vec::new();
    }
    let spec = kat::raum(&stand.typ);
    let falsch = |m: &Stueck| haengt(m).is_some() && (m.y - spec.decke).abs() > 0.005;
    let (lose, fest): (Vec<_>, Vec<_>) = std::mem::take(&mut stand.moebel)
        .into_iter()
        .partition(falsch);
    stand.moebel = fest;
    if lose.is_empty() {
        return lose;
    }
    let sperren = wohnung_raum::sperren(&stand.typ);
    let mut runter = Vec::new();
    for m in lose {
        let Some(def) = haengt(&m) else {
            continue;
        };
        let platz = umbau::ringe().find_map(|(dx, dz)| {
            let mut neu = m.clone();
            neu.x = ((m.x + dx) * 100.0).round() / 100.0;
            neu.z = ((m.z + dz) * 100.0).round() / 100.0;
            neu.auf = String::new();
            hoehe(&mut neu, def, spec);
            let passt = !e::in_wand(&sperren, &neu)
                && e::pruefen(&neu, def, spec, &stand.moebel, None).is_ok();
            passt.then_some(neu)
        });
        match platz {
            Some(neu) => stand.moebel.push(neu),
            None => runter.push(m),
        }
    }
    stand.rev += 1;
    runter
}

#[cfg(test)]
#[path = "einrichtung_decke_tests.rs"]
mod tests;
