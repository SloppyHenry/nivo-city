use super::beat;
use super::desk::Desk;
use super::frame::{self, Frame, pack};
use super::lamp::PALETTE;
use super::rig::{Hall, Kind, Rig};
use super::scene::{self, Scene};
use super::screen::{self, Screen};
use super::space::hit;
use crate::leben::musik::KATALOG;

const CLUBS: [(&str, &str); 2] = [
    (
        "untergrund",
        include_str!("../../../../resources/lichtshow/techno_club.json"),
    ),
    (
        "neon84",
        include_str!("../../../../resources/lichtshow/grossraumdisco.json"),
    ),
];
const JOINTS: &str = r#"{
  "moving_head_beam": {"buegel": 0.13, "kopf": 0.32, "linse": 0.216, "strahl_grad": 4},
  "moving_head_wash": {"buegel": 0.13, "kopf": 0.32, "linse": 0.2, "strahl_grad": 40},
  "laser": {"kopf": 0.18, "linse": 0.143, "strahl_grad": 1},
  "strobo": {"kopf": 0.18, "linse": 0.073, "strahl_grad": 110},
  "discokugel": {}}"#;
const HALL: Hall = Hall {
    min: [-12.5, 0.25, -12.6],
    max: [12.5, 6.5, 10.6],
};
const STEP_MS: i64 = 20;

fn rig(list: &str) -> Rig {
    Rig::read(list, JOINTS, HALL, 7).unwrap()
}

fn at(r: &Rig, desk: &Desk, title: &str, ms: i64, gentle: bool) -> (Scene, Frame) {
    frame::paint(r, &[[1.0; 3]; PALETTE], desk, title, ms, gentle)
}

/// Light of all lamps together.
fn total(f: &Frame) -> f32 {
    let lit = f.lenses.values().chain([&f.cones]);
    lit.flat_map(|l| l.chunks(20).map(|i| i[15])).sum()
}

/// Most flashes (rises by more than `least` from a low) within any second.
fn flashes(light: &[f32], least: f32) -> usize {
    let mut ups = Vec::new();
    let (mut low, mut armed) = (f32::MAX, true);
    let mut high: f32 = 0.0;
    for (i, &v) in light.iter().enumerate() {
        if armed {
            low = low.min(v);
            if v - low > least {
                ups.push(i as i64 * STEP_MS);
                (armed, high) = (false, v);
            }
        } else {
            high = high.max(v);
            if high - v > least {
                (armed, low) = (true, v);
            }
        }
    }
    let within = |&a: &i64| ups.iter().filter(|&&b| b >= a && b < a + 1000).count();
    ups.iter().map(within).max().unwrap_or(0)
}

#[test]
fn every_track_has_bars() {
    for t in &KATALOG.titel {
        let m = beat::track(&t.id).unwrap_or_else(|| panic!("{} is not measured", t.id));
        assert_eq!(m.bars(), m.kraft.len(), "{}", t.id);
        assert!(m.takte.is_sorted() && m.bars() > 8, "{}", t.id);
        assert!(*m.takte.last().unwrap() <= t.dauer_ms + 1000, "{}", t.id);
    }
}

#[test]
fn beats_run_on_evenly() {
    let id = &KATALOG.sender("untergrund").unwrap().titel[0];
    let mut last = beat::at(id, 5000);
    for ms in (5010..60_000).step_by(10) {
        let m = beat::at(id, ms);
        let step = m.beats - last.beats;
        assert!((0.0..0.1).contains(&step), "{ms}: {step}");
        assert!((0.0..4.0).contains(&(m.beats - m.bar as f64 * 4.0)));
        last = m;
    }
    // A track nobody measured still gets a beat.
    assert!(beat::at("unknown", 10_000).beats > 10.0);
}

#[test]
fn never_more_than_three_flashes_a_second() {
    for (station, list) in CLUBS {
        let r = rig(list);
        for id in &KATALOG.sender(station).unwrap().titel {
            let end = KATALOG.titel(id).unwrap().dauer_ms;
            for gentle in [false, true] {
                let run: Vec<f32> = (0..end / STEP_MS)
                    .map(|i| total(&at(&r, &Desk::default(), id, i * STEP_MS, gentle).1))
                    .collect();
                let n = flashes(&run, r.lamps.len() as f32 * 0.05);
                assert!(n <= if gentle { 1 } else { 3 }, "{id} gentle {gentle}: {n}");
            }
        }
    }
}

