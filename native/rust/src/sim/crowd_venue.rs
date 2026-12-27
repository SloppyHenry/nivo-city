//! Venues of the night: which models are bars and clubs (by the words in their names, so new
//! houses of these kinds work at once), when they are open, where people stand in front of
//! them, and the queue at a club.

use super::crowd::Crowd;
use super::crowd_places::{Kind, Place, Places};
use super::crowd_visits::{Phase, Stage, Visit};
use super::nightlife;

/// Model groups whose names may contain such words without being a house.
const NO_VENUES: [&str; 5] = [
    "dachbausatz",
    "innen",
    "fahrzeuge",
    "menschen",
    "strassenkehren",
];
const CLUBS: [&str; 5] = ["club", "disco", "disko", "party", "livemusik"];
const BARS: [&str; 8] = [
    "kneipe",
    "shisha",
    "lounge",
    "karaoke",
    "taverne",
    "brauhaus",
    "biergarten",
    "irish_pub",
];

/// Groups in front of a venue stand this far (m) beside the door; the second one of a club
/// further on, since the queue takes the other side.
const BESIDE: f32 = 2.7;
const FURTHER: f32 = 6.4;
/// ... and this far (m) out from the facade.
const OUT: f32 = 0.9;
/// Queue at a club: beside the door, gap between people and distance from the facade (m).
const LINE_FROM: f32 = 1.2;
const LINE_GAP: f32 = 0.8;
const LINE_OUT: f32 = 0.35;
/// People in it at most, and how much longer than at a counter each waits at the front.
pub const LINE_MAX: usize = 6;
pub const DOORMAN: f32 = 2.0;

/// Kind of the venue `model` ("group/name" or just the name), if it is one.
pub fn classify(model: &str) -> Option<Kind> {
    let (group, name) = model.rsplit_once('/').unwrap_or(("", model));
    if NO_VENUES.contains(&group) {
        return None;
    }
    let has = |words: &[&str]| words.iter().any(|w| name.contains(w));
    let word = |w: &str| name.split('_').any(|part| part == w);
    if has(&CLUBS) {
        Some(Kind::Club)
    } else if has(&BARS) || word("pub") || name.split('_').any(|part| part.ends_with("bar")) {
        Some(Kind::Bar)
    } else {
        None
    }
}

/// A place of the night life (inside or in front).
pub fn is_venue(k: Kind) -> bool {
    matches!(k, Kind::Bar | Kind::Club | Kind::PubDoor)
}

/// How busy a venue of `kind` is at `hours` (0..1); `None` for other places.
/// Bars and clubs never close (at least 0.5 at every hour, up to 1.0 at night);
/// outdoor door crowds (`PubDoor`) stay quiet by day.
pub fn busy(kind: Kind, hours: f32) -> Option<f32> {
    // Counted from noon on, so the night is one stretch.
    let h = (hours - 12.0).rem_euclid(24.0);
    let steps: &[(f32, f32)] = match kind {
        Kind::Bar => &[
            (0.0, 0.5),
            (5.0, 0.6),
            (7.0, 0.8),
            (9.0, 1.0),
            (14.0, 0.65),
            (17.0, 0.5),
        ],
        Kind::PubDoor => &[
            (0.0, 0.0),
            (6.0, 0.3),
            (7.0, 0.6),
            (9.0, 1.0),
            (14.0, 0.5),
            (17.0, 0.0),
        ],
        Kind::Club => &[
            (0.0, 0.5),
            (10.0, 0.8),
            (11.0, 1.0),
            (16.0, 0.65),
            (17.5, 0.5),
        ],
        _ => return None,
    };
    steps.iter().rev().find(|s| h >= s.0).map(|s| s.1)
}

