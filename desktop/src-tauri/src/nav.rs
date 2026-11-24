//! What the window may load: the app stays in, everything else goes to the default browser,
//! and OAuth sign-in ("Continue with Google") runs in the browser and comes back through
//! `taskeni://auth-callback`, as in the Mac app (apple/TaskeniKit OAuthHandoff):
//!
//! 1. the page navigates to the backend's `/api/auth/signin/<provider>`;
//! 2. the shell opens `<app>/oauth/start?u=<that URL>` in the browser instead (Google refuses
//!    sign-in inside embedded web views);
//! 3. after the provider, `/oauth/done` opens `taskeni://auth-callback?path=<page>&code=<code>`;
//! 4. the shell loads `<app><page>?code=<code>` and the page finishes the sign-in with the
//!    verifier it kept (the code alone is useless).

use crate::config;
use tauri::{AppHandle, Manager, Runtime};
use tauri_plugin_opener::OpenerExt;
use url::Url;

/// Decides a main-frame navigation. True = load it in the window.
pub fn allow<R: Runtime>(app: &AppHandle<R>, url: &Url) -> bool {
    if is_oauth_start(url) && !config::is_app_origin(url) {
        log::info!("sign-in with {} handed to the browser", url.path().rsplit('/').next().unwrap_or_default());
        open_in_browser(app, &oauth_start_url(url));
        return false;
    }
    if config::is_internal(url) {
        return true;
    }
    open_in_browser(app, url);
    false
}

/// `window.open` and `target=_blank`: app pages load in the window, the rest in the browser.
pub fn new_window<R: Runtime>(app: &AppHandle<R>, url: &Url) {
    if config::is_internal(url) && !is_oauth_start(url) {
        if let Some(w) = app.get_webview_window(crate::MAIN) {
            let _ = w.navigate(url.clone());
        }
    } else {
        allow(app, url);
    }
}

pub fn open_in_browser<R: Runtime>(app: &AppHandle<R>, url: &Url) {
    // Only schemes that make sense to hand over; never file: or custom schemes from a page.
    if matches!(url.scheme(), "http" | "https" | "mailto" | "tel") {
        log::info!("opened outside the app: {}:{}", url.scheme(), url.host_str().unwrap_or_default());
        if let Err(e) = app.opener().open_url(url.as_str(), None::<&str>) {
            log::warn!("couldn't open it: {e}");
        }
    }
}

pub fn is_oauth_start(url: &Url) -> bool {
    matches!(url.scheme(), "http" | "https") && url.path().starts_with("/api/auth/signin/")
}

/// `<app>/oauth/start?u=<backend URL>`, the page the browser opens first.
pub fn oauth_start_url(backend: &Url) -> Url {
    let mut start = config::app_url();
    start.set_path("/oauth/start");
    start.query_pairs_mut().clear().append_pair("u", backend.as_str());
    start
}

/// True for `taskeni://auth-callback…`.
pub fn is_oauth_callback(url: &Url) -> bool {
    url.scheme() == "taskeni" && url.host_str() == Some("auth-callback")
}

/// The app page to load with the code; None if the callback has no code.
pub fn oauth_return_url(callback: &Url) -> Option<Url> {
    if !is_oauth_callback(callback) {
        return None;
    }
    let q = |k: &str| callback.query_pairs().find(|(n, _)| n == k).map(|(_, v)| v.into_owned());
    let code = q("code").filter(|c| !c.is_empty())?;
    let path = q("path").filter(|p| p.starts_with('/') && !p.starts_with("//")).unwrap_or_else(|| "/signin".into());
    let mut target = config::app_path_url(&path).or_else(|| config::app_path_url("/signin"))?;
    let kept: Vec<(String, String)> = target.query_pairs().filter(|(n, _)| n != "code").map(|(a, b)| (a.into_owned(), b.into_owned())).collect();
    {
        let mut pairs = target.query_pairs_mut();
        pairs.clear();
        for (k, v) in kept {
            pairs.append_pair(&k, &v);
        }
        pairs.append_pair("code", &code);
    }
    Some(target)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn oauth_round_trip() {
        let backend = Url::parse("https://intent-heron-742.convex.site/api/auth/signin/google?redirectTo=%2F&code=x").unwrap();
        assert!(is_oauth_start(&backend));
        let start = oauth_start_url(&backend);
        assert_eq!(start.path(), "/oauth/start");
        assert_eq!(start.query_pairs().next().unwrap().1, backend.as_str());

        let cb = Url::parse("taskeni://auth-callback?path=%2Fsignin%3Fnext%3D%252Fhome&code=abc").unwrap();
        let back = oauth_return_url(&cb).unwrap();
        assert_eq!(back.origin().ascii_serialization(), "https://app.taskeni.app");
        assert_eq!(back.path(), "/signin");
        assert!(back.query_pairs().any(|(k, v)| k == "code" && v == "abc"));
        assert!(back.query_pairs().any(|(k, v)| k == "next" && v == "/home"));

        assert!(oauth_return_url(&Url::parse("taskeni://auth-callback?path=//evil.example&code=abc").unwrap())
            .is_some_and(|u| u.host_str() == Some("app.taskeni.app")));
        assert!(oauth_return_url(&Url::parse("taskeni://auth-callback?path=/signin").unwrap()).is_none());
    }
}
