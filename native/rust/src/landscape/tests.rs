//! Tests of the landscape generator: determinism, rivers falling and ending properly,
//! flat town core, no river under a house.

use super::params::{COUNT, Params};
use super::pipeline::Output;
use super::rivers::End;
use super::run;
use super::town::{HOUSE, ROAD};
use crate::terrain_tools::grid::Field;
use crate::water::river::SEA;

const N: i32 = 200;

fn grid() -> Field {
    Field {
        cols: N,
        rows: N,
        ox: -800.0,
        oz: -800.0,
        cell: 8.0,
        lo: -8.0,
        hi: 300.0,
    }
}

fn params(template: f32, seed: f32) -> Params {
    let mut v = [0.0f32; COUNT];
    v.copy_from_slice(&[
        seed, template, 1.0, 0.5, 0.6, 0.5, 1.0, 0.5, 250.0, 0.0, 1.0, 0.0, 0.0,
    ]);
    Params::from_slice(&v)
}

/// A block of houses with a street around it, a little off the center (in the valley).
fn town(f: &Field) -> Vec<u8> {
    let mut keep = vec![0u8; f.len()];
    for iz in 90..112 {
        for ix in 120..150 {
            let edge = iz == 90 || iz == 111 || ix == 120 || ix == 149;
            keep[f.idx(ix, iz)] = if edge { ROAD } else { HOUSE };
        }
    }
    keep
}

fn cell_of(f: &Field, x: f32, z: f32) -> usize {
    let ix = (((x - f.ox) / f.cell).floor() as i32).clamp(0, f.cols - 1);
    let iz = (((z - f.oz) / f.cell).floor() as i32).clamp(0, f.rows - 1);
    f.idx(ix, iz)
}

#[test]
fn same_seed_same_land_other_seed_other_land() {
    let f = grid();
    let keep = town(&f);
    let (a, wa) = run(&f, &params(1.0, 7.0), &keep);
    let (b, wb) = run(&f, &params(1.0, 7.0), &keep);
    let (c, _) = run(&f, &params(1.0, 8.0), &keep);
    assert_eq!(a, b);
    assert_eq!(wa.rivers.len(), wb.rivers.len());
    for (ra, rb) in wa.rivers.iter().zip(&wb.rivers) {
        assert_eq!(ra.0, rb.0);
    }
    assert_ne!(a, c);
}

fn check_rivers(f: &Field, h: &[f32], out: &Output, keep: &[u8], tag: &str) {
    let lake_cells: std::collections::HashSet<i32> = out
        .lakes
        .iter()
        .flat_map(|l| l.cells.iter().copied())
        .collect();
    for (k, (pts, end)) in out.rivers.iter().enumerate() {
        for w in pts.windows(2) {
            assert!(w[1].level <= w[0].level, "{tag} river {k} rises");
        }
        let last = pts[pts.len() - 1];
        let (lx, lz) = (last.x, last.z);
        let ok = match end {
            End::Edge => {
                let m = f.cell * 2.5;
                lx < f.ox + m
                    || lz < f.oz + m
                    || lx > f.ox + f.cols as f32 * f.cell - m
                    || lz > f.oz + f.rows as f32 * f.cell - m
            }
            End::Sea => f.height_at(h, lx, lz) < SEA + 1.0,
            End::Lake => lake_cells.contains(&(cell_of(f, lx, lz) as i32)),
            End::River => out.rivers.iter().enumerate().any(|(j, (o, _))| {
                j != k
                    && o.iter()
                        .any(|q| (q.x - lx).hypot(q.z - lz) < q.width.max(f.cell * 1.5))
            }),
        };
        assert!(ok, "{tag} river {k} ends badly ({end:?} at {lx},{lz})");
        for p in pts {
            let half = p.width * 0.5;
            for (i, k) in keep.iter().enumerate() {
                if k & HOUSE == 0 {
                    continue;
                }
                let (cx, cz) = f.center((i as i32) % f.cols, (i as i32) / f.cols);
                let d = (cx - p.x).abs().max((cz - p.z).abs());
                assert!(d > half.max(f.cell * 0.5), "{tag} river {k} under a house");
            }
        }
    }
}

#[test]
fn rivers_fall_end_well_and_avoid_houses() {
    let f = grid();
    let keep = town(&f);
    let mut total = 0;
    for t in 0..5 {
        for seed in [3.0, 11.0] {
            let p = params(t as f32, seed);
            let (h, out) = run(&f, &p, &keep);
            check_rivers(&f, &h, &out, &keep, &format!("t{t} s{seed}"));
            total += out.rivers.len();
        }
    }
    assert!(total >= 10, "rivers found: {total}");
}

#[test]
fn town_core_stays_flat() {
    let f = grid();
    let keep = town(&f);
    for t in 0..5 {
        let p = params(t as f32, 5.0);
        let (h, _) = run(&f, &p, &keep);
        let (mut lo, mut hi) = (f32::MAX, f32::MIN);
        for iz in 0..f.rows {
            for ix in 0..f.cols {
                let (x, z) = f.center(ix, iz);
                let i = f.idx(ix, iz);
                if x.hypot(z) < p.city * 0.9 || keep[i] != 0 {
                    lo = lo.min(h[i]);
                    hi = hi.max(h[i]);
                }
            }
        }
        assert!(hi - lo < 0.05, "template {t}: core spans {lo}..{hi}");
        assert!(lo > SEA, "template {t}: core above the sea");
    }
}

#[test]
fn erosion_makes_relief_rougher_and_keeps_mountains() {
    let f = grid();
    let keep = vec![0u8; f.len()];
    let p = params(4.0, 9.0);
    let base = super::pipeline::shape(&f, &p, &keep);
    let (h, _) = run(&f, &p, &keep);
    let max = |v: &[f32]| v.iter().copied().fold(f32::MIN, f32::max);
    assert!(max(&h) > 40.0, "mountains stay: {}", max(&h));
    let changed = h
        .iter()
        .zip(&base)
        .filter(|(a, b)| (*a - *b).abs() > 0.5)
        .count();
    assert!(changed > f.len() / 20, "erosion changed {changed} cells");
}

#[test]
fn kept_streets_keep_their_height() {
    let f = grid();
    let keep = town(&f);
    let current = vec![3.25f32; f.len()];
    let mut p = params(3.0, 4.0);
    p.level = super::town::keep_level(&current, &keep);
    let (h, _) = run(&f, &p, &keep);
    for (v, k) in h.iter().zip(&keep) {
        if *k != 0 {
            assert!((v - 3.25).abs() < 1e-3, "kept cell moved to {v}");
        }
    }
}
