use super::config::{Config, Motif};
use super::depth::{Side, Tri};
use super::letters::Letters;
use super::plan::{House, Item, Model, Pictures, plan};
use super::shops::BLANK;
use super::spots::{Kind, STRIDE, Spot, find};

/// Triangles of a box from `lo` to `hi`.
fn block(lo: [f32; 3], hi: [f32; 3], energy: f32) -> Vec<Tri> {
    let c = |i: usize| {
        [
            if i & 1 == 0 { lo[0] } else { hi[0] },
            if i & 2 == 0 { lo[1] } else { hi[1] },
            if i & 4 == 0 { lo[2] } else { hi[2] },
        ]
    };
    const FACES: [[usize; 4]; 6] = [
        [0, 1, 3, 2],
        [4, 5, 7, 6],
        [0, 1, 5, 4],
        [2, 3, 7, 6],
        [0, 2, 6, 4],
        [1, 3, 7, 5],
    ];
    FACES
        .iter()
        .flat_map(|f| [[f[0], f[1], f[2]], [f[0], f[2], f[3]]])
        .map(|t| Tri {
            p: t.map(c),
            energy,
        })
        .collect()
}

fn tower() -> Vec<Tri> {
    let mut t = block([-6.0, 0.0, -5.0], [6.0, 20.0, 5.0], 0.0);
    t.extend(block([-3.0, 20.0, -2.0], [3.0, 32.0, 2.0], 0.0));
    t
}

fn kinds(spots: &[Spot], kind: Kind) -> Vec<&Spot> {
    spots.iter().filter(|s| s.kind == kind).collect()
}

#[test]
fn a_stepped_tower_has_an_edge_on_every_side_of_both_roofs() {
    let (spots, lit) = find(&tower());
    assert_eq!(lit, 0.0);
    for side in [Side::Front, Side::Back, Side::Left, Side::Right] {
        for (y, out) in [(20.0, [5.0, 6.0]), (32.0, [2.0, 3.0])] {
            let depth = if matches!(side, Side::Front | Side::Back) {
                out[0]
            } else {
                out[1]
            };
            let hit = kinds(&spots, Kind::Edge)
                .into_iter()
                .any(|s| s.side == side && (s.y[0] - y).abs() < 0.3 && (s.out - depth).abs() < 0.1);
            assert!(hit, "{side:?} at {y}");
        }
    }
    assert!(!kinds(&spots, Kind::Corner).is_empty());
    assert_eq!(kinds(&spots, Kind::Blade).len(), 2);
}

#[test]
fn a_gable_gets_no_ring() {
    let (a, b, c) = ([-5.0, 0.0, -4.0], [5.0, 0.0, -4.0], [5.0, 6.0, -4.0]);
    let d = [-5.0, 6.0, -4.0];
    let (r0, r1) = ([-5.0, 10.0, 0.0], [5.0, 10.0, 0.0]);
    let tri = |p| Tri { p, energy: 0.0 };
    let house = [
        tri([a, b, c]),
        tri([a, c, d]),
        tri([d, c, r1]),
        tri([d, r1, r0]),
    ];
    let (spots, _) = find(&house);
    assert!(
        kinds(&spots, Kind::Edge)
            .iter()
            .all(|s| s.side != Side::Front)
    );
}

#[test]
fn signs_keep_clear_of_windows_and_own_neon() {
    let mut t = tower();
    // A shop front with a lit window and a neon strip in the middle of the free wall.
    t.extend(block([-6.0, 0.0, -5.1], [0.0, 6.0, -5.0], 0.8));
    t.extend(block([1.0, 2.8, -5.1], [2.0, 5.4, -5.0], 3.0));
    let (spots, lit) = find(&t);
    assert!(lit > 2.0);
    for s in kinds(&spots, Kind::Band) {
        assert!(s.u[0] >= 1.9, "{s:?}");
    }
}

#[test]
fn spots_survive_the_flat_list() {
    let (spots, _) = find(&tower());
    for s in &spots {
        let row = s.write();
        assert_eq!(row.len(), STRIDE);
        let back = Spot::read(&row).unwrap();
        assert_eq!((back.kind, back.side, back.u), (s.kind, s.side, s.u));
    }
}

fn city(houses: &[House], amount: f32) -> super::plan::Plan {
    town(["shop/a", "church/b"], houses, amount)
}

