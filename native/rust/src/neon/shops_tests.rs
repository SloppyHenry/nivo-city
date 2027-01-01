use super::config::Motif;
use super::depth::{Side, Tri};
use super::letters::Letters;
use super::plan::Frame;
use super::shops::{Hanger, Shop, Signs};
use super::sign_place::{before_far, room};
use super::spots::{Kind, Spot};

fn letters() -> Letters {
    serde_json::from_str(include_str!(
        "../../../../resources/config/neon_letters.json"
    ))
    .unwrap()
}

fn motifs() -> Vec<Motif> {
    serde_json::from_str(include_str!(
        "../../../../resources/config/city_neon_signs.json"
    ))
    .unwrap()
}

const FOOT: [f32; 4] = [-5.0, 5.0, -5.5, 5.5];

/// Signs of a house 10 m wide whose front looks to −z.
fn hang(id: &str, changes: &str, lettering: bool) -> Signs {
    hang_at(id, changes, lettering, None)
}

fn hang_at(id: &str, changes: &str, lettering: bool, door: Option<f32>) -> Signs {
    let blade = Spot {
        kind: Kind::Blade,
        side: Side::Front,
        u: [3.6, 4.6],
        y: [4.0, 11.0],
        out: 5.5,
    };
    let shop = Shop {
        id,
        changes,
        frame: Frame {
            at: [0.0; 3],
            axes: [[1.0, 0.0, 0.0], [0.0, 1.0, 0.0], [0.0, 0.0, 1.0]],
        },
        lettering: lettering.then_some([-1.5, 1.4, 2.6, 3.5, 5.7]),
        spots: vec![blade],
        foot: FOOT,
        door,
    };
    let mut out = Signs::default();
    Hanger {
        motifs: &motifs(),
        letters: &letters(),
        english: false,
    }
    .hang(&shop, &mut out);
    out
}

const BUCH: &str = "altstadt/haus_buch@4,-8";

#[test]
fn the_sign_hangs_above_the_shop_door() {
    let middle = |s: &Signs| s.boards[0].0.at[0];
    let own = middle(&hang(BUCH, "", true));
    let left = middle(&hang_at(BUCH, "", true, Some(-4.0)));
    assert!(left < own - 0.3, "stays at {left}, own place {own}");
    // A board made for the shop door keeps its place.
    let below = middle(&hang_at(BUCH, "", true, Some(-1.0)));
    assert!((below - own).abs() < 0.01);
}

