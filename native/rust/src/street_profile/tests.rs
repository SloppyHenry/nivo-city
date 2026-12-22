use super::field::Field;
use super::line::{self, LineSpec, length};
use super::network::{self, NetLine};
use super::split;

const CELL: f32 = 8.0;
const N: usize = 100;

/// Grid of 100×100 cells from (0, 0) with height `f(x, z)` at the cell centers.
fn grid(f: impl Fn(f32, f32) -> f32) -> Vec<f32> {
    let mut h = Vec::with_capacity(N * N);
    for iz in 0..N {
        for ix in 0..N {
            h.push(f((ix as f32 + 0.5) * CELL, (iz as f32 + 0.5) * CELL));
        }
    }
    h
}

fn field(h: &[f32]) -> Field<'_> {
    Field {
        heights: h,
        cols: N,
        rows: N,
        origin: [0.0, 0.0],
        cell: CELL,
        water: None,
    }
}

/// Steep mountain (up to ≈ 95 % grade) around (400, 400).
fn mountain(x: f32, z: f32) -> f32 {
    let r = ((x - 400.0).powi(2) + (z - 400.0).powi(2)).sqrt();
    (60.0 - r * 0.95).max(0.0)
}

fn max_grade(pts: &[[f32; 3]]) -> f32 {
    pts.windows(2)
        .map(|w| {
            let run = ((w[1][0] - w[0][0]).powi(2) + (w[1][2] - w[0][2]).powi(2)).sqrt();
            if run > 1e-6 {
                (w[1][1] - w[0][1]).abs() / run
            } else {
                0.0
            }
        })
        .fold(0.0, f32::max)
}

fn spec<'a>(pts: &'a [[f32; 2]], ya: f32, yb: f32) -> LineSpec<'a> {
    LineSpec {
        pts,
        ya,
        yb,
        limit: 0.06,
        flat_a: 0.0,
        flat_b: 0.0,
        round: 16.0,
    }
}

#[test]
fn profile_keeps_limit_over_mountain() {
    let h = grid(mountain);
    let pts = [[200.0, 400.0], [400.0, 400.0], [600.0, 400.0]];
    let out = line::profile(&field(&h), &spec(&pts, 0.0, 0.0));
    assert!(max_grade(&out) <= 0.06 + 1e-4, "grade {}", max_grade(&out));
    let top = out.iter().map(|p| p[1]).fold(0.0, f32::max);
    assert!(top > 3.0, "street rises with the mountain ({top})");
    assert!(top < 30.0, "street cuts through the summit ({top})");
}

#[test]
fn profile_ends_are_fixed() {
    let h = grid(mountain);
    let pts = [[250.0, 380.0], [520.0, 420.0]];
    let out = line::profile(&field(&h), &spec(&pts, 2.5, 7.0));
    assert!((out[0][1] - 2.5).abs() < 1e-4);
    assert!((out[out.len() - 1][1] - 7.0).abs() < 1e-4);
    assert_eq!([out[0][0], out[0][2]], pts[0], "first vertex unchanged");
}

#[test]
fn profile_keeps_all_vertices_and_thins_samples() {
    let h = grid(|_, _| 0.0);
    let pts = [[0.0, 0.0], [100.0, 0.0], [100.0, 300.0]];
    let out = line::profile(&field(&h), &spec(&pts, 0.0, 0.0));
    assert_eq!(out.len(), 3, "flat line: only the vertices");
}

#[test]
fn rounding_softens_crest() {
    // Sharp ridge at x = 400: the unrounded profile would kink from +6 % to −6 %.
    let h = grid(|x, _| (40.0 - (x - 400.0).abs() * 0.5).max(0.0));
    let pts = [[200.0, 400.0], [600.0, 400.0]];
    let f = field(&h);
    let n = (length(&pts) / line::STEP).ceil() as usize;
    let du = length(&pts) / n as f32;
    let t: Vec<f32> = (0..=n)
        .map(|i| f.target(200.0 + i as f32 * du, 400.0))
        .collect();
    let sharp = line::heights(
        &t,
        du,
        &LineSpec {
            round: 0.0,
            ..spec(&pts, 0.0, 0.0)
        },
    );
    let round = line::heights(&t, du, &spec(&pts, 0.0, 0.0));
    let kink = |y: &[f32]| {
        y.windows(3)
            .map(|w| ((w[2] - w[1]) - (w[1] - w[0])).abs() / du)
            .fold(0.0, f32::max)
    };
    assert!(
        kink(&round) < kink(&sharp) * 0.3,
        "{} vs {}",
        kink(&round),
        kink(&sharp)
    );
    assert!(max_grade_1d(&round, du) <= 0.06 + 1e-4);
}

