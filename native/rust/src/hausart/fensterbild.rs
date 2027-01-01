//! Which pictures of rooms the panes of a shop show from afar: a table in a texture, found by
//! the place of the house. The building shader reads it (`shop_picture.gdshaderinc`), so one
//! merged model shows another room at every place, and a change on the map only changes this.

/// Edge of the table (texels); one texel per house: x, z, first room, number of rooms.
pub const KANTE: usize = 128;
/// So many texels in a row are looked at.
pub const SUCHEN: usize = 12;
/// Places are often round numbers: the edges of the cells lie beside them (m).
const DANEBEN: f32 = 0.0137;
const ZELLEN_JE_M: f32 = 2.0;

/// First texel to look at for a house at `x`, `z`; the same sum as in the shader.
fn stelle(x: f32, z: f32) -> usize {
    let zelle = |v: f32| ((v + DANEBEN) * ZELLEN_JE_M).floor() as i32 as u32;
    let h = zelle(x).wrapping_mul(73_856_093) ^ zelle(z).wrapping_mul(19_349_663);
    ((h ^ (h >> 15)) as usize) % (KANTE * KANTE)
}

/// The table for `haeuser` (x, z, first room, number of rooms); a house without a free texel
/// keeps the plain picture.
pub fn tabelle(haeuser: &[[f32; 4]]) -> Vec<f32> {
    let mut out = vec![0.0; KANTE * KANTE * 4];
    for h in haeuser.iter().filter(|h| h[3] > 0.0) {
        let ab = stelle(h[0], h[1]);
        let frei = (0..SUCHEN)
            .map(|k| (ab + k) % (KANTE * KANTE) * 4)
            .find(|&i| out[i + 3] == 0.0 || out[i..i + 2] == h[..2]);
        if let Some(i) = frei {
            out[i..i + 4].copy_from_slice(h);
        }
    }
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    fn finden(t: &[f32], x: f32, z: f32) -> Option<f32> {
        let ab = stelle(x, z);
        (0..SUCHEN)
            .map(|k| (ab + k) % (KANTE * KANTE) * 4)
            .find(|&i| t[i + 3] > 0.0 && t[i] == x && t[i + 1] == z)
            .map(|i| t[i + 2])
    }

    #[test]
    fn every_house_of_a_large_city_finds_its_rooms() {
        let haeuser: Vec<[f32; 4]> = (0..4000)
            .map(|i| {
                let (x, z) = (
                    (i % 80) as f32 * 14.5 - 600.0,
                    (i / 80) as f32 * 21.0 - 500.0,
                );
                [x, z, i as f32, 1.0]
            })
            .collect();
        let t = tabelle(&haeuser);
        for h in &haeuser {
            assert_eq!(finden(&t, h[0], h[1]), Some(h[2]), "{h:?}");
        }
        assert_eq!(finden(&t, 3.0, 4.0), None);
    }
}