/// Outdoor club queue activity: quiet by day so street crowds stay calm.
fn door_club_busy(hours: f32) -> f32 {
    let h = (hours - 12.0).rem_euclid(24.0);
    if h >= 17.5 {
        return 0.0;
    }
    [(0.0, 0.0), (10.0, 0.6), (11.0, 1.0), (16.0, 0.4)]
        .iter()
        .rev()
        .find(|s| h >= s.0)
        .map_or(0.0, |s| s.1)
}

/// People wanted in the open per group spot and per club queue at the busiest hour.
const AT_DOOR: f32 = 2.5;
const IN_LINE: f32 = 3.0;
/// Most people the night life adds within the budget radius (the city centre).
const MOST_OUT: f32 = 30.0;
/// How much more likely than an ordinary sidewalk node somebody appears at a venue.
const APPEAR: f32 = 8.0;

/// People place `k` wants in front of it right now (none in the rain).
pub fn guests(p: &Places, k: usize) -> f32 {
    let kind = p.list[k].kind;
    let (most, factor) = match kind {
        Kind::PubDoor => (AT_DOOR, busy(Kind::PubDoor, p.hours).unwrap_or(0.0)),
        Kind::Club => (IN_LINE, door_club_busy(p.hours)),
        _ => return 0.0,
    };
    most * factor * (1.0 - p.rain).max(0.0)
}

/// People the night life within `radius` of `at` adds to the budget there.
pub fn budget(p: &Places, at: [f32; 2], radius: f32) -> f32 {
    p.near(at, radius)
        .map(|k| guests(p, k))
        .sum::<f32>()
        .min(MOST_OUT)
}

/// Extra weight per sidewalk node for people to appear at: next to a venue that still has
/// room in front.
pub fn appear_weights(p: &Places, nodes: usize) -> Vec<f32> {
    let mut out = vec![0.0; nodes];
    for k in 0..p.list.len() {
        let missing = guests(p, k) - p.list[k].users as f32;
        if missing > 0.0
            && let Some(w) = out.get_mut(p.list[k].node as usize)
        {
            *w += APPEAR * missing;
        }
    }
    out
}

/// The times of day (h) at which [`busy`] changes, as the number passed since noon.
pub fn stage_of_night(hours: f32) -> usize {
    let h = (hours - 12.0).rem_euclid(24.0);
    [5.0, 6.0, 7.0, 9.0, 10.0, 11.0, 14.0, 16.0, 17.0, 17.5]
        .iter()
        .filter(|&&t| h >= t)
        .count()
}

/// The spots in front of `venue` (model `model`) where groups stand and talk; houses with
/// points of use of their own ([`nightlife`]) have their guests outside there.
pub fn doors(model: &str, venue: &Place) -> Vec<Place> {
    if nightlife::house(model).is_some() {
        return Vec::new();
    }
    let (f, s) = (venue.face, [venue.face[1], -venue.face[0]]);
    let along = match venue.kind {
        Kind::Club => [-BESIDE, -FURTHER],
        _ => [-BESIDE, BESIDE],
    };
    let door = |a: f32| Place {
        kind: Kind::PubDoor,
        spot: [
            venue.spot[0] + s[0] * a - f[0] * OUT,
            venue.spot[1] + s[1] * a - f[1] * OUT,
        ],
        face: f,
        users: 0,
        node: venue.node,
        line: Vec::new(),
        hang: 0,
        queue: Vec::new(),
    };
    along.map(door).into()
}

/// Spot `j` in the queue at club `p`: between the ropes, else along the facade.
pub fn line_spot(p: &Place, j: usize) -> [f32; 2] {
    if let Some(&spot) = p.queue.get(j) {
        return spot;
    }
    let (f, s) = (p.face, [p.face[1], -p.face[0]]);
    let a = LINE_FROM + j as f32 * LINE_GAP;
    [
        p.spot[0] + s[0] * a - f[0] * LINE_OUT,
        p.spot[1] + s[1] * a - f[1] * LINE_OUT,
    ]
}

/// Let in at the front of the queue: through the door and inside.
pub fn let_in(v: &mut Visit, p: &mut Place) {
    p.line.retain(|&j| j != v.me);
    v.stage = Stage::Plain;
    v.phase = Phase::Go;
}