fn max_grade_1d(y: &[f32], du: f32) -> f32 {
    y.windows(2)
        .map(|w| (w[1] - w[0]).abs() / du)
        .fold(0.0, f32::max)
}

fn net_line(a: [f32; 2], b: [f32; 2]) -> NetLine {
    NetLine {
        pts: vec![[a[0], 0.0, a[1]], [b[0], 0.0, b[1]]],
        fixed: false,
        separate: false,
        nodes: [-1, -1],
        limit: 0.08,
        half: 6.0,
        round: 12.0,
    }
}

#[test]
fn network_keeps_limits_on_mountain() {
    let h = grid(mountain);
    let c = [400.0, 400.0];
    let mut lines = Vec::new();
    for (dx, dz) in [(1.0, 0.0), (-1.0, 0.0), (0.0, 1.0), (0.0, -1.0)] {
        lines.push(net_line(c, [400.0 + dx * 120.0, 400.0 + dz * 120.0]));
    }
    lines.push(net_line([520.0, 400.0], [400.0, 520.0]));
    let out = network::solve(&field(&h), &lines);
    for l in &out {
        assert!(max_grade(l) <= 0.08 + 1e-4, "grade {}", max_grade(l));
    }
}

#[test]
fn junction_has_one_height_and_flat_arms() {
    let h = grid(mountain);
    let c = [430.0, 400.0];
    let lines = vec![
        net_line(c, [430.0, 300.0]),
        net_line(c, [530.0, 400.0]),
        net_line(c, [330.0, 400.0]),
    ];
    let out = network::solve(&field(&h), &lines);
    let y0 = out[0][0][1];
    for l in &out {
        assert!((l[0][1] - y0).abs() < 1e-5, "one height per node");
        // Within the plateau (half 6 m + 4 m) the arm stays at the node height.
        let near = line_y_at(l, 9.0);
        assert!((near - y0).abs() < 0.02, "flat arm: {near} vs {y0}");
    }
}

fn line_y_at(l: &[[f32; 3]], s: f32) -> f32 {
    let mut acc = 0.0;
    for w in l.windows(2) {
        let d = ((w[1][0] - w[0][0]).powi(2) + (w[1][2] - w[0][2]).powi(2)).sqrt();
        if acc + d >= s {
            return w[0][1] + (w[1][1] - w[0][1]) * (s - acc) / d;
        }
        acc += d;
    }
    l[l.len() - 1][1]
}

#[test]
fn fixed_line_stays_and_pins_its_node() {
    let h = grid(mountain);
    let mut bridge = net_line([300.0, 400.0], [350.0, 400.0]);
    bridge.fixed = true;
    bridge.pts = vec![[300.0, 9.0, 400.0], [350.0, 9.5, 400.0]];
    bridge.nodes = [1, 2];
    let mut next = net_line([350.0, 400.0], [450.0, 400.0]);
    next.nodes = [2, 3];
    let lines = vec![bridge, next];
    let out = network::solve(&field(&h), &lines);
    assert_eq!(out[0], lines[0].pts, "stored profile unchanged");
    assert!(
        (out[1][0][1] - 9.5).abs() < 1e-5,
        "neighbor starts at the stored node"
    );
}

#[test]
fn impossible_grade_keeps_ends() {
    let h = grid(|_, _| 0.0);
    let pts = [[0.0, 0.0], [100.0, 0.0]];
    let out = line::profile(&field(&h), &spec(&pts, 0.0, 20.0));
    assert!((out[0][1] - 0.0).abs() < 1e-5);
    assert!((out[out.len() - 1][1] - 20.0).abs() < 1e-5);
    assert!(max_grade(&out) > 0.06, "caller sees the violation");
}

