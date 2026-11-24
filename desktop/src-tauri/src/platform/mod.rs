//! Platform code, one file per platform behind `cfg`. Each file provides the same items:
//!
//! - `NAME`: `TaskeniNative.platform` (`windows` or `linux`)
//! - `DEFAULT_SHORTCUT`: the global quick-add shortcut, in the global-shortcut plugin's syntax
//! - `device_name()`: the name shown in Settings → API & agents
//! - `set_badge(window, count)`: the unread count on the taskbar or launcher
//! - `setup(app)`: anything the platform needs at launch
//!
//! windows.rs belongs to the Windows work, linux.rs to the Linux work. `other.rs` only lets the
//! core build and run on a Mac for development; the Mac app itself is apple/macOS.

#[cfg(windows)]
mod windows;
#[cfg(windows)]
pub use self::windows::*;

#[cfg(target_os = "linux")]
mod linux;
#[cfg(target_os = "linux")]
pub use self::linux::*;

#[cfg(not(any(windows, target_os = "linux")))]
mod other;
#[cfg(not(any(windows, target_os = "linux")))]
pub use self::other::*;

// Hooks only Linux needs (platform/linux.rs explains each); elsewhere they do nothing.
#[cfg(not(target_os = "linux"))]
pub fn before_build() {}
#[cfg(not(target_os = "linux"))]
pub fn updater_allowed() -> bool {
    true
}
#[cfg(not(target_os = "linux"))]
pub fn keep_running_on_close() -> bool {
    true
}
#[cfg(not(target_os = "linux"))]
pub fn tray_icon_dir() -> Option<std::path::PathBuf> {
    None
}
#[cfg(not(target_os = "linux"))]
pub fn notify<R: tauri::Runtime>(_app: &tauri::AppHandle<R>, _title: &str, _body: &str, _path: Option<&str>) -> bool {
    false
}
#[cfg(not(target_os = "linux"))]
pub fn register_quick_add<R: tauri::Runtime, F>(_app: &tauri::AppHandle<R>, _accelerator: &str, _on_trigger: F) -> bool
where
    F: Fn(&tauri::AppHandle<R>) + Send + Sync + 'static,
{
    false
}
#[cfg(not(target_os = "linux"))]
pub fn on_message<R: tauri::Runtime>(_app: &tauri::AppHandle<R>, _msg: &serde_json::Value) -> bool {
    false
}

/// Side of the drawn badge, in pixels.
#[allow(dead_code)]
pub const BADGE_SIZE: u32 = 32;

/// A red disc with the count in white ("9+" above nine), RGBA, BADGE_SIZE square. Used where
/// the platform shows an icon rather than a number (the Windows taskbar overlay).
#[allow(dead_code)]
pub fn badge_image(count: i64) -> Vec<u8> {
    // 3×5 digits and "+", one row per entry, bit 2 = left column.
    const GLYPHS: [[u8; 5]; 11] = [
        [7, 5, 5, 5, 7], [2, 6, 2, 2, 7], [7, 1, 7, 4, 7], [7, 1, 7, 1, 7], [5, 5, 7, 1, 1],
        [7, 4, 7, 1, 7], [7, 4, 7, 5, 7], [7, 1, 1, 1, 1], [7, 5, 7, 5, 7], [7, 5, 7, 1, 7],
        [0, 2, 7, 2, 0],
    ];
    let text: Vec<usize> = if count > 9 { vec![9, 10] } else { vec![count.clamp(0, 9) as usize] };
    let n = BADGE_SIZE as i32;
    let scale = if text.len() == 1 { 4 } else { 3 };
    let width = text.len() as i32 * 3 * scale + (text.len() as i32 - 1) * scale;
    let (x0, y0) = ((n - width) / 2, (n - 5 * scale) / 2);
    let mut px = vec![0u8; (n * n * 4) as usize];
    let center = (n as f32 - 1.0) / 2.0;
    let radius = n as f32 / 2.0;
    for y in 0..n {
        for x in 0..n {
            let d = ((x as f32 - center).powi(2) + (y as f32 - center).powi(2)).sqrt();
            // Anti-aliased edge.
            let alpha = (radius - d).clamp(0.0, 1.0);
            if alpha <= 0.0 {
                continue;
            }
            let mut rgb = [0xE5u8, 0x48, 0x4D];
            let (gx, gy) = (x - x0, y - y0);
            if gx >= 0 && gy >= 0 && gy < 5 * scale {
                let cell = gx / scale;
                let (glyph, col) = (cell / 4, cell % 4);
                if (glyph as usize) < text.len() && col < 3 && GLYPHS[text[glyph as usize]][(gy / scale) as usize] & (4 >> col) != 0 {
                    rgb = [0xFF, 0xFF, 0xFF];
                }
            }
            let i = ((y * n + x) * 4) as usize;
            px[i..i + 4].copy_from_slice(&[rgb[0], rgb[1], rgb[2], (alpha * 255.0) as u8]);
        }
    }
    px
}

#[cfg(test)]
mod tests {
    #[test]
    fn badge_draws_white_digits_on_red() {
        for count in [1, 7, 12, 250] {
            let px = super::badge_image(count);
            assert_eq!(px.len(), (super::BADGE_SIZE * super::BADGE_SIZE * 4) as usize);
            let white = px.chunks(4).filter(|p| p == &[255, 255, 255, 255]).count();
            assert!(white > 20, "count {count}: {white} white pixels");
        }
    }
}
