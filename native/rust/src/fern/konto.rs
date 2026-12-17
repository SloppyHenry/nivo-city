//! Phone app with the Nivo account (docs/companion/PROTOCOL.md, "Local game"): instead of the
//! pairing key the app sends a coordinator token for `nivo://handy/<id>` of this endpoint.
//! It is accepted when the signature (Ed25519, key from `GET /schluessel`, cached on disk so it
//! also works offline later), the expiry and the target fit and the account is the one logged
//! in at this game. Same token format as the coordinator (`liste/src/token.rs`).
use base64::Engine;
use base64::engine::general_purpose::URL_SAFE_NO_PAD as B64;
use ed25519_dalek::{Signature, Verifier, VerifyingKey};
use serde::Deserialize;

/// Prefix of the token target for a game's phone endpoint.
pub const ZIEL: &str = "nivo://handy/";

#[derive(Debug, Clone, Deserialize, PartialEq)]
pub struct Inhalt {
    pub sub: i64,
    pub name: String,
    pub exp: i64,
    #[serde(default)]
    pub aud: String,
}

/// Who may come in with a token: the coordinator key and the account logged in here.
#[derive(Debug, Clone, Default)]
pub struct Zugelassen {
    pub schluessel: Option<VerifyingKey>,
    /// `k<number>` of the account logged in at this game; empty = nobody.
    pub konto: String,
    pub nick: String,
    pub name: String,
}

/// Key from Base64url (as `GET /schluessel` gives it); None if unusable.
pub fn schluessel_aus(b64: &str) -> Option<VerifyingKey> {
    let roh: [u8; 32] = B64.decode(b64.trim()).ok()?.try_into().ok()?;
    VerifyingKey::from_bytes(&roh).ok()
}

/// Signature and content of `token`, without checking expiry or target.
pub fn entschluesseln(k: &VerifyingKey, token: &str) -> Option<Inhalt> {
    let (a, b) = token.split_once('.')?;
    let json = B64.decode(a).ok()?;
    let sig: [u8; 64] = B64.decode(b).ok()?.try_into().ok()?;
    k.verify(&json, &Signature::from_bytes(&sig)).ok()?;
    serde_json::from_slice(&json).ok()
}

/// Ok((konto, nick)) if `token` lets the phone in at endpoint `id`, otherwise the reason.
pub fn pruefen(
    z: &Zugelassen,
    token: &str,
    id: &str,
    jetzt: i64,
) -> Result<(String, String), String> {
    let k = z
        .schluessel
        .as_ref()
        .ok_or("Koordinator noch nicht erreicht, bitte gleich erneut")?;
    if z.konto.is_empty() {
        return Err("Im Spiel ist niemand mit einem Nivo-Konto angemeldet".into());
    }
    let i = entschluesseln(k, token).ok_or("Anmeldung ungültig, bitte neu koppeln")?;
    if i.exp <= jetzt {
        return Err("Anmeldung abgelaufen".into());
    }
    if i.aud != format!("{ZIEL}{id}") {
        return Err("Anmeldung gilt nicht für dieses Spiel".into());
    }
    if format!("k{}", i.sub) != z.konto {
        return Err("Das Handy gehört zu einem anderen Konto als das Spiel".into());
    }
    Ok((z.konto.clone(), i.name))
}

/// Coordinator key: from [param cache] if present, then fresh from `<koordinator>/schluessel`
/// (written back to the cache). None if neither works.
pub async fn schluessel_laden(koordinator: &str, cache: &std::path::Path) -> Option<VerifyingKey> {
    let url = format!("{}/schluessel", koordinator.trim_end_matches('/'));
    let frisch = async {
        let c = reqwest::Client::builder()
            .timeout(std::time::Duration::from_secs(10))
            .build()
            .ok()?;
        let v: serde_json::Value = c
            .get(url)
            .send()
            .await
            .ok()?
            .error_for_status()
            .ok()?
            .json()
            .await
            .ok()?;
        let b64 = v["schluessel"].as_str()?.to_string();
        schluessel_aus(&b64).map(|k| (k, b64))
    };
    if let Some((k, b64)) = frisch.await {
        let _ = std::fs::write(cache, b64);
        return Some(k);
    }
    schluessel_aus(&std::fs::read_to_string(cache).ok()?)
}

#[cfg(test)]
mod tests {
    use super::*;
    use ed25519_dalek::{Signer, SigningKey};

    fn token(k: &SigningKey, sub: i64, exp: i64, aud: &str) -> String {
        let json = serde_json::to_vec(
            &serde_json::json!({"sub": sub, "name": "nova", "v": 0, "exp": exp, "aud": aud}),
        )
        .unwrap();
        format!(
            "{}.{}",
            B64.encode(&json),
            B64.encode(k.sign(&json).to_bytes())
        )
    }

    #[test]
    fn nur_das_eigene_konto_mit_passendem_ziel() {
        let k = SigningKey::from_bytes(&[7u8; 32]);
        let mut z = Zugelassen {
            schluessel: schluessel_aus(&B64.encode(k.verifying_key().to_bytes())),
            ..Default::default()
        };
        let gut = token(&k, 5, 100, "nivo://handy/abc");
        assert!(pruefen(&z, &gut, "abc", 50).is_err(), "niemand angemeldet");
        z.konto = "k5".into();
        assert_eq!(
            pruefen(&z, &gut, "abc", 50).unwrap(),
            ("k5".into(), "nova".into())
        );
        assert!(pruefen(&z, &gut, "abc", 100).is_err(), "abgelaufen");
        assert!(pruefen(&z, &gut, "xyz", 50).is_err(), "anderes Spiel");
        assert!(
            pruefen(&z, &token(&k, 6, 100, "nivo://handy/abc"), "abc", 50).is_err(),
            "anderes Konto"
        );
        let fremd = SigningKey::from_bytes(&[8u8; 32]);
        assert!(
            pruefen(&z, &token(&fremd, 5, 100, "nivo://handy/abc"), "abc", 50).is_err(),
            "fremder Schlüssel"
        );
    }
}
