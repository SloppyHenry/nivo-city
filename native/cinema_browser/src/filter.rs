//! Which addresses the browser may load: the own page and the hosts the YouTube player needs.

/// Origin of the player page. It is answered from memory and never reaches the network.
pub const PAGE_URL: &str = "https://cinema.localhost/";

const HOSTS: &[&str] = &[
    "youtube.com",
    "youtube-nocookie.com",
    "googlevideo.com",
    "ytimg.com",
    "ggpht.com",
    "gstatic.com",
    "google.com",
    "googleapis.com",
    "googleusercontent.com",
    "doubleclick.net",
    "googlesyndication.com",
    "googleadservices.com",
];

/// Rules for Chromium's name resolution: all other hosts and all plain IP addresses do not exist.
/// This also covers connections that never pass [`may_load`], such as WebSockets.
pub fn resolver_rules() -> String {
    let mut rules = String::from("MAP * ~NOTFOUND");
    for host in HOSTS {
        rules.push_str(&format!(", EXCLUDE {host}, EXCLUDE *.{host}"));
    }
    rules
}

/// Requests of any kind. `blob:` and `data:` only carry what an allowed page made itself.
pub fn may_load(url: &str) -> bool {
    url == PAGE_URL
        || url.starts_with("blob:https://")
        || url.starts_with("data:")
        || known_host(url)
}

/// Pages: the main frame stays on the own page for good, frames inside only show known hosts.
pub fn may_open(url: &str, main_frame: bool) -> bool {
    if main_frame {
        url == PAGE_URL
    } else {
        url == "about:blank" || known_host(url)
    }
}

fn known_host(url: &str) -> bool {
    let Some(rest) = url.strip_prefix("https://") else {
        return false;
    };
    let authority = rest.split(['/', '?', '#', '\\']).next().unwrap_or_default();
    let host = authority
        .strip_suffix(":443")
        .unwrap_or(authority)
        .to_ascii_lowercase();
    let clean = host
        .bytes()
        .all(|b| b.is_ascii_alphanumeric() || matches!(b, b'-' | b'.'));
    clean
        && HOSTS
            .iter()
            .any(|h| host == *h || host.strip_suffix(h).is_some_and(|sub| sub.ends_with('.')))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn player_hosts_load() {
        for url in [
            PAGE_URL,
            "https://www.youtube.com/iframe_api",
            "https://rr1---sn-x.googlevideo.com/videoplayback?a=b",
            "blob:https://www.youtube.com/1",
        ] {
            assert!(may_load(url), "{url}");
        }
    }

    #[test]
    fn everything_else_is_refused() {
        for url in [
            "file:///etc/hosts",
            "http://www.youtube.com/",
            "https://example.com/",
            "https://evilyoutube.com/",
            "https://youtube.com.example.com/",
            "https://youtube.com@example.com/",
            "https://example.com\\.youtube.com/",
            "https://127.0.0.1/",
            "blob:file:///a",
            "chrome://settings",
            "ws://localhost:1/",
        ] {
            assert!(!may_load(url), "{url}");
            assert!(!may_open(url, false), "{url}");
        }
    }

    #[test]
    fn resolver_knows_only_the_list() {
        let rules = resolver_rules();
        assert!(rules.starts_with("MAP * ~NOTFOUND, EXCLUDE youtube.com, EXCLUDE *.youtube.com,"));
        assert_eq!(rules.matches("EXCLUDE").count(), HOSTS.len() * 2);
    }

    #[test]
    fn main_frame_stays_on_the_own_page() {
        assert!(may_open(PAGE_URL, true));
        assert!(!may_open("https://www.youtube.com/", true));
        assert!(may_open("https://www.youtube-nocookie.com/embed/x", false));
    }
}