#[test]
fn strobe_from_the_desk_stays_within_the_limit() {
    let r = rig(CLUBS[0].1);
    let desk = Desk::read(r#"{"strobo": true, "tempo": 99, "bewegung": 1e9}"#);
    assert_eq!((desk.tempo, desk.bewegung), (Some(2.0), Some(1.5)));
    for t in &KATALOG.titel {
        let lens = |i: i64| at(&r, &desk, &t.id, i * STEP_MS, false).1.lenses[&Kind::Strobe][15];
        let run: Vec<f32> = (0..3000).map(lens).collect();
        let n = flashes(&run, 0.2);
        assert!((1..=3).contains(&n), "{}: {n}", t.id);
    }
}

#[test]
fn strobe_is_short_and_scenes_change() {
    for (station, _) in CLUBS {
        let mut seen = std::collections::HashSet::new();
        for id in &KATALOG.sender(station).unwrap().titel {
            let end = KATALOG.titel(id).unwrap().dauer_ms;
            let mut strobe = 0;
            for ms in (0..end).step_by(50) {
                let c = scene::cue(id, 7, &beat::at(id, ms), &Desk::default());
                seen.insert(c.scene);
                strobe = if c.scene == Scene::Strobo {
                    strobe + 50
                } else {
                    0
                };
                assert!(
                    f64::from(strobe) <= scene::STROBE_S * 1000.0 + 400.0,
                    "{id} {ms}"
                );
                assert!(
                    c.since >= 0.0 && c.since <= c.lasts + 1e-6,
                    "{id} {ms} {c:?}"
                );
            }
        }
        assert_eq!(seen.len(), 6, "{station}: {seen:?}");
    }
}

#[test]
fn desk_overrides_and_can_go_dark() {
    let r = rig(CLUBS[0].1);
    let id = &KATALOG.sender("untergrund").unwrap().titel[0];
    let dark = at(&r, &Desk::read(r#"{"blackout": true}"#), id, 40_000, false);
    assert_eq!((dark.0, total(&dark.1)), (Scene::Blackout, 0.0));
    let calm = at(
        &r,
        &Desk::read(r#"{"szene": "ruhig", "farbe": 3}"#),
        id,
        40_000,
        false,
    );
    assert_eq!(calm.0, Scene::Ruhig);
    assert_eq!(Desk::read("broken"), Desk::default());
    assert_eq!(total(&at(&r, &Desk::default(), "", 0, false).1), 0.0);
}

#[test]
fn lamps_hang_and_beams_stay_in_the_room() {
    for (station, list) in CLUBS {
        let r = rig(list);
        assert!(
            r.of(Kind::Beam).all(|l| l.basis[1][1] < -0.99),
            "beams hang"
        );
        assert!(
            r.of(Kind::Laser).all(|l| l.pos[1] > 2.2),
            "lasers above the heads"
        );
        let id = &KATALOG.sender(station).unwrap().titel[1];
        for ms in (0..120_000).step_by(330) {
            let f = at(&r, &Desk::default(), id, ms, false).1;
            assert_eq!(f.lasers.len(), r.of(Kind::Laser).count() * frame::RAYS * 20);
            for i in f.spots.chunks(20) {
                for (k, at) in [i[3], i[7], i[11]].into_iter().enumerate() {
                    assert!(at > HALL.min[k] - 0.1 && at < HALL.max[k] + 0.1, "{at}");
                }
            }
            // y of the beam (second column) never falls onto the guests.
            assert!(
                f.lasers.chunks(20).all(|i| i[5] > -0.8),
                "laser over the heads"
            );
        }
    }
}

#[test]
fn rays_end_at_the_walls_and_fields_pack() {
    let (far, n) = hit(&HALL, [0.0, 2.25, 0.0], [0.0, -1.0, 0.0]);
    assert!((far - 2.0).abs() < 1e-5 && n == [0.0, 1.0, 0.0]);
    let mut fields = [0.0; 12];
    fields[4] = 1.0;
    assert_eq!(pack(&fields), [0.0, 56.0, 0.0, 0.0]);
}

fn wall(title: &str, ms: i64, desk: &Desk) -> Screen {
    screen::at(title, 7, &beat::at(title, ms), ms, desk, false, 4)
}

#[test]
fn led_walls_change_pictures_but_never_blink() {
    let title = "kevin_macleod_in_ether_vox";
    let desk = Desk::default();
    let mut seen = std::collections::BTreeSet::new();
    let mut last = wall(title, 0, &desk);
    for ms in (STEP_MS..180_000).step_by(STEP_MS as usize) {
        let now = wall(title, ms, &desk);
        assert!((now.bright - last.bright).abs() < 0.003, "{ms}");
        assert!((0.79..=1.001).contains(&now.bright));
        if now.picture != last.picture {
            assert_eq!(now.before, last.picture);
            assert!(now.fade < 0.05, "{ms}: cut");
        }
        seen.insert(now.picture);
        last = now;
    }
    assert!(seen.len() >= 3, "{seen:?}");
}

#[test]
fn films_follow_the_beat_and_slow_down_for_fast_tracks() {
    let at = |beats: f64, beat_s: f64, gentle: bool| {
        let m = beat::Moment {
            bar: 0,
            beats,
            beat_s,
        };
        screen::at("a", 7, &m, 0, &Desk::default(), gentle, 8).frame
    };
    assert_eq!(at(0.0, 0.6, false), 0.0);
    assert_eq!(at(1.0, 0.6, false), 8.0);
    assert_eq!(at(4.0, 0.6, false), 0.0);
    assert_eq!(at(1.0, 0.4, false), 4.0);
    assert_eq!(at(1.0, 0.6, true), 4.0);
}

#[test]
fn led_walls_obey_desk_and_silence() {
    let title = "kevin_macleod_in_ether_vox";
    let half = wall(title, 9000, &Desk::read(r#"{"hell": 0.5}"#));
    assert!(half.bright < 0.51);
    assert_eq!(
        wall(title, 9000, &Desk::read(r#"{"blackout": true}"#)).bright,
        0.0
    );
    assert_eq!(wall("", 9000, &Desk::default()).bright, 0.0);
}
