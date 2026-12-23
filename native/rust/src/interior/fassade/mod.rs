//! Reads the windows of a house from its model (GLB) and compares both sides: is there a
//! room behind every pane, does the window look the same from inside, is the way in free?
//! Used by the window check (`liste.rs`) and by the table of facade windows (`tabelle.rs`)
//! the apartments take their windows from.

mod fenster;
mod form;
mod glb;
mod haus;
mod lauf;
mod liste;
mod node;
mod strahl;
mod tabelle;
#[cfg(test)]
mod tests;
mod tueren;

/// Point or direction in the model, Godot axes (y up, m).
type V3 = [f64; 3];

const OBEN: V3 = [0.0, 1.0, 0.0];

fn plus(a: V3, b: V3, k: f64) -> V3 {
    [a[0] + b[0] * k, a[1] + b[1] * k, a[2] + b[2] * k]
}

fn minus(a: V3, b: V3) -> V3 {
    plus(a, b, -1.0)
}

fn dot(a: V3, b: V3) -> f64 {
    a[0] * b[0] + a[1] * b[1] + a[2] * b[2]
}

fn kreuz(a: V3, b: V3) -> V3 {
    [
        a[1] * b[2] - a[2] * b[1],
        a[2] * b[0] - a[0] * b[2],
        a[0] * b[1] - a[1] * b[0],
    ]
}

fn mal(a: V3, k: f64) -> V3 {
    a.map(|v| v * k)
}

fn norm(a: V3) -> V3 {
    let l = dot(a, a).sqrt();
    if l > 1e-12 { mal(a, 1.0 / l) } else { [0.0; 3] }
}

/// Rounded for the files.
fn rund(v: f64) -> f64 {
    (v * 100.0).round() / 100.0 + 0.0
}
