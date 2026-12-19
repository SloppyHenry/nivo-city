use super::*;

fn quad(mesh: &mut Mesh, x0: f64, z0: f64, x1: f64, z1: f64, y: f64, layer: usize) {
    let a = [x0, y, z0];
    let b = [x1, y, z0];
    let c = [x1, y, z1];
    let d = [x0, y, z1];
    mesh.add(Tri {
        p: [a, b, c],
        layer,
    });
    mesh.add(Tri {
        p: [a, c, d],
        layer,
    });
}

fn get<'a>(f: &'a Findings, name: &str) -> &'a report::Worst {
    &f.items.iter().find(|(n, _)| *n == name).unwrap().1
}

fn line(len: f64) -> Line {
    Line {
        pts: vec![[0.0, 0.0, 0.0], [len, 0.0, 0.0]],
        half: 4.0,
        band: 4.0,
        s0: 0.0,
        s1: len,
        w0: 0.0,
        w1: len,
    }
}

#[test]
fn clean_strip_has_no_findings() {
    let mut m = Mesh::default();
    quad(&mut m, 0.0, -4.0, 10.0, 4.0, 0.0, 0);
    quad(&mut m, 10.0, -4.0, 20.0, 4.0, 0.0, 0);
    let f = measure(&m, &[line(20.0)], &[]);
    for (name, w) in &f.items {
        assert_eq!(w.count, 0, "{name}: {w:?}");
    }
}

#[test]
fn gap_step_and_overlap_are_found() {
    let mut m = Mesh::default();
    quad(&mut m, 0.0, -4.0, 10.0, 4.0, 0.0, 0);
    quad(&mut m, 10.05, -4.0, 20.0, 4.0, 0.0, 0);
    let f = measure(&m, &[], &[]);
    let gap = get(&f, "luecke");
    assert!((gap.max - 0.05).abs() < 0.006, "{gap:?}");
    let mut m = Mesh::default();
    quad(&mut m, 0.0, -4.0, 10.0, 4.0, 0.0, 0);
    quad(&mut m, 10.0, -4.0, 20.0, 4.0, 0.2, 0);
    let f = measure(&m, &[], &[]);
    assert!((get(&f, "stufe").max - 0.2).abs() < 1e-6);
    let mut m = Mesh::default();
    quad(&mut m, 0.0, -4.0, 10.0, 4.0, 0.0, 0);
    quad(&mut m, 9.5, -4.0, 20.0, 4.0, 0.0, 0);
    let f = measure(&m, &[], &[]);
    assert!(get(&f, "ueberlappung").max > 0.4);
}

#[test]
fn width_kink_and_hole() {
    let mut m = Mesh::default();
    quad(&mut m, 0.0, -4.0, 10.0, 4.0, 0.0, 0);
    quad(&mut m, 10.0, -3.5, 20.0, 3.5, 0.0, 0);
    let f = measure(&m, &[line(20.0)], &[]);
    assert!((get(&f, "breite_schwankung").max - 1.0).abs() < 0.01);
    let mut wide = line(20.0);
    wide.band = 6.0;
    let f = measure(&m, &[wide], &[]);
    assert!(get(&f, "gehweg_loch").count >= 1);
}
