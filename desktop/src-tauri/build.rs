// Builds the app manifest (the one command the web page may call) and bakes the repository's
// VERSION into the binary as TASKENI_VERSION, the version the page and the tray show.
fn main() {
    let version_file = concat!(env!("CARGO_MANIFEST_DIR"), "/../../VERSION");
    println!("cargo:rerun-if-changed={version_file}");
    let version = std::fs::read_to_string(version_file)
        .map(|v| v.trim().to_string())
        .unwrap_or_else(|_| "0.0.00".into());
    println!("cargo:rustc-env=TASKENI_VERSION={version}");

    tauri_build::try_build(
        tauri_build::Attributes::new()
            .app_manifest(tauri_build::AppManifest::new().commands(&["taskeni_message"])),
    )
    .expect("failed to run tauri-build");
}
