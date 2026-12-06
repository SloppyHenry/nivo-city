//! Checks whether a value is pure JSON (counterpart of `JsonKinds._is_json` in
//! `src/game/net/json_kinds.gd`): only null, bool, integer, finite number, string, array
//! and dictionary with string keys, at most `max_depth` deep. The server checks every
//! broadcast this way; in GDScript that cost about 0.7 µs per value.

use godot::builtin::{AnyArray, AnyDictionary};
use godot::prelude::*;

#[derive(GodotClass)]
#[class(no_init, base = RefCounted)]
pub struct JsonCheckNative;

#[godot_api]
impl JsonCheckNative {
    #[func]
    fn is_json(value: Variant, max_depth: i64) -> bool {
        is_json(&value, 0, max_depth)
    }
}

fn is_json(value: &Variant, depth: i64, max_depth: i64) -> bool {
    if depth > max_depth {
        return false;
    }
    match value.get_type() {
        VariantType::NIL | VariantType::BOOL | VariantType::INT | VariantType::STRING => true,
        VariantType::FLOAT => value.to::<f64>().is_finite(),
        VariantType::ARRAY => value
            .to::<AnyArray>()
            .iter_shared()
            .all(|v| is_json(&v, depth + 1, max_depth)),
        VariantType::DICTIONARY => value
            .to::<AnyDictionary>()
            .iter_shared()
            .all(|(k, v)| k.get_type() == VariantType::STRING && is_json(&v, depth + 1, max_depth)),
        _ => false,
    }
}
