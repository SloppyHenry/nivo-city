//! How building feels, in figures: jumps, trembling and time.

use super::edit::Edit;
use super::line::Line;
use super::shift::What;
use super::snap::Way;
use super::tests::{R, draw, hall, town, wish};
use std::time::Instant;

/// Largest distance between neighboring cross-sections of two pictures.
fn jump(e: &Edit, last: &mut Vec<[f64; 2]>) -> f64 {
    let Some(t) = e.shown.tracks.last() else {
        return 0.0;
    };
    let line = Line::new(&e.shown, t, None);
    let mut now = Vec::new();
    let total = line.length();
    for i in 0..=40 {
        let s = total * f64::from(i) / 40.0;
        let piece = line
            .at
            .partition_point(|v| *v <= s)
            .clamp(1, line.pieces.len())
            - 1;
        if let Some(n) = super::shift::on_curve(&line, piece, s) {
            now.push(n.pos());
        }
    }
    let far = |(a, b): (&[f64; 2], &[f64; 2])| (a[0] - b[0]).hypot(a[1] - b[1]);
    let out = if last.len() == now.len() {
        last.iter().zip(&now).map(far).fold(0.0, f64::max)
    } else {
        0.0
    };
    *last = now;
    out
}

/// Pointer paths across snapping lines, ends and impossible areas in small steps. Prints
/// the comparison of both ways; the soft one must never jump.
#[test]
fn small_pointer_steps_never_make_the_track_jump() {
    for way in [Way::Click, Way::Magnet] {
        let (mut worst_jump, mut flips, mut led) = (0.0_f64, 0, 0);
        let mut where_ = [0.0; 2];
        let paths: [([f64; 2], [f64; 2]); 6] = [
            ([-200.0, -60.0], [-200.0, 90.0]),
            ([-250.0, 40.0], [120.0, 50.0]),
            ([-60.0, 30.0], [160.0, -14.0]),
            ([-150.0, 80.0], [-330.0, 120.0]),
            ([-330.0, 90.0], [-180.0, 95.0]),
            ([100.0, -80.0], [140.0, 70.0]),
        ];
        for (a, b) in paths {
            let mut e = town(way);
            hall(&mut e, [-300.0, 0.0], 0.0);
            hall(&mut e, [200.0, 0.0], 0.0);
            e.draw_start([-268.0, 0.0], R);
            let n = ((b[0] - a[0]).hypot(b[1] - a[1]) / 0.25) as i32;
            let mut last = Vec::new();
            let mut kind = None;
            for i in 0..=n {
                let t = f64::from(i) / f64::from(n);
                let p = [a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t];
                e.draw_to(p, R, false, false);
                let j = jump(&e, &mut last);
                if j > worst_jump {
                    (worst_jump, where_) = (j, p);
                }
                led += i32::from(e.guide.led);
                let now = e.hit.target.map(|t| (t.kind, t.id));
                flips += i32::from(kind.is_some_and(|k| k != now));
                kind = Some(now);
            }
        }
        println!(
            "{way:?}: largest jump {worst_jump:.2} m per 0.25 m at {where_:.1?}, {flips} changes of target, {led} led"
        );
        if way == Way::Magnet {
            assert!(worst_jump < 1.0, "{worst_jump}");
        }
    }
}

/// Trembling by 0.3 m at every distance around a snapping line.
#[test]
fn trembling_does_not_toggle_the_snapping() {
    for way in [Way::Click, Way::Magnet] {
        let mut e = town(way);
        hall(&mut e, [-300.0, 0.0], 0.0);
        e.draw_start([-268.0, 0.0], R);
        let (mut worst_flips, mut worst_jump) = (0, 0.0_f64);
        for i in 0..80 {
            let z = 14.0 - 0.17 * f64::from(i);
            let (mut flips, mut kind, mut last) = (0, None, Vec::new());
            for j in 0..12 {
                let p = [-120.0, z + if j % 2 == 0 { 0.15 } else { -0.15 }];
                e.draw_to(p, R, false, false);
                let far = jump(&e, &mut last);
                if j > 1 {
                    worst_jump = worst_jump.max(far);
                }
                let now = e.hit.target.map(|t| (t.kind, t.id));
                flips += i32::from(j > 1 && kind.is_some_and(|k| k != now));
                kind = Some(now);
            }
            worst_flips = worst_flips.max(flips);
        }
        println!("{way:?}: {worst_flips} toggles, trembling moves the track {worst_jump:.2} m");
        assert_eq!(worst_flips, 0);
    }
}

/// Time of one preview in a net of 12 stations; printed, as build machines vary.
#[test]
fn preview_is_fast() {
    let mut e = town(Way::Magnet);
    for i in 0..12 {
        let p = [-1500.0 + 260.0 * f64::from(i), 0.0];
        e.hall_to(p, 1e-6, &wish(0.0, true));
        e.hall_click();
    }
    assert_eq!(e.net.tracks.len(), 11);
    let what = What::Station(e.net.stations[5].id);
    let (mut sum, mut worst) = (0.0, 0.0_f64);
    let (x, z) = (e.net.stations[5].x, e.net.stations[5].z);
    e.drag_start(what, [x, z]);
    for i in 0..400 {
        let a = f64::from(i) * 0.05;
        let now = Instant::now();
        e.drag_to([x + 90.0 * a.sin(), z + 120.0 * (0.7 * a).sin()], R, false);
        let v = super::view::View::new(&e);
        std::hint::black_box(&v);
        let ms = now.elapsed().as_secs_f64() * 1000.0;
        sum += ms;
        worst = worst.max(ms);
    }
    println!(
        "preview {:.3} ms on average, {worst:.3} ms at most",
        sum / 400.0
    );
    let e2 = &mut town(Way::Magnet);
    hall(e2, [-300.0, 0.0], 0.0);
    draw(e2, &[[-268.0, 0.0], [-150.0, 30.0], [-60.0, 110.0]]);
    e2.draw_start([-60.0, 110.0], R);
    let (mut sum, mut worst) = (0.0, 0.0_f64);
    for i in 0..400 {
        let a = f64::from(i) * 0.05;
        let now = Instant::now();
        let p = [-60.0 + 150.0 * a.cos(), 110.0 + 150.0 * a.sin()];
        e2.draw_to(p, R, false, false);
        std::hint::black_box(&super::view::View::new(e2));
        let ms = now.elapsed().as_secs_f64() * 1000.0;
        sum += ms;
        worst = worst.max(ms);
    }
    println!(
        "drawing {:.3} ms on average, {worst:.3} ms at most",
        sum / 400.0
    );
}
