use super::donner::*;
use super::verlauf::hash;

fn rauschen(sekunden: f64, salz: u64) -> Vec<f32> {
    (0..(sekunden * RATE) as i64)
        .map(|i| (hash(i, 5, salz) as f32 - 0.5) * 0.5)
        .collect()
}

fn bausteine() -> Bausteine {
    Bausteine {
        knall: (0..5).map(|i| rauschen(2.4, i)).collect(),
        grollen: (10..19).map(|i| rauschen(8.0, i)).collect(),
        nachhall: (20..24).map(|i| rauschen(10.0, i)).collect(),
    }
}

fn db(x: f64) -> f64 {
    20.0 * x.log10()
}

/// Mean step between samples relative to their size: high = bright.
fn hell(mix: &[f32]) -> f32 {
    let stufen: f32 = mix.windows(2).map(|w| (w[1] - w[0]).abs()).sum();
    stufen / mix.iter().map(|x| x.abs()).sum::<f32>()
}

#[test]
fn far_thunder_is_quieter_and_duller() {
    let b = bausteine();
    let nah = mischen(&b, 200.0, 1.0, 7);
    let fern = mischen(&b, 4000.0, 1.0, 7);
    assert!(db(lauteste(&nah)) > db(lauteste(&fern)) + 9.0);
    assert!(hell(&nah) > hell(&fern) * 1.5);
    assert!(knall_anteil(200.0) == 1.0 && knall_anteil(2500.0) == 0.0);
}

#[test]
fn every_thunder_is_different_but_repeatable() {
    let b = bausteine();
    let a = mischen(&b, 900.0, 0.8, 1);
    assert_eq!(a, mischen(&b, 900.0, 0.8, 1));
    for keim in 2..40 {
        assert_ne!(a, mischen(&b, 900.0, 0.8, keim));
    }
}

#[test]
fn no_clipping_and_a_silent_end() {
    let b = bausteine();
    for keim in 0..40 {
        let m = mischen(&b, 60.0 + 110.0 * f64::from(keim), 1.0, keim);
        assert!(m.iter().all(|x| x.abs() < 0.99));
        assert!(m.last().unwrap().abs() < 0.001);
        let dauer = m.len() as f64 / RATE;
        assert!((6.0..=LAENGSTE).contains(&dauer), "{dauer}");
    }
}

#[test]
fn works_without_blocks() {
    assert!(mischen(&Bausteine::default(), 500.0, 1.0, 1).is_empty());
}

/// Writes the listening samples for `NIVO_DONNER_AUS` from the blocks in the repository.
#[test]
#[ignore = "writes files"]
fn listening_samples() {
    let ordner =
        std::path::Path::new(env!("CARGO_MANIFEST_DIR")).join("../../assets/audio/sfx/thunder");
    let ziel = std::env::var("NIVO_DONNER_AUS").expect("target folder");
    let mut b = Bausteine::default();
    let mut namen: Vec<_> = std::fs::read_dir(ordner)
        .unwrap()
        .map(|e| e.unwrap().path())
        .filter(|p| p.extension().is_some_and(|e| e == "wav"))
        .collect();
    namen.sort();
    for p in namen {
        let bytes = std::fs::read(&p).unwrap();
        let klang = bytes[44..]
            .as_chunks::<2>()
            .0
            .iter()
            .map(|c| f32::from(i16::from_le_bytes(*c)) / 32768.0)
            .collect();
        let name = p.file_name().unwrap().to_string_lossy().to_string();
        match name.split('_').next().unwrap() {
            "knall" => b.knall.push(klang),
            "grollen" => b.grollen.push(klang),
            _ => b.nachhall.push(klang),
        }
    }
    for weit in [150, 500, 1000, 1800, 3000, 4300] {
        for keim in 1..=4 {
            let start = std::time::Instant::now();
            let mix = mischen(&b, f64::from(weit), 0.9, keim * 7919);
            println!("{weit} m, {keim}: {:?}", start.elapsed());
            let roh: Vec<u8> = mix.iter().flat_map(|x| x.to_le_bytes()).collect();
            std::fs::write(format!("{ziel}/{weit}_{keim}.f32"), roh).unwrap();
        }
    }
}