fn town(keys: [&str; 2], houses: &[House], amount: f32) -> super::plan::Plan {
    let cfg: Config = serde_json::from_str(&format!(
        r#"{{"colors": ["cyan", "violet"],
        "levels": {{"full": {{"edge": 1, "rings": 2.0, "corner": 1, "strip": 1, "blade": 1, "band": 1,
            "board": 1, "roof": 1}}}},
        "houses": {{"": "full", "church": "none"}},
        "quarters": {{"": {{"factor": {amount}, "colors": ["violet", "cyan"]}}}}}}"#
    ))
    .unwrap();
    let read = |text: &str| -> Vec<Motif> { serde_json::from_str(text).unwrap() };
    let pictures = Pictures {
        motifs: read(include_str!(
            "../../../../resources/config/city_neon_signs.json"
        )),
        letters: serde_json::from_str::<Letters>(include_str!(
            "../../../../resources/config/neon_letters.json"
        ))
        .unwrap(),
        english: false,
    };
    let (spots, lit) = find(&tower());
    let models = keys.map(|key| Model {
        key: key.into(),
        spots: spots.clone(),
        lit,
        foot: [-6.0, 6.0, -5.0, 5.0],
    });
    plan(&cfg, &pictures, &models, houses)
}

fn house(model: usize, x: f32, z: f32) -> House {
    House {
        model,
        at: [x, 0.0, z],
        axes: [[1.0, 0.0, 0.0], [0.0, 1.0, 0.0], [0.0, 0.0, 1.0]],
        area: String::new(),
    }
}

#[test]
fn a_house_keeps_its_neon_when_others_come() {
    let alone = city(&[house(0, 0.0, 0.0)], 1.0);
    let both = city(&[house(0, 0.0, 0.0), house(0, 200.0, 0.0)], 1.0);
    assert!(alone.tubes.len() >= 8);
    assert_eq!(alone.signs.len(), 3, "two on the walls and a billboard");
    for (a, b) in alone.signs.iter().zip(&both.signs) {
        assert_eq!((a.at, a.color, a.motif), (b.at, b.color, b.motif));
    }
}

#[test]
fn churches_and_dark_quarters_stay_without() {
    let p = city(&[house(1, 0.0, 0.0)], 1.0);
    assert!(p.tubes.is_empty() && p.signs.is_empty() && p.pools.is_empty());
    assert!(city(&[house(0, 0.0, 0.0)], 0.0).tubes.is_empty());
}

#[test]
fn signs_read_from_outside() {
    for s in city(&[house(0, 0.0, 0.0)], 1.0).signs {
        // x cross y points along z for every panel: never mirrored.
        let n = [
            s.x[1] * s.y[2] - s.x[2] * s.y[1],
            s.x[2] * s.y[0] - s.x[0] * s.y[2],
            s.x[0] * s.y[1] - s.x[1] * s.y[0],
        ];
        assert!(n[0] * s.z[0] + n[1] * s.z[1] + n[2] * s.z[2] > 0.0);
    }
}

#[test]
fn a_hall_says_what_it_is_with_letters_on_the_panel() {
    let motifs: Vec<Motif> = serde_json::from_str(include_str!(
        "../../../../resources/config/city_neon_signs.json"
    ))
    .unwrap();
    let blank = motifs.iter().position(|m| m.name == BLANK).unwrap();
    let p = town(
        ["stadtbauten/lagerhalle", "church/b"],
        &(0..12)
            .map(|i| house(0, i as f32 * 60.0, 0.0))
            .collect::<Vec<_>>(),
        1.0,
    );
    let panels: Vec<&Item> = p.signs.iter().filter(|s| s.motif == blank).collect();
    assert!(panels.len() > 6, "only {}", panels.len());
    assert!(!p.letters.is_empty());
    for l in &p.letters {
        // Every letter lies on a face of a panel and inside its outline.
        let on = panels.iter().any(|s| {
            let part = |axis: [f32; 3]| {
                let d: f32 = (0..3).map(|k| (l.at[k] - s.at[k]) * axis[k]).sum();
                d.abs() / axis.iter().map(|c| c * c).sum::<f32>()
            };
            part(s.x) < 0.5 && part(s.y) < 0.5 && (0.5..1.0).contains(&part(s.z))
        });
        assert!(on, "letter at {:?}", l.at);
    }
}

#[test]
fn neutral_houses_get_pictures_only() {
    let p = city(&[house(0, 0.0, 0.0)], 1.0);
    assert!(p.letters.is_empty() && p.signs.len() == 3);
}
