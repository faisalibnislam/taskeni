# Taskeni for Android: the web-view shell (`:shell`)

A thin Kotlin app around the web app (app.taskeni.app), as `docs/CROSS_PLATFORM.md` sets out. The
web app is the whole UI; the shell adds what a page can't do on Android. Same `applicationId`
(`app.taskeni.android`), version and Play upload key as the native `:app`, which it replaces on
Play once the owner confirms (`:app` stays in the repo until then).

## What it does

| Area | How |
| --- | --- |
| Web app | Android System WebView, `https://app.taskeni.app`, persistent storage (cookies, localStorage, IndexedDB, the service worker cache), so the web app's offline read and edit works; HTTPS only |
| Bridge | `window.TaskeniNative = { platform: 'android', version, deviceId, deviceName, linkedWorkspaceId, features }` injected before page scripts (`addDocumentStartJavaScript`, app origin only); page → shell `window.taskeniAndroid.postMessage(JSON.stringify(msg))` (`addWebMessageListener`, app origin, main frame only); shell → page `taskeni-native` CustomEvents (`navigate`, `newTask`, `stopTimer`, `fold`), with `detail.handled` for fallback. `Bridge.kt` |
| Messages handled | `link` (device token for REST: widgets, share, shortcuts, push), `unlinked`, `timer`, `badge`, `boards`, `shell`; anything else is dropped |
| Sign-in | `features` includes `oauth`, so the web app's Google/Apple buttons go through `/oauth/done`. The shell opens the backend's `/api/auth/signin/*` in a Custom Tab via `/oauth/start`, and `taskeni://auth-callback` brings the code back (`OAuthHandoff.kt`, same as the Mac/iOS apps) |
| Links | App pages load in the web view; other sites open in a Custom Tab; `mailto:`/`tel:`/`sms:`/`geo:` go to the system; everything else is refused (`Links.kt`) |
| Edge to edge | The page draws under the bars; WebView 145+ reports `env(safe-area-inset-*)` and the shell also sets `--taskeni-safe-top/right/bottom/left`. On an older WebView that reports nothing, the shell insets the view instead (detected at run time). The keyboard shrinks the page |
| Back | Predictive back goes through web history; at the start it leaves the app |
| Rotation, folding, resizing | The activity recreates normally (no `configChanges`) and re-attaches the same web view, so nothing reloads. All orientations; resizable for tablets, Chromebooks and desktop windows. Foldables: a `fold` event and the hinge bounds |
| Files | `<input type=file>` (single and multiple) through the system picker; downloads through DownloadManager (http) or MediaStore (`blob:`/`data:` exports, keeping `<a download>` names) |
| Widgets | Glance: **Today** (overdue and today, tap a task to open it, + for quick add) and **Timer** (live clock, Stop), from `GET /home` with the device token, refreshed every 30 minutes and after changes |
| Share | "Add to Taskeni" in the share sheet: title, board (remembered), `POST /tasks` with a client key |
| Shortcuts | Static: New task, My tasks, Notifications, Search; dynamic: up to 3 starred boards |
| Notifications | The running timer as an ongoing (Android 16 promoted) notification with Stop; the unread count as a silent notification while the app is in the background (launcher badge); push once Firebase exists |
| Push | FCM scaffolding (`push/Push.kt`) that builds and runs without Firebase; see below |

## Build and run

```bash
cd android
./gradlew :shell:testDebugUnitTest          # unit tests (Robolectric, JDK 27 launcher)
./gradlew :shell:installDebug               # against app.taskeni.app
export TASKENI_UPLOAD_PASSWORD=$(security find-generic-password -s taskeni-upload -w)
./gradlew :shell:bundleRelease              # signed AAB for Play (shell/build/outputs/bundle/release)
```

On a busy Mac use `--no-daemon -Dorg.gradle.jvmargs=-Xmx2560m -Pkotlin.compiler.execution.strategy=in-process`.

### End-to-end test page (no web changes needed)

`e2e/server.py` stands in for the web app and its REST API (`/api/v1/home`, `/boards`, `POST /tasks`),
and `e2e/bridge.html` sends every bridge message and logs every event:

```bash
python3 -I android/shell/e2e/server.py 3199 &
adb reverse tcp:3199 tcp:3199
./gradlew :shell:installDebug -Ptaskeni.appUrl=http://localhost:3199
adb forward tcp:9333 localabstract:webview_devtools_remote_$(adb shell pidof app.taskeni.android)
python3 -I android/shell/e2e/cdp.py "location.href"     # run JavaScript in the page (debug builds)
```

Use `adb reverse` and `localhost`: the emulator can't always reach `10.0.2.2`.

## Owner steps

### Push: create the Firebase project (about 5 minutes)

1. https://console.firebase.google.com → **Add project** → name it "Taskeni" (Analytics off).
2. **Add app** → Android → package name `app.taskeni.android` → Register (no SHA needed for push).
3. Download `google-services.json` and save it as `android/shell/google-services.json` (git-ignored;
   never commit it).
4. Project settings → **Service accounts** → **Generate new private key**: this JSON is the
   server's credential for sending pushes. Keep it out of the repo (password manager); the web
   session adds it to Convex as an environment variable when it adds FCM sending.
5. Rebuild the shell. The app then registers its FCM token with `POST /api/v1/devices/push`
   (`platform: "android"`); the server accepts it once the web session adds FCM.

### App Links: `/.well-known/assetlinks.json` on app.taskeni.app (web session)

So `https://app.taskeni.app/…` links open the app. Fingerprints: Play's app signing key (Play
Console › App integrity) and our upload key (builds installed from this Mac).

```json
[{
  "relation": ["delegate_permission/common.handle_all_urls"],
  "target": {
    "namespace": "android_app",
    "package_name": "app.taskeni.android",
    "sha256_cert_fingerprints": [
      "5F:D3:CE:9C:7C:32:0B:3A:E3:EB:BA:95:31:56:87:5D:87:FD:01:5C:02:07:42:E6:F5:99:5E:55:32:3D:EF:BE",
      "52:CC:43:1D:19:55:C6:F9:A6:84:61:B0:93:CF:50:FB:37:0A:51:EA:39:EC:9B:2F:03:67:3A:AD:FE:82:B9:EA"
    ]
  }
}]
```

## Tested signed in against app.taskeni.app (2026-11-24)

On the Android 17 phone emulator, signed in to the owner's workspace: the `link` message and the
device token (REST answered), Today widget with the real day, board shortcuts from the starred
boards, Share creating a task, `taskeni://add` opening quick add, a shortcut navigating in place,
Back closing quick add, the timer started in the web app showing as a live notification and stopped
from it (time logged), rotation without reloads. Tablet (1280×800 dp) and foldable inner screen
(851×883 dp) sizes on the same signed-in emulator get the web app's expanded and medium layouts.
Not covered: a real hinge (the foldable emulator wouldn't run reliably on the loaded Mac), the full
Google/Apple sign-in in Chrome (Chrome's first-run terms on a fresh emulator), and push (no
`google-services.json` yet).

Two bugs found and fixed while testing signed in: the web view needs MATCH_PARENT layout params
(with WRAP_CONTENT, `height: 100%` and `100dvh` were 0 and the app collapsed), and Back must close
the page's open dialog first (the page reports dialogs; Back sends Escape).

## Web side

The web app speaks the Android bridge from `main` 80b09d5 (`src/shared/nativeShell.ts`). Still to
reach main from the web session: `/.well-known/assetlinks.json` (App Links) and the FCM relay's
Android registration without `provider`.
