//! The texture of the car lights: colors, a grid of cells around the camera with the cars that
//! light each, then the cars.

use super::row::{BLUE, LEFT, RIGHT, Row};
use super::shade;

/// Edge of a cell (m), cells per side, cars per cell, as in `car_light.gdshaderinc`.
pub const CELL: f32 = 8.0;
pub const CELLS: usize = 24;
const PER_CELL: usize = 8;
pub const CARS: usize = 96;
/// Texels before the cells, per cell and per car; numbers per texel.
const HEAD: usize = 4;
const CELL_TEXELS: usize = PER_CELL / PARTS;
const CAR_TEXELS: usize = 6;
const PARTS: usize = 4;
/// Numbers of a car before its shadows ([`shade::LEN`]).
const LAMPS: usize = CAR_TEXELS * PARTS - shade::LEN;
const FIRST_CAR: usize = HEAD + CELLS * CELLS * CELL_TEXELS;
pub const WIDTH: usize = 64;
pub const HEIGHT: usize = (FIRST_CAR + CARS * CAR_TEXELS).div_ceil(WIDTH);

/// Farther cars show no light of their own, only their lamps in the model (m).
const SEEN: f32 = 180.0;
/// How far the light reaches ahead, back (with its mirror image) and to the sides (m).
pub const AHEAD: f32 = 26.0;
const BACK: f32 = 15.0;
const ASIDE: f32 = 9.0;
const BLUE_REACH: f32 = 13.0;
/// Indicators per second, turns of the blue light per second.
const BLINK_HZ: f64 = 1.5;
const TURN_HZ: f64 = 1.1;

/// Corner (x, z) of the grid around `eye`; moves by whole cells.
pub fn corner(eye: [f32; 2]) -> [f32; 2] {
    eye.map(|v| ((v / CELL).floor() - (CELLS / 2) as f32) * CELL)
}

pub fn pack(
    rows: &[Row],
    figures: &[[f32; 3]],
    eye: [f32; 2],
    colors: [[f32; 3]; 3],
    time: f64,
) -> Vec<f32> {
    let away = |r: &Row| (r.at[0] - eye[0]).hypot(r.at[2] - eye[1]);
    let mut cars: Vec<&Row> = (rows.iter())
        .filter(|r| r.lit() && away(r) < SEEN)
        .collect();
    cars.sort_by(|a, b| away(a).total_cmp(&away(b)));
    cars.truncate(CARS);
    let mut out = vec![0.0; WIDTH * HEIGHT * PARTS];
    for (i, c) in colors.iter().enumerate() {
        out[i * PARTS..i * PARTS + 3].copy_from_slice(c);
    }
    out[3] = cars.len() as f32;
    let from = corner(eye);
    for cell in 0..CELLS * CELLS {
        let mid = [cell % CELLS, cell / CELLS].map(|k| (k as f32 + 0.5) * CELL);
        let mid = [from[0] + mid[0], from[1] + mid[1]];
        let at = (HEAD + cell * CELL_TEXELS) * PARTS;
        for (k, nr) in strongest(&cars, mid).into_iter().enumerate() {
            out[at + k] = (nr + 1) as f32;
        }
    }
    for (i, car) in cars.iter().enumerate() {
        let at = (FIRST_CAR + i * CAR_TEXELS) * PARTS;
        out[at..at + LAMPS].copy_from_slice(&texels(car, i, time));
        out[at + LAMPS..at + CAR_TEXELS * PARTS].copy_from_slice(&shade::of(car, rows, figures));
    }
    out
}

/// Numbers of the cars that light the cell around `mid`, the strongest first.
fn strongest(cars: &[&Row], mid: [f32; 2]) -> Vec<usize> {
    let mut near: Vec<(f32, usize)> = (cars.iter().enumerate())
        .filter_map(|(i, c)| weight(c, mid).map(|w| (w, i)))
        .collect();
    near.sort_by(|a, b| b.0.total_cmp(&a.0));
    near.truncate(PER_CELL);
    near.into_iter().map(|(_, i)| i).collect()
}