#[test]
fn both_signs_hang_and_can_be_switched_off_one_by_one() {
    let both = hang(BUCH, "", true);
    // Panel and picture above the door, the upright picture alone.
    assert_eq!(both.boards.len(), 3);
    assert!(!both.letters.is_empty());
    let front = hang(BUCH, r#"{"seitlich": {"an": false}}"#, true);
    assert_eq!(front.boards.len(), 2);
    let side = hang(BUCH, r#"{"vorne": {"an": false}}"#, true);
    assert_eq!((side.boards.len(), side.letters.len()), (1, 0));
    assert_eq!(side.lamps.len(), 1);
    let none = r#"{"vorne": {"an": false}, "seitlich": {"an": false}}"#;
    let none = hang(BUCH, none, true);
    assert!(none.boards.is_empty() && none.pools.is_empty() && none.lamps.is_empty());
}

#[test]
fn homes_and_special_buildings_get_none() {
    for id in ["haeuser/stadthaus_wohnen@0,0", "wahrzeichen/rathaus@0,0"] {
        let changes = r#"{"vorne": {"an": true, "text": "Bar"}}"#;
        assert!(hang(id, changes, true).boards.is_empty(), "{id}");
    }
}

#[test]
fn the_longest_text_stays_on_the_facade() {
    let text = "W".repeat(24);
    let changes = format!(r#"{{"vorne": {{"text": "{text}"}}, "seitlich": {{"an": false}}}}"#);
    for lettering in [true, false] {
        let s = hang(BUCH, &changes, lettering);
        assert_eq!(s.letters.len(), 24);
        for l in &s.letters {
            let half = l.x[0].abs() * 0.5;
            assert!(l.at[0] - half > FOOT[0] && l.at[0] + half < FOOT[1]);
            assert!(l.at[2] < FOOT[2], "letters stand in front of the wall");
        }
    }
}

/// Picture and name share the sign above the door: neither covers the other nor leaves the panel.
#[test]
fn the_picture_of_every_business_stands_clear_of_its_name() {
    let along = |v: [f32; 3]| v[0];
    for (id, g) in crate::hausart::geschaefte() {
        if g.vorne.is_empty() {
            continue;
        }
        let changes = format!(r#"{{"geschaeft": "{id}", "seitlich": {{"an": false}}}}"#);
        let s = hang(BUCH, &changes, true);
        assert_eq!(s.boards.len(), 2, "{id}: panel and picture");
        let span = |at: f32, wide: f32| [at - wide.abs() * 0.5, at + wide.abs() * 0.5];
        let [panel, picture] = [0, 1].map(|i| {
            let b = &s.boards[i].0;
            span(along(b.at), along(b.x))
        });
        assert!(
            picture[0] >= panel[0] && picture[1] <= panel[1],
            "{id}: picture"
        );
        assert!(!s.letters.is_empty(), "{id}: no name");
        for l in &s.letters {
            let l = span(along(l.at), along(l.x));
            assert!(l[0] >= panel[0] && l[1] <= panel[1], "{id}: name");
            assert!(l[1] <= picture[0] || l[0] >= picture[1], "{id}: covered");
        }
    }
}

#[test]
fn letters_read_from_outside_from_left_to_right() {
    let s = hang(BUCH, r#"{"seitlich": {"an": false}}"#, true);
    // Seen from the street (from −z) the right-hand side is −x.
    assert!(s.letters.windows(2).all(|w| w[0].at[0] > w[1].at[0]));
    for l in &s.letters {
        assert!(l.x[0] < 0.0 && l.z[2] < 0.0);
    }
}

#[test]
fn own_text_on_the_upright_sign_reads_from_both_sides() {
    let s = hang(
        BUCH,
        r#"{"vorne": {"an": false}, "seitlich": {"text": "Bücher"}}"#,
        true,
    );
    assert_eq!(s.letters.len(), 12);
    let (a, b): (Vec<_>, Vec<_>) = s.letters.iter().partition(|l| l.z[0] > 0.0);
    assert_eq!((a.len(), b.len()), (6, 6));
    for (one, other) in a.iter().zip(&b) {
        assert!((one.at[2] - other.at[2]).abs() < 1e-4 && one.at[1] == other.at[1]);
    }
    for w in a.windows(2) {
        assert!(w[0].at[1] > w[1].at[1], "from top to bottom");
    }
}

#[test]
fn the_upright_sign_keeps_clear_of_the_one_above_the_door() {
    let s = hang(
        BUCH,
        r#"{"vorne": {"text": "Buchhandlung am Markt 12"}}"#,
        true,
    );
    let top = s.boards[0].0.at[1] + s.boards[0].0.y[1] * 0.5;
    let blade = &s.boards[2].0;
    assert!(blade.at[1] - blade.y[1] * 0.5 >= top);
}

#[test]
fn every_letter_of_every_name_is_in_the_atlas() {
    let l = letters();
    for g in crate::hausart::geschaefte().values() {
        for t in g
            .namen
            .iter()
            .flat_map(|n| [&n.de, &n.en])
            .chain([&g.de, &g.en])
        {
            assert!(t.chars().all(|c| l.glyphs.contains_key(&c)), "{t}");
        }
    }
}

/// Rectangle facing the street, `out` m in front of the origin.
fn wall(u: [f32; 2], y: [f32; 2], out: f32) -> [Tri; 2] {
    let p = |a: usize, b: usize| [u[a], y[b], -out];
    [[p(0, 0), p(1, 0), p(1, 1)], [p(0, 0), p(1, 1), p(0, 1)]].map(|p| Tri { p, energy: 0.0 })
}

#[test]
fn the_sign_above_the_door_keeps_clear_of_ledges() {
    let letters = Some([-1.0, 1.0, 3.0, 3.9, 5.2]);
    let house = |ledge: f32| -> Vec<Tri> {
        wall([-4.0, 4.0], [0.0, 9.0], 5.0)
            .into_iter()
            .chain(wall([2.0, 3.0], [3.0, 4.0], ledge))
            .collect()
    };
    let free = room(&house(5.0), letters, &[]).unwrap();
    assert_eq!((free.u, free.out), ([-4.0, 4.0], 5.2));
    let shallow = room(&house(5.6), letters, &[]).unwrap();
    assert_eq!(
        (shallow.u[0], shallow.out),
        (-4.0, 5.2),
        "room enough beside it"
    );
    assert!(shallow.u[1] <= 2.0);
    let narrow = Some([1.0, 1.8, 3.0, 3.9, 5.2]);
    let both: Vec<Tri> = (house(5.6).into_iter())
        .chain(wall([-1.0, 0.0], [3.0, 4.0], 7.0))
        .collect();
    let forward = room(&both, narrow, &[]).unwrap();
    assert!(
        (forward.out - 5.6).abs() < 1e-3,
        "in front of the shallow ledge"
    );
    assert!(forward.u[0] >= 0.0 && forward.u[1] >= 3.9);
}

#[test]
fn the_sign_above_the_door_stays_in_front_of_the_far_stage() {
    let near = wall([-4.0, 4.0], [0.0, 9.0], 5.0);
    let door = room(&near, Some([-1.0, 1.0, 3.0, 3.9, 5.1]), &[]).unwrap();
    let out = |far: f32| before_far(door, &wall([-4.0, 4.0], [0.0, 9.0], far)).out;
    assert_eq!((out(4.8), out(9.0)), (5.1, 5.1));
    assert!((out(5.5) - 5.5).abs() < 1e-3);
}

#[test]
fn a_low_kiosk_carries_the_sign_at_its_upper_edge() {
    let door = room(&wall([-1.75, 1.75], [0.0, 2.75], 2.1), None, &[]).unwrap();
    assert!((door.out - 2.1).abs() < 1e-3 && (door.y[1] - 2.75).abs() < 1e-3);
}

#[test]
fn a_tree_far_in_front_does_not_pull_the_sign_off_the_wall() {
    let garden: Vec<Tri> = (wall([-4.0, 4.0], [0.0, 9.0], 5.0).into_iter())
        .chain(wall([0.0, 0.75], [0.0, 5.0], 12.0))
        .collect();
    let door = room(&garden, Some([-1.0, 1.0, 3.0, 3.9, 5.2]), &[]).unwrap();
    assert!((door.out - 5.2).abs() < 1e-3);
}
