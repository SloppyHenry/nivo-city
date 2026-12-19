//! Sleeping in an own bed: alone on the server (or when every player online sleeps) the game
//! clock jumps to the next morning; otherwise sleeping only rests the player. The clock counts
//! play seconds, one game hour per 60 s, starting at 21:00 (`SaveGame.clock_hours`).

/// Hour the night ends at.
pub const MORGEN: f64 = 7.0;
/// Sleeping makes the night pass from this hour on (and until the morning).
pub const ABEND: f64 = 19.0;
const START_STUNDE: f64 = 21.0;
const SEKUNDEN_JE_STUNDE: f64 = 60.0;

/// Time of day in hours of play second `sekunden`.
pub fn stunden(sekunden: f64) -> f64 {
    (START_STUNDE + sekunden / SEKUNDEN_JE_STUNDE).rem_euclid(24.0)
}

/// Whether the night can be slept through now.
pub fn ist_nacht(sekunden: f64) -> bool {
    let h = stunden(sekunden);
    !(MORGEN..ABEND).contains(&h)
}

/// Play second of the next [`MORGEN`] after `sekunden`.
pub fn morgen(sekunden: f64) -> f64 {
    let bis = (MORGEN - stunden(sekunden)).rem_euclid(24.0);
    sekunden + bis * SEKUNDEN_JE_STUNDE
}

/// The clock jumps when it is night and every player online sleeps.
pub fn springen(online: &[String], schlaefer: &[String], sekunden: f64) -> bool {
    ist_nacht(sekunden) && !online.is_empty() && online.iter().all(|p| schlaefer.contains(p))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn the_night_ends_at_seven() {
        assert!((stunden(0.0) - 21.0).abs() < 1e-9);
        let m = morgen(0.0);
        assert!((m - 600.0).abs() < 1e-9, "21:00 + 10 h, got {m}");
        assert!((stunden(m) - 7.0).abs() < 1e-9);
        assert!(ist_nacht(0.0));
        assert!(!ist_nacht(m + 60.0));
    }

    #[test]
    fn only_when_everyone_online_sleeps() {
        let (a, b) = ("a".to_string(), "b".to_string());
        assert!(springen(
            std::slice::from_ref(&a),
            std::slice::from_ref(&a),
            0.0
        ));
        assert!(!springen(
            &[a.clone(), b.clone()],
            std::slice::from_ref(&a),
            0.0
        ));
        assert!(springen(&[a.clone(), b.clone()], &[b, a.clone()], 0.0));
        assert!(
            !springen(std::slice::from_ref(&a), std::slice::from_ref(&a), 900.0),
            "daytime"
        );
        assert!(!springen(&[], &[], 0.0));
    }
}
