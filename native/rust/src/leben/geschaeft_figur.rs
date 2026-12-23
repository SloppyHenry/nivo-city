//! Clothes and haircuts of the shops (`geschaeft.rs`) on the avatar profile.

use serde_json::Value;

use super::geschaeft::{Ware, Weigerung};

/// Slot of goods worn beside the clothes (`accessoires` of the profile).
const ACCESSOIRE: &str = "accessoire";
/// Slot of a whole 3D outfit.
const OUTFIT: &str = "outfit";

/// The accessory `ware` is, if it is one.
fn accessoire(ware: &Ware) -> Option<&str> {
    let (slot, id) = ware.teil.as_ref()?;
    (slot == ACCESSOIRE).then_some(id.as_str())
}

/// Whether `avatar` wears the accessory `ware`.
pub fn traegt(avatar: &Value, ware: &Ware) -> bool {
    let liste = avatar.get("accessoires").and_then(Value::as_array);
    accessoire(ware).is_some_and(|id| liste.is_some_and(|l| l.iter().any(|a| a == id)))
}

/// `avatar` without the accessory `ware`.
pub fn ablegen(avatar: &Value, ware: &Ware) -> Value {
    let mut neu = avatar.clone();
    if let (Some(id), Some(liste)) = (
        accessoire(ware),
        neu.get_mut("accessoires").and_then(Value::as_array_mut),
    ) {
        liste.retain(|a| a != id);
    }
    neu
}

/// `avatar` wearing `ware`; refused if nothing would change or the profile is unusable.
pub fn anziehen(avatar: &Value, ware: &Ware) -> Result<Value, Weigerung> {
    let mut neu = avatar.clone();
    if !neu.get("teile").is_some_and(Value::is_object)
        || !neu.get("farben").is_some_and(Value::is_object)
    {
        return Err(Weigerung::FigurFehlt);
    }
    if let Some(id) = accessoire(ware) {
        let liste = neu
            .get_mut("accessoires")
            .and_then(Value::as_array_mut)
            .ok_or(Weigerung::FigurFehlt)?;
        if liste.iter().any(|a| a == id) {
            return Err(Weigerung::TraegstDuSchon);
        }
        liste.push(Value::from(id));
        return Ok(neu);
    }
    let ganz = ware.teil.as_ref().is_some_and(|(slot, _)| slot == OUTFIT);
    if ware.art == "kleidung" && !ganz && neu.get(OUTFIT).is_some() {
        // A fixed 3D outfit would hide the new piece; derive it from the clothes again.
        neu.as_object_mut().map(|o| o.remove(OUTFIT));
    }
    if let Some((_, id)) = ware.teil.as_ref().filter(|_| ganz) {
        neu[OUTFIT] = Value::from(id.as_str());
    } else if let Some((slot, id)) = &ware.teil {
        neu["teile"][slot] = Value::from(id.as_str());
        // A hairstyle only shows without a hat.
        if slot == "frisur" {
            neu["teile"]["kopfbedeckung"] = Value::from("keine");
        }
    }
    for (rolle, index) in ware.farbe.iter().chain(&ware.farben) {
        neu["farben"][rolle] = Value::from(*index);
    }
    if neu == *avatar {
        return Err(Weigerung::TraegstDuSchon);
    }
    Ok(neu)
}
