use super::{V, cores};

/// Closed box as triangle corners; `skip` leaves out one side (0 -x, 1 +x, 2 -y, 3 +y, 4 -z, 5 +z).
fn shell(low: V, high: V, skip: Option<usize>) -> Vec<V> {
    let mut out = Vec::new();
    for side in 0..6 {
        if skip == Some(side) {
            continue;
        }
        let k = side / 2;
        let (a, b) = ((k + 1) % 3, (k + 2) % 3);
        let at = |i: bool, j: bool| {
            let mut p = low;
            p[k] = if side % 2 == 1 { high[k] } else { low[k] };
            p[a] = if i { high[a] } else { low[a] };
            p[b] = if j { high[b] } else { low[b] };
            p
        };
        let q = [
            at(false, false),
            at(true, false),
            at(true, true),
            at(false, true),
        ];
        out.extend([q[0], q[1], q[2], q[0], q[2], q[3]]);
    }
    out
}

fn within(b: &[V; 2], low: V, high: V) -> bool {
    (0..3).all(|k| b[0][k] >= low[k] - 0.001 && b[1][k] <= high[k] + 0.001)
}

#[test]
fn box_lies_inside_the_walls() {
    let (low, high) = ([-6.0, 0.0, -5.0], [6.0, 12.0, 5.0]);
    let got = cores(&[shell(low, high, None)], 3);
    assert_eq!(got.len(), 1);
    assert!(within(&got[0], [-5.7, 0.0, -4.7], [5.7, 11.7, 4.7]));
    let size = [0, 1, 2].map(|k| got[0][1][k] - got[0][0][k]);
    assert!(
        size[0] >= 8.0 && size[1] >= 9.0 && size[2] >= 6.0,
        "{size:?}"
    );
}

#[test]
fn ground_closes_the_bottom() {
    let open = shell([-6.0, 0.0, -5.0], [6.0, 12.0, 5.0], Some(2));
    assert_eq!(cores(&[open], 3).len(), 1);
}

#[test]
fn open_wall_has_no_core() {
    let open = shell([-6.0, 0.0, -5.0], [6.0, 12.0, 5.0], Some(1));
    assert!(cores(&[open], 3).is_empty());
}

#[test]
fn every_shell_counts() {
    let (low, high) = ([-6.0, 0.0, -5.0], [6.0, 12.0, 5.0]);
    let small = shell([-6.0, 0.0, -5.0], [0.0, 6.0, 5.0], None);
    let got = cores(&[shell(low, high, None), small], 3);
    assert_eq!(got.len(), 1);
    assert!(within(&got[0], [-6.0, 0.0, -5.0], [0.0, 6.0, 5.0]));
    let open = shell(low, high, Some(4));
    assert!(cores(&[shell(low, high, None), open], 3).is_empty());
}

#[test]
fn tower_on_a_base_gets_two_boxes() {
    let mut s = shell([-20.0, 0.0, -20.0], [20.0, 8.0, 20.0], None);
    s.extend(shell([-6.0, 8.0, -6.0], [6.0, 60.0, 6.0], Some(2)));
    let got = cores(&[s], 4);
    assert!(!got.is_empty());
    for b in &got {
        let base = within(b, [-20.0, 0.0, -20.0], [20.0, 8.0, 20.0]);
        let tower = within(b, [-6.0, 0.0, -6.0], [6.0, 60.0, 6.0]);
        assert!(base || tower, "{b:?}");
    }
}

#[test]
fn passage_through_a_house_stays_open() {
    // Two wings with a bridge above the passage (x -3..3, up to y 5).
    let mut s = shell([-15.0, 0.0, -5.0], [-3.0, 15.0, 5.0], None);
    s.extend(shell([3.0, 0.0, -5.0], [15.0, 15.0, 5.0], None));
    s.extend(shell([-3.0, 5.0, -5.0], [3.0, 15.0, 5.0], None));
    let got = cores(&[s], 4);
    assert_eq!(got.len(), 2);
    assert!(got.iter().all(|b| b[1][0] <= -3.0 || b[0][0] >= 3.0));
}

#[test]
fn nothing_without_triangles() {
    assert!(cores(&[], 3).is_empty());
    assert!(cores(&[Vec::new()], 3).is_empty());
}