fn solve_cut(f: &Field, lines: &[NetLine]) -> Vec<Vec<[f32; 3]>> {
    let (pieces, ranges) = split::cut(f, lines);
    split::join(&network::solve(f, &pieces), &ranges)
}

#[test]
fn crossing_without_node_gets_one_height() {
    let h = grid(mountain);
    let lines = vec![
        net_line([300.0, 380.0], [500.0, 380.0]),
        net_line([420.0, 280.0], [420.0, 480.0]),
    ];
    let out = solve_cut(&field(&h), &lines);
    let ya = line_y_at(&out[0], 120.0);
    let yb = line_y_at(&out[1], 100.0);
    assert!(
        (ya - yb).abs() < 0.02,
        "one height at the crossing: {ya} vs {yb}"
    );
    assert_eq!(
        out[0].first().map(|p| p[0]),
        Some(300.0),
        "line joined again"
    );
    for l in &out {
        assert!(max_grade(l) <= 0.08 + 1e-4);
    }
}

#[test]
fn t_junction_on_line_inside() {
    let h = grid(mountain);
    let lines = vec![
        net_line([300.0, 400.0], [500.0, 400.0]),
        net_line([420.0, 400.0], [420.0, 250.0]),
    ];
    let out = solve_cut(&field(&h), &lines);
    let through = line_y_at(&out[0], 120.0);
    assert!(
        (out[1][0][1] - through).abs() < 0.02,
        "arm meets the through street"
    );
}

#[test]
fn stored_line_crossing_stays_separate() {
    let h = grid(mountain);
    let mut bridge = net_line([300.0, 380.0], [500.0, 380.0]);
    bridge.fixed = true;
    bridge.pts = vec![[300.0, 40.0, 380.0], [500.0, 40.0, 380.0]];
    let lines = vec![bridge, net_line([420.0, 280.0], [420.0, 480.0])];
    let out = solve_cut(&field(&h), &lines);
    assert_eq!(out[0], lines[0].pts, "bridge unchanged");
    assert!(line_y_at(&out[1], 100.0) < 39.0, "road passes below");
}

#[test]
fn forced_bridge_crossing_is_no_junction() {
    let h = grid(mountain);
    let mut bridge = net_line([300.0, 380.0], [500.0, 380.0]);
    bridge.separate = true;
    let lines = vec![bridge, net_line([420.0, 280.0], [420.0, 480.0])];
    let (pieces, ranges) = split::cut(&field(&h), &lines);
    assert_eq!(pieces.len(), 2, "no cut at the crossing");
    assert_eq!(ranges[0].len(), 1);
    let out = solve_cut(&field(&h), &lines);
    assert_eq!(out.len(), 2);
}

/// A tunnel under a junction or street end leaves the streets above on the ground, also
/// where the tunnel itself has a node; streets sharing a map node still meet.
#[test]
fn tunnel_below_a_node_does_not_pull_it_down() {
    let h = grid(|_, _| 0.0);
    let deep = |a: f32, b: f32, nodes| {
        let mut t = net_line([a, 400.0], [b, 400.0]);
        t.fixed = true;
        t.pts = vec![[a, -10.0, 400.0], [b, -10.0, 400.0]];
        t.nodes = nodes;
        t
    };
    let arm = |z: f32, id| {
        let mut l = net_line([400.0, 400.0], [400.0, z]);
        l.nodes = [5, id];
        l
    };
    for tunnel in [
        vec![deep(300.0, 500.0, [1, 2])],
        vec![deep(300.0, 400.0, [1, 3]), deep(400.0, 500.0, [3, 2])],
    ] {
        let n = tunnel.len();
        let mut lines = tunnel;
        lines.push(arm(300.0, 6));
        lines.push(arm(500.0, 7));
        let out = solve_cut(&field(&h), &lines);
        for l in &out[n..] {
            assert!(l.iter().all(|p| p[1].abs() < 0.01), "stays up: {l:?}");
        }
    }
    let mut joined = net_line([500.0, 400.0], [700.0, 400.0]);
    joined.nodes = [2, 8];
    let out = solve_cut(&field(&h), &[deep(300.0, 500.0, [1, 2]), joined]);
    assert!((out[1][0][1] + 10.0).abs() < 1e-4, "same node: one height");
}
