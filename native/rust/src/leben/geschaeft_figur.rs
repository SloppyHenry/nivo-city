//! Clothes and haircuts of the shops (`geschaeft.rs`) on the avatar profile.

use serde_json::Value;

use super::geschaeft::{Ware, Weigerung};

/// `avatar` wearing `ware`; refused if nothing would change or the profile is unusable.
pub fn anziehen(avatar: &Value, ware: &Ware) -> Result<Value, Weigerung> {
    let mut neu = avatar.clone();
    if !neu.get("teile").is_some_and(Value::is_object)
        || !neu.get("farben").is_some_and(Value::is_object)
    {
        return Err(Weigerung::FigurFehlt);
    }
    if let Some((slot, id)) = &ware.teil {
        neu["teile"][slot] = Value::from(id.as_str());
        // A hairstyle only shows without a hat.
        if slot == "frisur" {
            neu["teile"]["kopfbedeckung"] = Value::from("keine");
        }
    }
    if let Some((rolle, index)) = &ware.farbe {
        neu["farben"][rolle] = Value::from(*index);
    }
    if ware.art == "kleidung" && neu.get("outfit").is_some() {
        // A fixed 3D outfit would hide the new piece; derive it from the clothes again.
        neu.as_object_mut().map(|o| o.remove("outfit"));
    }
    if neu == *avatar {
        return Err(Weigerung::TraegstDuSchon);
    }
    Ok(neu)
}
