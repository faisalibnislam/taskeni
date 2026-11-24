//! Where the app points and which addresses count as "inside the app".

use url::Url;

/// The web app every window loads. `TASKENI_APP_URL` overrides it for local work
/// (for example `http://localhost:3100`); release builds read it too, so nothing is baked in twice.
pub const DEFAULT_APP_URL: &str = "https://app.taskeni.app";

/// Hosts that load inside the window. Everything else opens in the default browser.
/// taskeni.app is the marketing site (Download, Help, Pricing): it opens in the window too, so
/// its "Open the app" buttons keep working; the backend host is where the API lives.
const INTERNAL_HOSTS: &[&str] = &["app.taskeni.app", "taskeni.app", "www.taskeni.app", "intent-heron-742.convex.site"];

/// The repository's VERSION (MAJOR.UPDATE.PATCH, for example 1.3.07), baked in by build.rs.
pub const VERSION: &str = env!("TASKENI_VERSION");

pub fn app_url() -> Url {
    std::env::var("TASKENI_APP_URL")
        .ok()
        .and_then(|u| Url::parse(&u).ok())
        .filter(|u| matches!(u.scheme(), "http" | "https"))
        .unwrap_or_else(|| Url::parse(DEFAULT_APP_URL).expect("valid default URL"))
}

/// `scheme://host[:port]`, the way `location.origin` writes it.
pub fn origin(url: &Url) -> String {
    url.origin().ascii_serialization()
}

/// True for the app's own origin (the one the window loads).
pub fn is_app_origin(url: &Url) -> bool {
    origin(url) == origin(&app_url())
}

/// True for addresses that stay in the window.
pub fn is_internal(url: &Url) -> bool {
    match url.scheme() {
        "about" | "blob" | "data" => return true,
        "http" | "https" => {}
        _ => return false,
    }
    if is_app_origin(url) {
        return true;
    }
    let host = url.host_str().unwrap_or_default().to_ascii_lowercase();
    url.scheme() == "https" && INTERNAL_HOSTS.contains(&host.as_str())
}

/// The app address of a path such as `/b/<board>/t/<task>`; None for anything that isn't a
/// plain same-origin path (`//evil.example`, `javascript:` …).
pub fn app_path_url(path: &str) -> Option<Url> {
    if !path.starts_with('/') || path.starts_with("//") || path.contains('\\') {
        return None;
    }
    let url = app_url().join(path).ok()?;
    is_app_origin(&url).then_some(url)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn internal_and_external() {
        assert!(is_internal(&Url::parse("https://app.taskeni.app/b/1").unwrap()));
        assert!(is_internal(&Url::parse("https://taskeni.app/download").unwrap()));
        assert!(!is_internal(&Url::parse("http://taskeni.app/").unwrap()));
        assert!(!is_internal(&Url::parse("https://accounts.google.com/o/oauth2").unwrap()));
        assert!(!is_internal(&Url::parse("mailto:a@b.c").unwrap()));
    }

    #[test]
    fn paths() {
        assert_eq!(app_path_url("/b/x/t/y").unwrap().as_str(), "https://app.taskeni.app/b/x/t/y");
        assert!(app_path_url("//evil.example/x").is_none());
        assert!(app_path_url("https://evil.example").is_none());
        assert!(app_path_url("/\\evil.example").is_none());
    }
}
