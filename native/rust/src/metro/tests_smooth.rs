//! Stations on tracks.

use super::snap::Way;
use super::tests::{check_smooth, draw, town, wish};

/// Wherever the pointer goes, a station never lies across a track, not even in a tight bend.
#[test]
fn stations_never_lie_across_a_track() {
    let mut e = town(Way::Magnet);
    let bends = [
        [-500.0, 80.0],
        [-420.0, 100.0],
        [-370.0, 170.0],
        [-280.0, 200.0],
        [-190.0, 160.0],
    ];
    draw(&mut e, &bends);
    let (mut split, mut beside, mut blocked) = (0, 0, 0);
    for i in 0..60 {
        for j in 0..16 {
            let p = [-560.0 + 8.0 * f64::from(i), 60.0 + 12.0 * f64::from(j)];
            e.hall_to(p, 12.0, &wish(0.0, false));
            let Some(s) = e.shown.stations.last() else {
                blocked += 1;
                continue;
            };
            assert!(super::hall::apart(&e.shown, s, None) <= 0.0, "{p:?}");
            if e.shown.tracks.len() == 2 {
                split += 1;
                check_smooth(&e.shown, &e);
            } else {
                beside += 1;
            }
        }
    }
    println!("{split} on the track, {beside} beside it, {blocked} impossible");
    assert!(split > 0);
}
