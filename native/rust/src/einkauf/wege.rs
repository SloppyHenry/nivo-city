//! Can customers still walk everywhere? Flood fill over a sales room with furniture.

/// Grid step and the space a figure needs on every side of its middle (m).
const R: f64 = 0.2;
const KOERPER: f64 = 0.28;

/// Box x0, z0, x1, z1.
pub type Rechteck = [f64; 4];

/// The cells of `raum` one can walk to from its door at `tuer_x` between the `koerper`.
pub struct Wege {
    n: [usize; 2],
    raum: Rechteck,
    da: Vec<bool>,
}

impl Wege {
    pub fn neu(raum: Rechteck, tuer_x: f64, koerper: &[Rechteck]) -> Self {
        let n = [
            ((raum[2] - raum[0]) / R) as usize + 1,
            ((raum[3] - raum[1]) / R) as usize + 1,
        ];
        // Cells of an axis that lie in von..bis, as index range.
        let bereich = |von: f64, bis: f64, start: f64, n: usize| {
            let a = ((von - start) / R).floor().max(-1.0) + 1.0;
            let b = ((bis - start) / R).ceil().max(0.0);
            (a as usize).min(n)..(b as usize).min(n)
        };
        let mut frei = vec![false; n[0] * n[1]];
        for z in bereich(raum[1] + 0.05, raum[3] - 0.05, raum[1], n[1]) {
            for x in bereich(raum[0] + 0.05, raum[2] - 0.05, raum[0], n[0]) {
                frei[z * n[0] + x] = true;
            }
        }
        for k in koerper {
            for z in bereich(k[1] - KOERPER, k[3] + KOERPER, raum[1], n[1]) {
                for x in bereich(k[0] - KOERPER, k[2] + KOERPER, raum[0], n[0]) {
                    frei[z * n[0] + x] = false;
                }
            }
        }
        let mut wege = Wege {
            n,
            raum,
            da: vec![false; frei.len()],
        };
        let start = wege.zelle(tuer_x, raum[1] + 0.4);
        let mut offen = Vec::new();
        if frei[start] {
            wege.da[start] = true;
            offen.push(start);
        }
        while let Some(i) = offen.pop() {
            let (x, z) = (i % n[0], i / n[0]);
            let nachbarn = [
                (x > 0).then(|| i - 1),
                (x + 1 < n[0]).then_some(i + 1),
                (z > 0).then(|| i - n[0]),
                (z + 1 < n[1]).then_some(i + n[0]),
            ];
            for j in nachbarn.into_iter().flatten() {
                if frei[j] && !wege.da[j] {
                    wege.da[j] = true;
                    offen.push(j);
                }
            }
        }
        wege
    }

    fn zelle(&self, x: f64, z: f64) -> usize {
        let i = |v: f64, n: usize| ((v / R).round().max(0.0) as usize).min(n - 1);
        i(z - self.raum[1], self.n[1]) * self.n[0] + i(x - self.raum[0], self.n[0])
    }

    /// Whether one gets as close as `weit` to (x, z).
    pub fn nah(&self, x: f64, z: f64, weit: f64) -> bool {
        let um = (weit / R) as usize + 1;
        let mitte = self.zelle(x, z);
        let (mx, mz) = (mitte % self.n[0], mitte / self.n[0]);
        (mz.saturating_sub(um)..(mz + um + 1).min(self.n[1])).any(|cz| {
            (mx.saturating_sub(um)..(mx + um + 1).min(self.n[0])).any(|cx| {
                let px = self.raum[0] + cx as f64 * R;
                let pz = self.raum[1] + cz as f64 * R;
                self.da[cz * self.n[0] + cx] && (px - x).hypot(pz - z) <= weit
            })
        })
    }
}
