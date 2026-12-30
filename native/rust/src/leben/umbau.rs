//! Converts stored furnishings after the rooms grew (December 2026, `interior/masse.rs`).
//!
//! Every room is stretched at one line per axis: what stands before the line keeps its
//! distance to the near wall, what stands behind it to the far one. Distances only grow, so
//! nothing that fitted before overlaps now, and pieces and own walls at a wall stay there.
//! The line runs where it splits the fewest pieces, so groups stay together. In bought
//! flats every room is stretched on its own; a piece that then stands in a wall or a
//! built-in unit moves to the nearest free spot or into the owner's storage.

use super::einrichtung::{self as e, AbrissBox, Stueck, WandSegment, WohnungStand, Wohnungen};
use super::einrichtung_vorlage::Vorlage;
use super::moebel_katalog as kat;
use super::moebel_lager as lager;
use super::umbau_raeume::{self as raeume, Raum};

/// Sizes a furnishing was stored for: 1 = before, 2 = now.
pub const STAND_MASSE: u64 = 2;
/// The sizes a new furnishing of room model `typ` belongs to.
pub fn masse_fuer(typ: &str) -> u64 {
    if super::hausraeume::ist(typ) {
        super::hausraeume::STAND_MASSE
    } else {
        STAND_MASSE
    }
}

/// Pieces closer than this belong together (kitchen row), like a split piece (m).
const NACHBARN: f64 = 0.15;
/// Search for a free spot: step and reach (m).
const SCHRITT: f64 = 0.2;
const REICHWEITE: f64 = 4.0;

/// Stretch along one axis from `alt` to `neu` at `linie` (old coordinate).
#[derive(Clone, Copy, Debug)]
struct Achse {
    alt: [f64; 2],
    neu: [f64; 2],
    linie: f64,
}

impl Achse {
    fn neu(&self, v: f64) -> f64 {
        let out = if v <= self.linie {
            self.neu[0] + (v - self.alt[0])
        } else {
            self.neu[1] - (self.alt[1] - v)
        };
        (out * 100.0).round() / 100.0
    }
}

/// Line within `von` that splits the fewest `spannen`, then leaves the widest gap.
fn linie(von: [f64; 2], spannen: &[[f64; 2]]) -> f64 {
    let mitte = (von[0] + von[1]) * 0.5;
    let mut rand: Vec<f64> = spannen.iter().flatten().copied().collect();
    rand.retain(|v| *v > von[0] && *v < von[1]);
    rand.extend(von);
    rand.sort_by(f64::total_cmp);
    let mut beste = (usize::MAX, 0.0, mitte);
    for p in rand.windows(2) {
        let c = (p[0] + p[1]) * 0.5;
        let luft = p[1] - p[0];
        let geteilt = spannen
            .iter()
            .filter(|s| s[0] < c - 0.01 && s[1] > c + 0.01)
            .count()
            + usize::from(luft < NACHBARN);
        if geteilt < beste.0 || (geteilt == beste.0 && luft > beste.1) {
            beste = (geteilt, luft, c);
        }
    }
    beste.2
}

/// One room with its two stretches.
struct Umzug {
    raum: Raum,
    x: Achse,
    z: Achse,
}

impl Umzug {
    fn neu(raum: Raum, moebel: &[Stueck]) -> Umzug {
        let mut spannen = [Vec::new(), Vec::new()];
        for m in moebel.iter().filter(|m| raum.abstand(m.x, m.z) <= 0.0) {
            let Some(def) = kat::moebel_by_id(&m.teil) else {
                continue;
            };
            let (hx, hz) = e::half_size(def, m.rot);
            spannen[0].push([m.x - hx, m.x + hx]);
            spannen[1].push([m.z - hz, m.z + hz]);
        }
        let achse = |i: usize| Achse {
            alt: [raum.alt[i], raum.alt[i + 2]],
            neu: [raum.neu[i], raum.neu[i + 2]],
            linie: linie(raum.linien[i], &spannen[i]),
        };
        Umzug {
            x: achse(0),
            z: achse(1),
            raum,
        }
    }
}

/// The stretch of the room nearest to an old point.
fn bei(alle: &[Umzug], x: f64, z: f64) -> &Umzug {
    alle.iter()
        .min_by(|a, b| a.raum.abstand(x, z).total_cmp(&b.raum.abstand(x, z)))
        .expect("at least one room")
}

fn verschieben(alle: &[Umzug], moebel: &mut [Stueck]) {
    let alt = moebel.to_vec();
    let von = |uid: &str| alt.iter().find(|m| m.uid == uid);
    for m in moebel.iter_mut() {
        // Small pieces go where their carrier goes.
        let mut traeger = &m.clone();
        for _ in 0..4 {
            match von(&traeger.auf) {
                Some(t) if !traeger.auf.is_empty() => traeger = t,
                _ => break,
            }
        }
        let u = bei(alle, traeger.x, traeger.z);
        m.x = ((m.x + u.x.neu(traeger.x) - traeger.x) * 100.0).round() / 100.0;
        m.z = ((m.z + u.z.neu(traeger.z) - traeger.z) * 100.0).round() / 100.0;
    }
}

/// Both ends of a straight line; it stays straight.
fn strecke(alle: &[Umzug], p: [f64; 4]) -> [f64; 4] {
    let [x0, z0, x1, z1] = p;
    let u = bei(alle, (x0 + x1) * 0.5, (z0 + z1) * 0.5);
    [u.x.neu(x0), u.z.neu(z0), u.x.neu(x1), u.z.neu(z1)]
}

