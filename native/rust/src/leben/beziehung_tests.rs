//! Tests of [`super`] (beziehung.rs).

use super::*;

#[test]
fn values_clamp_stages_rise_and_known_residents_write() {
    let mut s = lesen(&json!({"bew:3": {"wert": 500}, "x": {"wert": 1}}));
    assert_eq!(wert(&s, "bew:3"), 100);
    assert!(s.get("x").is_none());
    assert!(kennenlernen(&mut s, "bew:7", 0));
    assert_eq!(wert(&s, "bew:7"), 5);
    assert!(
        aendern(&mut s, "bew:7", 20, 1).is_some(),
        "friendly: message"
    );
    assert!(aendern(&mut s, "bew:7", -40, 2).is_none());
    aendern(&mut s, "bew:7", -40, 3);
    assert_eq!(stufe(wert(&s, "bew:7")), 1);
}
