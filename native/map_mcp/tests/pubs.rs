//! Pubs, bars and clubs over the running server.

mod client;

use client::{Client, temp};
use serde_json::json;

/// Pubs, bars and clubs need a terrace, a corner or the bank: filling a street never draws
/// them, placing them one by one works.
#[test]
fn pubs_are_placed_by_hand_only() {
    let dir = temp("pubs");
    let mut c = Client::start(&dir);
    let cat = c.ok("catalog", json!({"section": "buildings"}));
    let by_hand: Vec<&str> = cat["only_by_houses_place"]
        .as_object()
        .expect("quarters")
        .values()
        .flat_map(|v| v.as_array().expect("models"))
        .map(|k| k.as_str().expect("key"))
        .collect();
    assert!(by_hand.contains(&"nachtleben/strandbar"), "{by_hand:?}");
    let drawn = cat["quarters_of_home_city"].to_string();
    c.ok("map_create", json!({"name": "P", "map": "p"}));
    for (i, k) in by_hand.iter().enumerate() {
        assert!(!drawn.contains(&format!("\"{k}\"")), "{k} is drawn");
        let at = json!([{"key": k, "x": i * 60, "z": 0}]);
        c.ok("houses_place", json!({"map": "p", "houses": at}));
    }
    // The bank has nothing but the beach bar, so there is nothing to fill a street with.
    c.err(
        "houses_along_street",
        json!({"map": "p", "quarter": "UFER"}),
    );
}