fn bauteile(alle: &[Umzug], waende: &mut [WandSegment], abriss: &mut [AbrissBox]) {
    for w in waende.iter_mut() {
        [w.x0, w.z0, w.x1, w.z1] = strecke(alle, [w.x0, w.z0, w.x1, w.z1]);
    }
    super::umbau_tueren::verbreitern(waende);
    for a in abriss {
        [a.x0, a.z0, a.x1, a.z1] = strecke(alle, [a.x0, a.z0, a.x1, a.z1]);
    }
}

fn umzuege(typ: &str, moebel: &[Stueck]) -> Vec<Umzug> {
    raeume::raeume(typ)
        .into_iter()
        .map(|r| Umzug::neu(r, moebel))
        .collect()
}

/// Pieces of a bought flat that stand in a wall or built-in unit now: the nearest free
/// spot, else taken out (returned with what stood on them).
fn ausweichen(stand: &mut WohnungStand) -> Vec<Stueck> {
    if super::wohnung_waende::ist_heim(&stand.typ) {
        return Vec::new();
    }
    let sperren = super::wohnung_raum::sperren(&stand.typ);
    let spec = kat::raum(&stand.typ);
    let mut raus = Vec::new();
    for uid in stand
        .moebel
        .iter()
        .map(|m| m.uid.clone())
        .collect::<Vec<_>>()
    {
        let Some(i) = stand.moebel.iter().position(|m| m.uid == uid) else {
            continue;
        };
        let alt = stand.moebel[i].clone();
        let Some(def) = kat::moebel_by_id(&alt.teil) else {
            continue;
        };
        if !e::in_wand(&sperren, &alt) {
            continue;
        }
        let frei = ringe().find_map(|(dx, dz)| {
            let mut neu = alt.clone();
            neu.x = ((alt.x + dx) * 100.0).round() / 100.0;
            neu.z = ((alt.z + dz) * 100.0).round() / 100.0;
            let passt = !e::in_wand(&sperren, &neu)
                && e::pruefen(&neu, def, spec, &stand.moebel, Some(&uid)).is_ok();
            passt.then_some(neu)
        });
        if let Some(neu) = frei {
            let (dx, dz) = (neu.x - alt.x, neu.z - alt.z);
            stand.moebel[i] = neu;
            for m in stand.moebel.iter_mut().filter(|m| m.auf == uid) {
                m.x += dx;
                m.z += dz;
            }
        } else {
            let (weg, bleibt) = std::mem::take(&mut stand.moebel)
                .into_iter()
                .partition(|m| m.uid == uid || m.auf == uid);
            stand.moebel = bleibt;
            raus.extend::<Vec<Stueck>>(weg);
        }
    }
    raus
}

/// Offsets around a spot, nearest first.
pub(super) fn ringe() -> impl Iterator<Item = (f64, f64)> {
    let n = (REICHWEITE / SCHRITT) as i64;
    let mut alle: Vec<(i64, i64)> = (-n..=n)
        .flat_map(|i| (-n..=n).map(move |k| (i, k)))
        .collect();
    alle.sort_by_key(|(i, k)| i * i + k * k);
    alle.into_iter()
        .map(|(i, k)| (i as f64 * SCHRITT, k as f64 * SCHRITT))
}

/// Brings all furnishings and templates of `w` to the sizes of today; what is up to date
/// stays untouched.
pub fn umrechnen(w: &mut Wohnungen) {
    for (spieler, liste) in &mut w.vorlagen {
        let typ = w.eintraege.get(spieler).map_or("", |s| s.typ.as_str());
        liste
            .iter_mut()
            .filter(|v| v.masse < STAND_MASSE)
            .for_each(|v| vorlage(v, typ));
    }
    for (schluessel, stand) in &mut w.eintraege {
        if stand.masse >= STAND_MASSE {
            continue;
        }
        stand.masse = STAND_MASSE;
        let alle = umzuege(&stand.typ, &stand.moebel);
        if alle.is_empty() {
            continue;
        }
        verschieben(&alle, &mut stand.moebel);
        bauteile(&alle, &mut stand.waende, &mut stand.abriss);
        stand.rev += 1;
        let spieler = super::wohnung_raum::spieler_von(schluessel);
        for m in ausweichen(stand) {
            let l = w.lager.entry(spieler.to_string()).or_default();
            lager::einlagern_vom_umzug(l, &m.teil, &m.farbe, 1);
        }
    }
}

/// A template does not know its room: the owner's home if everything fits in there, else
/// the smallest home that holds it.
fn vorlage(v: &mut Vorlage, typ: &str) {
    v.masse = STAND_MASSE;
    let weit = |f: fn(&Stueck) -> f64| v.moebel.iter().map(|m| f(m).abs()).fold(0.0, f64::max);
    let (hx, hz) = (weit(|m| m.x), weit(|m| m.z));
    let Some(typ) = raeume::heim_fuer(typ, hx, hz) else {
        return;
    };
    let alle = umzuege(typ, &v.moebel);
    verschieben(&alle, &mut v.moebel);
    bauteile(&alle, &mut v.waende, &mut []);
}

#[cfg(test)]
#[path = "umbau_tests.rs"]
mod tests;
