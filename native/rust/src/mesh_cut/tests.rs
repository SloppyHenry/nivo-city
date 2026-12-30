use super::soup::{Corner, Soup, by_rect};

fn at(x: f32, z: f32) -> Corner {
    Corner {
        p: [x, 0.1 * x, z],
        n: [0.0, 1.0, 0.0],
        uv: [x, z],
        c: [1.0; 4],
    }
}

fn ground(size: f32) -> Soup {
    let corners = vec![at(0.0, 0.0), at(size, 0.0), at(0.0, size), at(size, size)];
    Soup {
        corners,
        index: vec![0, 1, 2, 1, 3, 2],
    }
}

fn area(s: &Soup) -> f32 {
    s.triangles()
        .map(|[a, b, c]| {
            let (u, v) = (
                [b.p[0] - a.p[0], b.p[2] - a.p[2]],
                [c.p[0] - a.p[0], c.p[2] - a.p[2]],
            );
            0.5 * (u[0] * v[1] - u[1] * v[0]).abs()
        })
        .sum()
}

/// Opening of `w` × `l` m around (x, z), turned by `h`.
fn hole(x: f32, z: f32, [w, l]: [f32; 2], h: f32) -> [[f32; 2]; 4] {
    [[-1.0, -1.0], [1.0, -1.0], [1.0, 1.0], [-1.0, 1.0]].map(|[a, b]| {
        let (a, b) = (0.5 * a * w, 0.5 * b * l);
        [x + a * h.cos() - b * h.sin(), z + a * h.sin() + b * h.cos()]
    })
}

#[test]
fn an_opening_takes_exactly_its_area() {
    for h in [0.0, 0.4, 1.3, 2.9] {
        let mut s = ground(40.0);
        s.cut(&hole(17.0, 21.0, [2.4, 7.5], h));
        assert!((area(&s) - (1600.0 - 18.0)).abs() < 0.02, "at {h}");
        let mut turned = hole(17.0, 21.0, [2.4, 7.5], h);
        turned.reverse();
        let mut o = ground(40.0);
        o.cut(&turned);
        assert!((area(&o) - 1582.0).abs() < 0.02, "other way round at {h}");
    }
}

#[test]
fn heights_and_textures_stay_on_the_plane() {
    let mut s = ground(40.0);
    s.cut(&hole(12.0, 20.0, [2.4, 7.5], 0.7));
    assert!(s.corners.len() > 4);
    for c in &s.corners {
        assert!((c.p[1] - 0.1 * c.p[0]).abs() < 1e-4);
        assert!((c.uv[0] - c.p[0]).abs() < 1e-4 && (c.uv[1] - c.p[2]).abs() < 1e-4);
    }
}

#[test]
fn what_lies_beside_the_opening_stays_as_it_is() {
    let mut s = ground(40.0);
    let before = s.index.clone();
    assert!(!s.touches(&hole(60.0, 60.0, [2.4, 7.5], 0.3)));
    // The boxes touch, the triangle and the opening do not.
    s.index.truncate(3);
    s.cut(&hole(38.0, 38.0, [2.4, 2.4], 0.0));
    assert_eq!(s.index, before[..3]);
}

/// Front of a curb, 8 cm high and slightly askew, over the border between two cells.
#[test]
fn an_upright_face_is_cut_without_loss() {
    let at = |x: f32, y: f32| Corner {
        p: [x, y, -549.6 + 0.011 * (x - 507.0)],
        uv: [x, y],
        ..Default::default()
    };
    let size = |s: &Soup| -> f32 {
        let one = |[a, b, c]: [Corner; 3]| {
            0.5 * ((b.p[0] - a.p[0]) * (c.p[1] - a.p[1]) - (c.p[0] - a.p[0]) * (b.p[1] - a.p[1]))
        };
        s.triangles().map(one).sum()
    };
    let face = [at(530.5, 7.53), at(507.4, 7.73), at(507.4, 7.65)];
    let whole = Soup {
        corners: face.to_vec(),
        index: vec![0, 1, 2],
    };
    let mut sum = 0.0;
    for r in [
        [480.0, -576.0, 512.0, -544.0],
        [512.0, -576.0, 544.0, -544.0],
    ] {
        let (mut inside, mut outside) = (Soup::default(), Soup::default());
        by_rect(&mut inside, &face, r, true);
        by_rect(&mut outside, &face, r, false);
        assert!(!inside.index.is_empty());
        assert!((size(&inside) + size(&outside) - size(&whole)).abs() < 1e-3);
        for c in &inside.corners {
            assert!(c.p[0] >= r[0] - 1e-3 && c.p[0] <= r[2] + 1e-3);
            assert!((c.uv[0] - c.p[0]).abs() < 1e-3 && (c.uv[1] - c.p[1]).abs() < 1e-4);
        }
        sum += size(&inside);
    }
    // Same sign as well: no part is turned round.
    assert!((sum - size(&whole)).abs() < 1e-3);
}

/// Streets often run right along the border of a cell.
#[test]
fn an_upright_face_on_the_border_belongs_inside() {
    let at = |x: f32, y: f32| Corner {
        p: [x, y, 64.0],
        ..Default::default()
    };
    let face = [at(20.0, 0.0), at(50.0, 0.0), at(20.0, 0.08)];
    let r = [32.0, 64.0, 64.0, 96.0];
    let (mut inside, mut outside) = (Soup::default(), Soup::default());
    by_rect(&mut inside, &face, r, true);
    by_rect(&mut outside, &face, r, false);
    assert!(!inside.index.is_empty() && !outside.index.is_empty());
    assert!(inside.corners.iter().all(|c| c.p[0] >= 32.0));
    assert!(outside.corners.iter().all(|c| c.p[0] <= 32.0));
}
