use serde_json::json;

use super::console::{Console, Moment, Reach, STROBE_MS, STROBE_REST_MS, reach};
use super::desk::Desk;
use super::scene::Scene;
use super::slew::Slew;
use super::sound::Sound;

const TITLE: &str = "kevin_macleod_in_ether_vox";
const ALL: Reach = Reach {
    light: true,
    sound: true,
};

fn at(now_ms: i64) -> Moment<'static> {
    Moment {
        now_ms,
        titel: TITLE,
        pos_ms: now_ms,
    }
}

#[test]
fn every_value_is_limited() {
    let mut c = Console::default();
    let wish = json!({"ton": {"laut": 9, "bass": 40, "hoehen": -99, "echo": 3},
        "licht": {"hell": 7, "farbe": 88, "nebel": -2, "bewegung": 50, "rig": 4}});
    c.change(&wish, ALL, &at(1000)).unwrap();
    assert_eq!(
        (c.ton.laut, c.ton.bass, c.ton.hoehen, c.ton.echo),
        (1.0, 6.0, -12.0, 1.0)
    );
    let l = &c.licht;
    assert_eq!(
        (l.hell, l.farbe, l.nebel, l.bewegung, l.rig),
        (Some(1.0), Some(5), Some(0.0), Some(1.5), Some(1.0))
    );
}

#[test]
fn desks_only_do_what_they_are_for() {
    let light = reach("lichtpult");
    assert!(light.light && !light.sound && reach("dj") == ALL);
    assert_eq!(reach("theke"), Reach::default());
    let mut c = Console::default();
    assert!(
        c.change(&json!({"ton": {"bass": 2}}), light, &at(0))
            .is_err()
    );
    for broken in [
        json!({"licht": {"laser": 1}}),
        json!({"licht": {"szene": "feuer"}}),
        json!({"licht": {"anker": {"titel": "", "takt": 0, "fahrt": 9}}}),
        json!({"ton": {"bass": "viel"}}),
    ] {
        assert!(c.change(&broken, ALL, &at(0)).is_err(), "{broken}");
    }
    assert_eq!(c, Console::default());
}

#[test]
fn strobe_ends_by_itself_and_needs_a_pause() {
    let strobe = json!({"licht": {"strobo": true}});
    let mut c = Console::default();
    c.change(&strobe, ALL, &at(10_000)).unwrap();
    assert_eq!(c.light_at(10_001).scene(), Some(Scene::Strobo));
    let end = 10_000 + STROBE_MS;
    assert_eq!(c.light_at(end).scene(), None);
    assert!(c.change(&strobe, ALL, &at(end + 100)).is_err());
    assert!(c.change(&strobe, ALL, &at(end + STROBE_REST_MS)).is_ok());
}

#[test]
fn hammering_the_buttons_stays_below_three_flashes_a_second() {
    let mut c = Console::default();
    let mut taken = 0;
    for ms in (50_000..60_000).step_by(20) {
        let wish = json!({"licht": {"blackout": !c.licht.blackout}});
        taken += usize::from(c.change(&wish, ALL, &at(ms)).is_ok());
    }
    // Two switches make one flash.
    assert!((20..=26).contains(&taken), "{taken}");
}

#[test]
fn a_new_tempo_goes_on_where_the_lamps_are() {
    let mut c = Console::default();
    for (ms, tempo) in [(30_000, 2.0), (42_000, 0.5), (55_000, 1.3)] {
        let beats = super::beat::at(TITLE, ms).beats;
        let before = c.licht.ride(TITLE, beats);
        c.change(&json!({"licht": {"tempo": tempo}}), ALL, &at(ms))
            .unwrap();
        assert!((c.licht.ride(TITLE, beats) - before).abs() < 1e-6);
    }
    // The next track starts afresh.
    assert!((c.licht.ride("other", 10.0) - 13.0).abs() < 1e-3);
}

#[test]
fn presses_are_marked_by_the_beat() {
    let mut c = Console::default();
    let bars = &super::beat::track(TITLE).unwrap().takte;
    for (i, off) in [0, 60, 400].into_iter().enumerate() {
        let ms = bars[4 + i * 3] + off;
        let scene = ["ruhig", "drop", "flaechen"][i];
        c.change(&json!({"licht": {"szene": scene}}), ALL, &at(ms))
            .unwrap();
    }
    let marks: Vec<f32> = c.ereignisse.iter().map(|p| p.wertung).collect();
    assert!(marks[0] > 0.99 && (0.5..0.8).contains(&marks[1]) && marks[2] < 0.5);
    assert!((c.ereignisse[0].takt - 4.0).abs() < 1e-6);
}

#[test]
fn automatic_again_and_saved_state_survives() {
    let mut c = Console::default();
    c.change(
        &json!({"ton": {"hall": 0.5}, "licht": {"szene": "drop"}}),
        ALL,
        &at(9000),
    )
    .unwrap();
    let copy: Console = serde_json::from_str(&serde_json::to_string(&c).unwrap()).unwrap();
    assert_eq!(copy, c);
    c.change(&json!({"auto": true}), ALL, &at(9500)).unwrap();
    assert_eq!((&c.licht, c.ton), (&Desk::default(), Sound::default()));
}

#[test]
fn lamps_follow_the_desk_gradually() {
    let mut s = Slew::new(&Desk::default());
    let dark = Desk::read(r#"{"hell": 0, "rig": 1}"#);
    s.follow(&dark, 0.1);
    assert!(s.bright > 0.85 && s.rig < 0.02);
    for _ in 0..100 {
        s.follow(&dark, 0.1);
    }
    assert_eq!((s.bright, s.rig), (0.0, 1.0));
    assert!((Slew::new(&Desk::default()).haze() - 1.0).abs() < 1e-6);
}