/// Person `i` has been at the club `k` for a while already (put there out of sight): in the
/// queue at its end, or inside.
pub fn already_there(c: &mut Crowd, i: usize, k: usize, waits: bool) {
    let p = &mut c.places.list[k];
    let Some(v) = c.walkers[i].visit.as_mut() else {
        return;
    };
    let at = match p.line.iter().position(|&j| j == i) {
        Some(j) if waits => line_spot(p, j),
        _ => {
            let_in(v, p);
            v.spot
        }
    };
    v.phase = Phase::Stay;
    c.walkers[i].pos = at;
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn venues_are_found_by_their_words() {
        for bar in [
            "altstadt/haus_bar",
            "vergnuegen/cocktailbar",
            "nachtleben/kneipe_schmal",
            "nachtleben/strandbar",
            "nachtleben/shisha_lounge",
            "nachtleben/pub_gross",
        ] {
            assert_eq!(classify(bar), Some(Kind::Bar), "{bar}");
        }
        for club in [
            "vergnuegen/nachtclub",
            "kulturmeile/jazzclub",
            "nachtleben/disco",
            "nachtleben/partyschiff",
        ] {
            assert_eq!(classify(club), Some(Kind::Club), "{club}");
        }
        for other in [
            "dachbausatz/neonfahne_bar",
            "innen/barhocker",
            "aemter/republik",
            "haeuser/barbier",
            "haeuser/stadthaus_laden",
        ] {
            assert_eq!(classify(other), None, "{other}");
        }
    }

    #[test]
    fn quiet_by_day_busy_at_night() {
        for h in 0..24 {
            assert!(busy(Kind::Bar, h as f32).unwrap() >= 0.5, "Bar {h} h");
            assert!(busy(Kind::Club, h as f32).unwrap() >= 0.5, "Club {h} h");
        }
        for h in 6..17 {
            assert_eq!(busy(Kind::PubDoor, h as f32), Some(0.0), "{h} h");
        }
        assert_eq!(busy(Kind::Bar, 23.0), Some(1.0));
        assert_eq!(busy(Kind::Club, 2.0), Some(1.0));
        assert!(busy(Kind::PubDoor, 19.5) < busy(Kind::PubDoor, 22.0));
        assert_eq!(busy(Kind::Shop, 23.0), None);
    }

    /// At night a venue wants people in front of it, by day and in the rain it does not.
    #[test]
    fn venues_add_to_the_budget_at_night() {
        let c = super::super::crowd_testcity::city(20, 23.5, 4);
        let club = c.places.list.iter().find(|p| p.kind == Kind::Club).unwrap();
        let (at, node) = (club.spot, club.node as usize);
        let mut p = c.places;
        assert!(budget(&p, at, 60.0) >= 5.0);
        assert!(appear_weights(&p, c.graph.nodes.len())[node] > 0.0);
        p.rain = 1.0;
        assert_eq!(budget(&p, at, 60.0), 0.0);
        p.rain = 0.0;
        p.set_hours(12.0, &c.graph);
        assert_eq!(budget(&p, at, 60.0), 0.0);
        assert!(
            appear_weights(&p, c.graph.nodes.len())
                .iter()
                .all(|&w| w == 0.0)
        );
    }

    /// Whenever a venue gets busier or quieter, the stage changes too (the pull of the
    /// sidewalks is computed anew then).
    #[test]
    fn stages_cover_every_change() {
        let at = |m: i32| m as f32 / 60.0;
        for m in 1..24 * 60 {
            for k in [Kind::Bar, Kind::Club, Kind::PubDoor] {
                if busy(k, at(m)) != busy(k, at(m - 1)) {
                    assert_ne!(
                        stage_of_night(at(m)),
                        stage_of_night(at(m - 1)),
                        "{k:?} {m}"
                    );
                }
            }
        }
    }
}