/// How much of a car's light may arrive in the cell around `mid`; none out of its reach.
fn weight(c: &Row, mid: [f32; 2]) -> Option<f32> {
    let round = CELL * std::f32::consts::FRAC_1_SQRT_2;
    let (dx, dz) = (mid[0] - c.at[0], mid[1] - c.at[2]);
    let along = dx * c.face[0] + dz * c.face[1];
    let aside = (dx * c.face[1] - dz * c.face[0]).abs();
    let blue = c.signs & BLUE != 0 && dx.hypot(dz) < BLUE_REACH + round;
    let ahead = if c.head > 0.0 { AHEAD } else { 4.0 };
    let (lo, hi) = (-c.rear - BACK - round, c.front + ahead + round);
    if !blue && !(along > lo && along < hi && aside < ASIDE + round) {
        return None;
    }
    let strong = if along > 0.0 { c.head } else { c.tail * 0.4 };
    let strong = strong + if blue { 1.0 } else { 0.05 };
    Some(strong / (1.0 + dx.hypot(dz)))
}

fn texels(c: &Row, nr: usize, time: f64) -> [f32; LAMPS] {
    let on = (time * BLINK_HZ).fract() < 0.5;
    let blink = |side: u8| f32::from(u8::from(on && c.signs & side != 0));
    // Two cars side by side do not turn in step. 0 = no blue light.
    let turn = (time * TURN_HZ + nr as f64 * 0.37).fract() as f32 + 1.0;
    let blue = if c.signs & BLUE != 0 { turn } else { 0.0 };
    let ([x, y, z], [fx, fz], [r, g, b]) = (c.at, c.face, c.color);
    #[rustfmt::skip]
    let out = [
        x, y, z, c.half,
        fx, fz, c.front, c.rear,
        r * c.head, g * c.head, b * c.head, c.high,
        blink(LEFT), blink(RIGHT), blue, c.tail,
    ];
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    fn car(x: f32, z: f32) -> Row {
        Row {
            at: [x, 0.0, z],
            face: [0.0, 1.0],
            half: 0.65,
            front: 1.9,
            rear: 2.0,
            high: 0.65,
            head: 1.0,
            tail: 0.35,
            color: [1.0; 3],
            ..Row::default()
        }
    }

    fn in_cell(data: &[f32], eye: [f32; 2], p: [f32; 2]) -> Vec<usize> {
        let from = corner(eye);
        let k = [0, 1].map(|i| ((p[i] - from[i]) / CELL).floor() as usize);
        let at = (HEAD + (k[1] * CELLS + k[0]) * CELL_TEXELS) * PARTS;
        let list = data[at..at + PER_CELL].iter();
        list.filter(|v| **v > 0.0)
            .map(|v| *v as usize - 1)
            .collect()
    }

    #[test]
    fn light_lies_ahead_and_shortly_behind() {
        let data = pack(&[car(0.0, 0.0)], &[], [0.0; 2], [[1.0; 3]; 3], 0.0);
        assert_eq!(data.len(), WIDTH * HEIGHT * PARTS);
        assert_eq!(in_cell(&data, [0.0; 2], [0.0, 20.0]), [0]);
        assert_eq!(in_cell(&data, [0.0; 2], [0.0, -10.0]), [0]);
        assert!(in_cell(&data, [0.0; 2], [0.0, 50.0]).is_empty());
        assert!(in_cell(&data, [0.0; 2], [30.0, 5.0]).is_empty());
    }

    #[test]
    fn a_jam_keeps_the_nearest_cars() {
        let jam: Vec<Row> = (0..300).map(|i| car(0.0, i as f32 * 6.0)).collect();
        let data = pack(&jam, &[], [0.0; 2], [[1.0; 3]; 3], 0.0);
        assert!(data[3] as usize <= CARS);
        let here = in_cell(&data, [0.0; 2], [0.0, 30.0]);
        assert!(here.len() <= PER_CELL && here.contains(&4), "{here:?}");
    }

    #[test]
    fn dark_cars_are_left_out_and_indicators_blink() {
        let mut parked = car(0.0, 0.0);
        (parked.head, parked.tail) = (0.0, 0.0);
        assert_eq!(pack(&[parked], &[], [0.0; 2], [[1.0; 3]; 3], 0.0)[3], 0.0);
        let mut turns = car(0.0, 0.0);
        turns.signs = LEFT;
        assert_eq!(texels(&turns, 0, 0.1)[12..14], [1.0, 0.0]);
        assert_eq!(texels(&turns, 0, 0.5)[12..14], [0.0, 0.0]);
    }

    #[test]
    fn a_row_survives_the_way_through_the_game() {
        let mut c = car(3.0, 4.0);
        c.signs = RIGHT | BLUE;
        let mut out = Vec::new();
        c.write(&mut out);
        assert_eq!(super::super::row::read(&out), [c]);
    }
}
