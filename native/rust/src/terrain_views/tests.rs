use super::contours::{labels, segments};
use super::flow::{self, DIRS};
use super::grid::{Grid, Rect, diff_rect};
use super::raster::{Frame, fill};
use super::slope::{grade, stage, stages};

fn g(h: &[f32], cols: i32, rows: i32, cell: f32) -> Grid<'_> {
    Grid {
        h,
        cols,
        rows,
        cell,
    }
}

/// Ramp rising `per_cell` m per cell along x.
fn ramp(cols: i32, rows: i32, per_cell: f32) -> Vec<f32> {
    (0..rows * cols)
        .map(|i| (i % cols) as f32 * per_cell)
        .collect()
}

#[test]
fn contour_on_ramp_is_straight_line_at_known_x() {
    // Heights 0, 2, 4, …: the 5 m line lies halfway between cells 2 (4 m) and 3 (6 m).
    let h = ramp(6, 4, 2.0);
    let s = segments(&g(&h, 6, 4, 8.0), 5.0);
    assert_eq!(s.len(), 3);
    for seg in &s {
        assert!((seg[0] - 2.5).abs() < 1e-5 && (seg[2] - 2.5).abs() < 1e-5);
        assert!((seg[3] - seg[1]).abs() == 1.0);
    }
}

#[test]
fn contour_closed_around_peak_and_none_on_flat() {
    let mut h = vec![0.0f32; 25];
    h[12] = 10.0;
    let s = segments(&g(&h, 5, 5, 8.0), 5.0);
    assert_eq!(s.len(), 4, "diamond around the peak");
    let flat = vec![3.0f32; 25];
    assert!(segments(&g(&flat, 5, 5, 8.0), 5.0).is_empty());
}

#[test]
fn contour_saddle_gives_two_segments() {
    let h = [10.0, 0.0, 0.0, 10.0];
    let s = segments(&g(&h, 2, 2, 8.0), 5.0);
    assert_eq!(s.len(), 2);
}

#[test]
fn labels_only_on_strong_lines() {
    // 0 … 58 m along x: strong lines at 25 and 50 m.
    let h = ramp(30, 30, 2.0);
    let ls = labels(
        &g(&h, 30, 30, 8.0),
        Rect {
            x0: 0,
            z0: 0,
            x1: 30,
            z1: 30,
        },
        25.0,
        30,
    );
    let mut levels: Vec<f32> = ls.iter().map(|l| l[2]).collect();
    levels.sort_by(f32::total_cmp);
    assert_eq!(levels, vec![25.0, 50.0]);
    assert!((ls.iter().find(|l| l[2] == 25.0).unwrap()[0] - 12.5).abs() < 1e-4);
}

#[test]
fn slope_stages_of_known_grades() {
    // 0.4 m per 8 m cell = 5 %, 2.4 m = 30 %.
    for (rise, want) in [(0.0, 0u8), (0.4, 1), (1.2, 1), (2.4, 2), (6.0, 3)] {
        let h = ramp(5, 5, rise);
        let grid = g(&h, 5, 5, 8.0);
        assert!((grade(&grid, 2, 2) - rise / 8.0).abs() < 1e-5);
        let st = stages(
            &grid,
            Rect {
                x0: 0,
                z0: 0,
                x1: 5,
                z1: 5,
            },
            &[0.04, 0.2, 0.5],
        );
        assert_eq!(st.len(), 25);
        assert!(st.iter().all(|&s| s == want), "rise {rise}: {st:?}");
    }
    assert_eq!(stage(0.2, &[0.04, 0.2, 0.5]), 2);
}

#[test]
fn flow_runs_downhill_and_gathers() {
    // Ramp rising along x: everything flows to -x; the edge column gathers its row.
    let h = ramp(8, 5, 1.0);
    let grid = g(&h, 8, 5, 8.0);
    let f = flow::run(&grid, &[]);
    let i = grid.idx(4, 2);
    assert_eq!(DIRS[f.dir[i] as usize - 1].0, -1);
    assert_eq!(f.acc[grid.idx(1, 2)], 6.0);
    assert!(f.depth.iter().all(|&d| d.abs() < 1e-6));
}

#[test]
fn flow_fills_pit_and_reports_depth() {
    // Bowl 10 m high with a 4 m deep pit in the middle: depth 4, water leaves over the rim.
    let mut h = vec![10.0f32; 49];
    h[24] = 6.0;
    let grid = g(&h, 7, 7, 8.0);
    let f = flow::run(&grid, &[]);
    assert!((f.depth[24] - 4.0).abs() < 1e-4);
    assert!(f.dir[24] != 0, "pit drains after filling");
    let total: f32 = (0..49).filter(|&i| f.dir[i] == 0).map(|i| f.acc[i]).sum();
    assert_eq!(total, 49.0, "every cell reaches an outlet");
}

#[test]
fn flow_ends_in_water() {
    let h = ramp(6, 3, 1.0);
    let mut wet = vec![0u8; 18];
    wet[7] = 1;
    let f = flow::run(&g(&h, 6, 3, 8.0), &wet);
    assert_eq!(f.dir[7], 0);
    assert_eq!(f.dir[8], 5, "next cell flows west into the water");
}

#[test]
fn polygon_fill_and_diff() {
    let f = Frame {
        cols: 4,
        rows: 4,
        ox: 0.0,
        oz: 0.0,
        cell: 10.0,
    };
    let sq = vec![(0.0, 0.0), (20.0, 0.0), (20.0, 20.0), (0.0, 20.0)];
    let r = fill(&f, &[sq], &[7]);
    assert_eq!(r.iter().filter(|&&v| v == 7).count(), 4);
    assert_eq!(r[0], 7);
    assert_eq!(r[2], -1);
    let a = vec![0.0f32; 16];
    let mut b = a.clone();
    b[5] = 1.0;
    b[10] = 1.0;
    assert_eq!(
        diff_rect(&a, &b, 4),
        Some(Rect {
            x0: 1,
            z0: 1,
            x1: 3,
            z1: 3
        })
    );
    assert_eq!(diff_rect(&a, &a, 4), None);
}
