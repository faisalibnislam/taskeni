# Native Android app research (Kotlin, Compose, Material 3), verified 2026-11-23

Scope: a new phone, foldable, tablet and ChromeOS app. Every version below was read on 2026-11-23 from the Maven repository's own `maven-metadata.xml` (Google Maven `dl.google.com/android/maven2/...` or Maven Central `repo1.maven.org/maven2/...`) and/or the official release-notes page linked beside it. "Stable" means the newest version with no alpha, beta, RC, EAP or milestone suffix. Anything not confirmed from a primary source is marked **unverified**.

The AndroidX versions summary (https://developer.android.com/jetpack/androidx/versions, "Last updated: November 18, 2026") was used to cross-check the AndroidX rows.

---

## A. Tooling and versions

### A1. Platform, Play target API, 16 KB pages

| Item | Current value | Source |
|---|---|---|
| Latest Android release | **Android 17, API level 37**, released **16 Jun 2026** ("Android 17 is Here" blog). Minor SDK levels 37.1 and 37.2 already exist (Studio's "minimum tools per API level" table lists 37.2 → Studio Quail 4 / AGP 9.4.0; 37.1 → AGP 9.3.1; 37.0 → Studio Panda 3 Patch 1 / AGP 9.1.1) | https://developer.android.com/blog/posts/android-17-is-here, https://developer.android.com/studio/releases |
| Previous | Android 16 = API 36 | https://developer.android.com/about/versions/16/behavior-changes-16 |
| Play target API, **new apps and updates** (phones/tablets) | **Android 16 (API 36) or higher by 31 Aug 2026**. Extension could be requested to **1 Nov 2026**, so that window has now closed. | https://support.google.com/googleplay/android-developer/answer/11926878 |
| Play target API, **existing apps** (to stay discoverable to users on newer OS versions) | API 35 or higher by 31 Aug 2026 | same |
| Next requirement (API 37 by Aug 2027) | Not announced on the help page yet. Expect the same yearly pattern, but this is **unverified** | same |
| Wear OS / Automotive / TV / XR | Wear OS and Automotive: API 35 by 31 Aug 2026. TV: API 34. XR: API 34 | same |
| **16 KB page size** | Every app targeting Android 15 (API 35) or higher must support 16 KB pages on 64-bit devices. "Starting **February 1, 2027**, if your app updates don't support 16 KB memory page sizes, you won't be able to release these updates." This only matters if you ship native `.so` code, directly or through an SDK. A pure Kotlin app passes as long as its dependencies do. | https://developer.android.com/guide/practices/page-sizes |

### A2. Build toolchain

| Tool | Latest stable | Newer previews | Source |
|---|---|---|---|
| Android Studio | **Rabbit 2, 2026.2.2 Patch 2** (supports AGP 7.1 to 9.5) | Rabbit 3, 2026.2.3 RC 1; Stingray 1, 2026.3.1 Canary 2 | https://developer.android.com/studio/releases, https://developer.android.com/studio/preview |
| Android Gradle Plugin | **9.5.2** (9.5 supports API levels up to 37) | 9.6.0-alpha05 | https://dl.google.com/android/maven2/com/android/tools/build/gradle/maven-metadata.xml, https://developer.android.com/build/releases/gradle-plugin |
| AGP 9.5 minimum and default Gradle | 9.6.0 | | https://developer.android.com/build/releases/gradle-plugin |
| AGP 9.5 JDK | **JDK 17** (both minimum and default). The bundled Studio JBR is fine. | | same |
| AGP 9.5 SDK Build Tools / NDK | Build Tools 36.0.0 (minimum and default); NDK default 28.2.13676358 | | same |
| Gradle | **9.9.2** (built 19 Nov 2026). No RC is active. | | https://services.gradle.org/versions/current, https://docs.gradle.org/current/release-notes.html |
| Kotlin | **2.4.21** (8 Oct 2026). 2.4.20 shipped 7 Sep 2026 and 2.4.0 on 3 Jun 2026. | 2.5.0-RC on Maven Central, with 2.5.0 "planned for December 2026" | https://kotlinlang.org/docs/releases.html, https://repo1.maven.org/maven2/org/jetbrains/kotlin/kotlin-stdlib/maven-metadata.xml |
| K2 compiler | K2 has been the default since Kotlin 2.0, so nothing needs switching on. | | https://kotlinlang.org/docs/releases.html |
| Compose compiler | The Gradle plugin `org.jetbrains.kotlin.plugin.compose` uses **the same version as Kotlin (2.4.21)**. It only exists for Kotlin 2.0+, and the old `androidx.compose.compiler` 1.5.15 artifact is legacy. | | https://developer.android.com/develop/ui/compose/compiler, Maven Central metadata for `org.jetbrains.kotlin.plugin.compose` |
| KSP | **2.3.14** (13 Nov 2026). KSP2 versions are no longer tied to a Kotlin version: the old style was `2.2.21-2.0.5`, and 2.3.x works across Kotlin versions. | | https://github.com/google/ksp/releases, https://repo1.maven.org/maven2/com/google/devtools/ksp/symbol-processing-api/maven-metadata.xml |
| AGP 9 built-in Kotlin | AGP 9.0 turned built-in Kotlin on by default, so **do not apply `org.jetbrains.kotlin.android`**. It is not compatible with the new DSL. | | https://developer.android.com/build/releases/agp-9-0-0-release-notes |

### A3. Compose and Material

| Library | Stable | Preview | Source |
|---|---|---|---|
| **Compose BOM** | **2026.11.01** (published 19 Nov 2026) | Compose 1.14.0-alpha01, M3 1.6.0-alpha01 (outside the BOM) | https://dl.google.com/android/maven2/androidx/compose/compose-bom/maven-metadata.xml, https://developer.android.com/develop/ui/compose/bom/bom-mapping |
| BOM 2026.11.01 maps to | ui, foundation, runtime, animation, material, ui-test-junit4 = **1.13.0**; material3, material3-adaptive-navigation-suite, material3-window-size-class = **1.5.0** | | BOM POM https://dl.google.com/android/maven2/androidx/compose/compose-bom/2026.11.01/compose-bom-2026.11.01.pom |
| Material 3 | **1.5.0** (18 Nov 2026) | 1.6.0-alpha01 | https://developer.android.com/jetpack/androidx/releases/compose-material3 |
| material3-adaptive (`adaptive`, `adaptive-layout`, `adaptive-navigation`, `adaptive-navigation3`) | **1.3.0** (12 Aug 2026). **Not in the BOM, so declare it explicitly.** | 1.4.0-alpha03 | https://developer.android.com/jetpack/androidx/releases/compose-material3-adaptive |
| material3-adaptive-navigation-suite | **1.5.0** (in the BOM) | 1.6.0-alpha01 | Google Maven metadata |

**Material 3 Expressive status in 1.5.0.** These come from the 1.5.0 release notes (Nov 18 2026), which say "All components and APIs listed under New Material Design 3 Components are stable in 1.5.0, except" the remaining-experimental list further down.
- **Stable:** ToggleButton variants with shape morphing and `ButtonSize`, **SplitButton**, **ButtonGroup** (with `Modifier.animateWidth`, overflow), expressive TextField/OutlinedTextField styles, expressive chips, expressive menus (Selectable/Checkable DropdownMenuItem, cascading submenus), VibrantTimePickerDialog and the scrollable TimePicker, standalone Scrim, **WavyLinear/WavyCircularProgressIndicator**, **FloatingToolbar / HorizontalFloatingToolbar**, segmented/expressive ListItem, the Flexible top/bottom app bars (MediumFlexible, LargeFlexible, TwoRows, FlexibleBottomAppBar), ExpandedDockedSearchBarWithGap and ExpandedFullScreenContainedSearchBar, and **expressive theming** (the notes write "MaterialTheme.expressiveLightColorScheme, MaterialTheme.materialExpressTheme"; check the exact symbol names in the API reference). `MotionScheme.standard()` / `MotionScheme.expressive()` are available and components read `MaterialTheme.motionScheme`; `LocalMotionScheme` is deprecated. WideNavigationRail, ShortNavigationBar and NavigationItem graduated earlier.
- **Still experimental in 1.5.0:** **LoadingIndicator / ContainedLoadingIndicator** (and `PullToRefreshDefaults.LoadingIndicator`), **MaterialShapes** and the `toShape`/`toPath` shape-morph helpers, AppBarWithSearch, carousel parallax, and the standalone static Sheet/BottomSheet.
- **FAB menu (`FloatingActionButtonMenu`):** it exists and was optimized in 1.5.0, but I found no explicit "graduated" note. Its stability is **unverified**, so expect a possible opt-in.
- Also in 1.5.0, possibly breaking: stateful Slider (`SliderState`) with `onValueChange` now required, a new `material3-ripple` artifact with inset focus rings, and a deterministic BottomSheet anchor change.

### A4. Navigation

| Library | Stable | Preview | Source |
|---|---|---|---|
| **Navigation 3** (`androidx.navigation3:navigation3-runtime` / `-ui`) | **1.2.2** (18 Nov 2026). 1.0.0 went stable 19 Nov 2025, 1.1.0 on 8 Apr 2026, 1.2.0 on 23 Sep 2026. | 1.3.0-alpha05 | https://developer.android.com/jetpack/androidx/releases/navigation3 |
| lifecycle-viewmodel-navigation3 | 2.11.1 | 2.12.0-alpha06 | https://developer.android.com/jetpack/androidx/releases/lifecycle |
| Navigation Compose 2.x | 2.10.2 | none | https://developer.android.com/jetpack/androidx/releases/navigation |

**Recommendation.** Use **Navigation 3** for a new Compose-only app. The stable announcement (https://developer.android.com/blog/posts/jetpack-navigation-3-is-stable, 19 Nov 2025) says "Go ahead and use it in your production apps today", and Nav2 Navigation Compose users "should consider migrating to Nav3". The general Navigation guide still says Nav2/Fragments is the path for apps migrating from Views. I found no English page with the literal words "recommended for new apps", so that exact wording is **unverified**. The practical direction is still clear.

What Nav3 gives you: you own the back stack (a `SnapshotStateList` of `NavKey`, persisted with `rememberNavBackStack`), `NavDisplay`, and **Scenes / SceneStrategy**. 1.1 added shared elements between scenes, `SceneDecoratorStrategy`, a type-safe metadata DSL and a `List<SceneStrategy>` parameter. 1.2 added a **Result API** (`ResultEventBus`) and **KMP deep links** (`DeepLinkRequest`, `DeepLinkMatcher`).

**Adaptive integration.** `androidx.compose.material3.adaptive:adaptive-navigation3:1.3.0` provides `ListDetailSceneStrategy` / `rememberListDetailSceneStrategy` and `SupportingPaneSceneStrategy` / `rememberSupportingPaneSceneStrategy`. You tag entries with list/detail/extra metadata, and `NavDisplay` shows one or two panes depending on the window size class (adaptive 1.3.0 notes). Lifecycle 2.11 adds `rememberViewModelStoreNavEntryDecorator` so ViewModels are scoped per NavEntry, with multiple back stacks supported.

### A5. Architecture, data, DI, async, network, images

| Library | Stable | Preview | Source |
|---|---|---|---|
| Lifecycle / ViewModel (`androidx.lifecycle`) | **2.11.1** (2.11.0 on 17 Jun 2026: scoped ViewModels in Compose via `rememberViewModelStoreOwner`, KMP; Compose compileSdk updates need AGP 9.2.0+) | 2.12.0-alpha06 | https://developer.android.com/jetpack/androidx/releases/lifecycle |
| Activity (`activity-compose`) | **1.13.0** | 1.14.0-alpha03 | AndroidX versions page |
| Core (`core-ktx`) | **1.19.1** | 1.20.0-alpha01 | same |
| Room 2.x (`androidx.room`) | **2.8.5** | none | same |
| **Room 3** (`androidx.room3:room3-*`) | **3.0.3** (3.0.0 on 1 Jul 2026) | 3.1.0-alpha04 | https://developer.android.com/jetpack/androidx/releases/room3 |
| Room 3 notes | New package and Maven group (`androidx.room3`). KMP-first, including JS/WasmJS. **SupportSQLite is gone** (SQLiteDriver only, unless you use `room3-sqlite-wrapper`). Every operation is a coroutine. **KSP and Kotlin codegen are required.** Adds FTS5, custom DAO return types and WITHOUT ROWID tables. A new app should start on Room 3. | | same |
| DataStore | **1.3.0** | none | AndroidX versions page |
| WorkManager | **2.12.0** | none | same |
| Paging (`paging-compose`) | **3.5.3** | 3.6.0-alpha01 | same |
| androidx.hilt (`hilt-navigation-compose`, `hilt-lifecycle-viewmodel-compose`) | **1.4.0** (1 Jul 2026). Since 1.3.0, `hiltViewModel()` lives in **`androidx.hilt:hilt-lifecycle-viewmodel-compose`** (package `androidx.hilt.lifecycle.viewmodel.compose`) and doesn't pull in Navigation, which suits Nav3. | none | https://developer.android.com/jetpack/androidx/releases/hilt |
| Dagger Hilt (`com.google.dagger:hilt-android`) | **2.60.1** | | https://repo1.maven.org/maven2/com/google/dagger/hilt-android/maven-metadata.xml |
| DI recommendation | "Hilt is Jetpack's recommended library for dependency injection in Android." | | https://developer.android.com/training/dependency-injection |
| Alternatives | Metro (`dev.zacsweers.metro`) **1.6.0**, a compiler-plugin DI with no KSP. Koin **4.2.2** stable, 4.3.0-Beta1 preview. Google does not recommend either officially. | | Maven Central metadata |
| kotlinx.coroutines | **1.11.0** | | https://repo1.maven.org/maven2/org/jetbrains/kotlinx/kotlinx-coroutines-core/maven-metadata.xml |
| kotlinx.serialization | **1.13.0** | | https://repo1.maven.org/maven2/org/jetbrains/kotlinx/kotlinx-serialization-json/maven-metadata.xml |
| Ktor client | **3.6.1** | | https://repo1.maven.org/maven2/io/ktor/ktor-client-core/maven-metadata.xml |
| OkHttp | **5.5.1** | | https://repo1.maven.org/maven2/com/squareup/okhttp3/okhttp/maven-metadata.xml |
| Retrofit | **3.0.0** | | https://repo1.maven.org/maven2/com/squareup/retrofit2/retrofit/maven-metadata.xml |
| Coil 3 (`io.coil-kt.coil3:coil-compose`) | **3.6.3** | | https://repo1.maven.org/maven2/io/coil-kt/coil3/coil-compose/maven-metadata.xml |

Network pick: Ktor 3 if the data layer might ever go KMP, otherwise OkHttp 5 with Retrofit 3. Both are mature. With a Convex backend you would use Convex's own client instead, so check whether it ships an Android/Kotlin SDK (**unverified**).

### A6. Widgets, identity, push

| Library | Stable | Preview | Source |
|---|---|---|---|
| Glance (`glance-appwidget`, `glance-material3`) | **1.2.0** (26 Aug 2026: performance work, legacy wear module deprecated, minSdk 23, generated previews via `providePreview` / `setWidgetPreview`) | 1.3.0-alpha02; `glance.adaptive` 1.0.0-alpha05 | https://developer.android.com/jetpack/androidx/releases/glance |
| Glance and M3 | `glance-material3` 1.2.0 is stable and gives `GlanceTheme` M3/dynamic colors. There are no M3 Expressive components in Glance. | | same |
| Credential Manager (`androidx.credentials`, `credentials-play-services-auth`) | **1.6.0** (8 Apr 2026) | 1.7.0-alpha03 | https://developer.android.com/jetpack/androidx/releases/credentials |
| Sign in with Google (`com.google.android.libraries.identity.googleid:googleid`) | **1.2.1** (metadata updated 16 Sep 2026) | | https://dl.google.com/android/maven2/com/google/android/libraries/identity/googleid/googleid/maven-metadata.xml |
| Firebase BoM | **35.2.0** (11 Nov 2026). It maps `firebase-messaging` (FCM) **26.0.2**, auth 25.0.0 and crashlytics 21.1.0. The KTX modules are no longer supported. | | https://firebase.google.com/support/release-notes/android, BoM POM on Google Maven |

### A7. Performance and testing

| Library | Stable | Preview | Source |
|---|---|---|---|
| Baseline Profile Gradle plugin (`androidx.baselineprofile`) | **1.5.0** | 1.6.0-alpha02 | AndroidX versions page (benchmark row) |
| Macrobenchmark / Microbenchmark (`benchmark-macro-junit4`, `benchmark-junit4`) | **1.5.0** | 1.6.0-alpha02 | same |
| ProfileInstaller | **1.4.1** | | same |
| App Startup (`startup-runtime`) | **1.2.0** | | same |
| SplashScreen (`core-splashscreen`) | **1.2.0** | | Google Maven metadata |
| Compose UI test (`ui-test-junit4`) | **1.13.0** (via the BOM) | 1.14.0-alpha01 | BOM POM |
| AndroidX Test (`androidx.test`) | 1.0.1 core, `androidx.test.ext:junit` 1.3.0, UI Automator 2.4.1 | | AndroidX versions page |
| Robolectric | **4.18.1** (18 Nov 2026). Minimum SDK is now 24. Supports **SDK 37**: 4.17 says "supports SDK 37", and `android-all-instrumented` 17-robolectric jars exist. | | https://github.com/robolectric/robolectric/releases |
| Roborazzi | **1.79.0** | | https://repo1.maven.org/maven2/io/github/takahirom/roborazzi/roborazzi/maven-metadata.xml |
| Paparazzi | **1.3.5** stable; 2.0.0-alpha05 preview | | https://repo1.maven.org/maven2/app/cash/paparazzi/paparazzi/maven-metadata.xml |
| Window (`androidx.window`) | 1.5.1 | 1.6.0-alpha05 | AndroidX versions page |
| Strong skipping | **On by default since Kotlin 2.0.20**, so nothing to configure. Add a stability configuration file only for classes from outside the module that you know are immutable. | | https://developer.android.com/develop/ui/compose/performance/stability/strongskipping |
| R8 full mode | **Default since AGP 8.0** (`android.enableR8.fullMode` default true). AGP 9 also turns on optimized resource shrinking and stricter full-mode keep-rule defaults. **AGP 9.3+ DSL:** `buildTypes { release { optimization { enable = true } } }` enables both code and resource optimization, with keep rules in `src/<variant>/keepRules/*.keep`. The legacy `isMinifyEnabled` / `isShrinkResources` still works. | | https://developer.android.com/build/releases/past-releases/agp-8-0-0-release-notes, https://developer.android.com/topic/performance/app-optimization/enable-app-optimization, https://developer.android.com/build/releases/agp-9-0-0-release-notes |

---

## B. Adaptive guidance (phones, foldables, tablets, ChromeOS)

- **Window size classes** (https://developer.android.com/develop/ui/compose/layouts/adaptive/use-window-size-classes):
  - Width: Compact < 600dp; Medium 600 to 840; Expanded 840 to 1200; **Large 1200 to 1600; Extra-large ≥ 1600dp** (the new desktop and connected-display breakpoints).
  - Height: Compact < 480; Medium 480 to 900; Expanded ≥ 900.
  - Get the class with `currentWindowAdaptiveInfo(supportLargeAndXLargeWidth = true).windowSizeClass`. Adaptive 1.3.0-alpha10 deprecated `currentWindowAdaptiveInfo` in favour of a V2, so check which name your version exposes.
  - Use `isWidthAtLeastBreakpoint(...)` and `isHeightAtLeastBreakpoint(...)`, never "isTablet" logic.
- **NavigationSuiteScaffold** (https://developer.android.com/develop/ui/compose/layouts/adaptive/build-adaptive-navigation): by default it shows a navigation bar when width *or* height is compact or the device is in tabletop posture, and a navigation rail otherwise. M3 added newer `NavigationSuiteType` values and a `navigationSuiteType(...)` function for the expressive **ShortNavigationBar** and **WideNavigationRail** (collapsed or expanded, which replaces a permanent drawer). The exact enum names are **unverified**; I believe they are `ShortNavigationBarCompact/Medium` and `WideNavigationRailCollapsed/Expanded`. A sensible mapping for this app: compact → short bar, medium → collapsed rail, expanded and wider → expanded wide rail.
- **ListDetailPaneScaffold / SupportingPaneScaffold** (adaptive-layout 1.3.0) now support margins and edge-to-edge, RTL pane-expansion anchors, and levitate/reflow strategies (from 1.2). Drag-to-resize and pane margins are still experimental. With Nav3, use `ListDetailSceneStrategy` from `adaptive-navigation3` instead of hosting the scaffold yourself.
- **Desktop windowing** on tablets and connected displays (https://developer.android.com/develop/ui/compose/layouts/adaptive/support-desktop-windowing): freely resizable windows with a header bar, taskbar and multiple apps at once. Meta+Ctrl+Down enters it and Meta+H exits. Handle any size, persist state across resizes, and don't assume full screen. ChromeOS has always had resizable windows.
- **Android 16 large-screen rule** (https://developer.android.com/about/versions/16/behavior-changes-16): for apps targeting 36, `screenOrientation`, `resizeableActivity=false` and min/max aspect ratio are **ignored on displays with sw ≥ 600dp**. The temporary opt-out (`PROPERTY_COMPAT_ALLOW_RESTRICTED_RESIZABILITY`) **is removed for apps targeting 37 / Android 17** (https://developer.android.com/about/versions/17/behavior-changes-17). Games are exempt. Android 17 also stops restarting activities by default for some configuration changes (per the Android 17 blog).
- **Keyboard shortcuts** (https://developer.android.com/develop/ui/compose/touch-input/keyboard-input/keyboard-shortcuts-helper): override `onProvideKeyboardShortcuts()` in the Activity to publish `KeyboardShortcutGroup`s. Users open the helper with Meta+/ (Command on Mac keyboards, Search on ChromeOS). Handle keys in Compose with `Modifier.onKeyEvent` / `onPreviewKeyEvent`, and support Tab/arrow focus traversal. M3 1.5.0 overhauled keyboard navigation in pickers, sliders and drawers.
- **Mouse and trackpad** (https://developer.android.com/develop/ui/compose/touch-input/input-compatibility-on-large-screens): the three events to handle are **right-click** (the same context menu as long-press), **hover** (pointer icon and hover states), and **drag and drop**. Support wheel/trackpad scroll on custom components.
- **Drag and drop** (https://developer.android.com/develop/ui/compose/touch-input/user-interactions/drag-and-drop): `Modifier.dragAndDropSource` / `dragAndDropTarget`. Cross-app drops work in split screen and desktop windows.

## C. System integration

- **Edge-to-edge:** enforced for apps targeting 35. For apps targeting 36 on Android 16+, `windowOptOutEdgeToEdgeEnforcement` is deprecated and disabled, so there is no opt-out. Call `enableEdgeToEdge()` and handle insets with `Scaffold` / `WindowInsets` (https://developer.android.com/about/versions/16/behavior-changes-16).
- **Predictive back:** for apps targeting 36 on Android 16+, the system animations (back-to-home, cross-task, cross-activity) are **on by default**, `onBackPressed` is not called, and `KEYCODE_BACK` is not dispatched. Use `BackHandler` / `PredictiveBackHandler` or the `OnBackPressedDispatcher`. Nav3 and the M3 components already integrate with it. A temporary opt-out exists via `android:enableOnBackInvokedCallback="false"` (same page).
- **Per-app language:** set `androidResources { generateLocaleConfig = true }` and add `res/resources.properties` with `unqualifiedResLocale`. Android 13+ shows the app in system settings, and `AppCompatDelegate.setApplicationLocales` covers older versions (https://developer.android.com/guide/topics/resources/app-languages).
- **Themed icons:** supply a `<monochrome>` layer in the adaptive icon (Android 13+). From **Android 16 QPR2** the system auto-themes icons for apps that don't supply one, so ship your own monochrome layer to control the result (https://developer.android.com/develop/ui/views/launch/icon_design_adaptive).
- **Accessibility:** Android 14+ supports font scaling up to **200% with non-linear scaling**. Always use `sp` for text, avoid fixed heights on text containers, and test at maximum size (https://developer.android.com/about/versions/14/features). For TalkBack, use semantics (`contentDescription`, `Role`, `stateDescription`, merged semantics on list rows, `traversalIndex`), 48dp touch targets, and custom actions in place of swipe-only gestures. Android 17 hides all password characters when a physical keyboard is used, for apps targeting 37.
- **Notification permission:** `POST_NOTIFICATIONS` is a runtime permission on Android 13+. Ask in context, for example when the user first starts a timer (https://developer.android.com/develop/ui/views/notifications/notification-permission).
- **Exact alarms:** `SCHEDULE_EXACT_ALARM` is special app access ("Alarms & reminders"). On Android 14+ it is denied by default for most newly installed apps targeting 33+ (from memory; the page shown says it is denied after a backup-restore onto 14, and that it is pre-granted for existing holders on upgrade). `USE_EXACT_ALARM` is restricted by Play policy to alarm-clock and calendar apps. A timer or reminder app should use inexact alarms or WorkManager unless the reminder must fire to the minute (https://developer.android.com/develop/background-work/services/alarms/schedule).
- **App Shortcuts:** static shortcuts in `res/xml/shortcuts.xml` (for example "Start timer", "New task"), dynamic ones via `ShortcutManagerCompat`, and pinned shortcuts (https://developer.android.com/develop/ui/views/launch/shortcuts).
- **Glance widgets:** the widget should stay passive and stateless. Read app state from Room/DataStore and update with `updateAll()` from a WorkManager job or event. Glance runs `provideContent` once per size bucket, so decode bitmaps once in `provideGlance`. **Android 17 (target 37)** throws `IllegalArgumentException` when the bitmap memory in `RemoteViews` goes over 6 × width × height bytes. Provide generated previews with `providePreview`, and use `onCompositionError` for a fallback (https://developer.android.com/develop/ui/compose/glance/glance-app-widget, https://developer.android.com/about/versions/17/behavior-changes-17).
- **Live Updates (the Android equivalent of a Live Activity for a running timer)** (https://developer.android.com/develop/ui/views/notifications/live-update):
  - Promoted ongoing notifications appear at the top of the shade, on the lock screen and as a **status-bar chip** (up to 96dp wide).
  - Requirements: Standard, BigText, Call, **ProgressStyle** or MetricStyle; the manifest permission **`android.permission.POST_PROMOTED_NOTIFICATIONS`**; `setRequestPromotedOngoing(true)`; ongoing; a content title; no custom `RemoteViews`; not colorized; not a group summary; channel importance above MIN.
  - For an elapsed timer, use `setUsesChronometer(true)` with `setWhen(startTime)` so the chip shows a ticking timer. `setShortCriticalText` puts short text in the chip.
  - Check eligibility with `NotificationManager.canPostPromotedNotifications()` and `hasPromotableCharacteristics()`. Users can demote it, and OEMs may add their own criteria.
  - **ProgressStyle** (Android 16) adds segments and points for journey-style progress (https://developer.android.com/develop/ui/views/notifications/progress-centric).
  - Use cases have to be user-initiated, ongoing and time-sensitive, and a user starting a time-tracking timer fits. Pair it with a foreground service only if you need ongoing work. A plain timer can be a notification with a chronometer and no service.

## D. Performance

- **Baseline Profiles** make code execution about 30% faster from the first launch. Generate them with the `androidx.baselineprofile` plugin and a Macrobenchmark module (`BaselineProfileRule`). **Also add a Startup Profile** (`includeInStartupProfile = true`) for DEX layout. Google recommends using both (https://developer.android.com/topic/performance/baselineprofiles/overview).
- **Macrobenchmark** (https://developer.android.com/topic/performance/benchmarking/macrobenchmark-overview): use a separate `com.android.test` module. Measure `StartupTimingMetric`, `FrameTimingMetric`, with `CompilationMode.Partial(BaselineProfileMode.Require)` against `None`, on a physical device, using a non-debuggable benchmark build type.
- **R8:** enable full optimization for release (A7). Use the R8 Configuration Analyzer to find keep rules that are too broad, and keep rules narrow (libraries mostly ship their own).
- **Compose** (https://developer.android.com/develop/ui/compose/performance/bestpractices):
  - `remember` expensive calculations. Give lazy layouts stable `key`s and `contentType`. Use `derivedStateOf` for state that changes less often than its input, such as "show the FAB when scrolled".
  - Defer state reads with lambda modifiers (`offset { }`, `graphicsLayer { }`, `drawBehind { }`). M3 1.5's `Text(color = ColorProducer)` avoids recomposition when colors animate.
  - Avoid backwards writes. Use immutable collections or the stability config for domain models. Strong skipping is the default.
  - Always measure release builds with R8 and Baseline Profiles.
- **App Startup** (`androidx.startup` 1.2.0): merge library initializers into one ContentProvider. Keep `Application.onCreate` lean and initialize lazily (Hilt `Lazy<>`, coroutines off the main thread).

## E. Play distribution

- **Personal accounts created after 13 Nov 2023 must still pass the testing rule:** "run a closed test for their app with a minimum of 12 testers who have been opted in continuously for at least 14 days" before applying for production access. **It is still in force** as of this help page (https://support.google.com/googleplay/android-developer/answer/14151465). The rule applies to personal accounts. **Organization accounts are not subject to it**; the page only covers personal accounts. Organization accounts need a D-U-N-S number (**unverified** this session, from general knowledge).
- **Internal testing track:** optional but recommended, available before app setup is complete, and builds reach testers "within seconds". The cap of up to 100 testers is from memory and **unverified** here.
- **Play App Signing and AAB:** app bundles (`.aab`) are required for new apps (long-standing since Aug 2021; not re-verified this session). **New apps are auto-enrolled in quantum-ready hybrid signing** with Google-generated keys, plus a classical key for devices on Android 16 or lower. You keep a separate upload key. Register the **app-signing** SHA-256, not the upload key's, with Google Sign-In and Firebase (https://support.google.com/googleplay/android-developer/answer/9842756).
- **Android developer verification** (https://developer.android.com/developer-verification):
  - **August 2026:** developer APIs, limited-distribution accounts (students and hobbyists, up to 20 devices, no ID or fee) and the power-user "advanced flow" for sideloading launched.
  - **30 Sep 2026:** protections began for installs from participating stores **in Brazil, Indonesia, Singapore and Thailand** on certified devices running Android 8+.
  - **2027 and later:** global rollout for all apps on certified devices.
  - Play Console "automatically registers 99% of apps". Apps distributed only outside Play use the Android Developer Console. A Play-only app should need no extra action beyond confirming registration in Play Console.

---

## Suggested starter `libs.versions.toml` (all stable, as of 2026-11-23)

```toml
[versions]
agp = "9.5.2"
kotlin = "2.4.21"            # also the Compose compiler plugin version
ksp = "2.3.14"
composeBom = "2026.11.01"    # ui 1.13.0, material3 1.5.0
material3Adaptive = "1.3.0"  # not in BOM
navigation3 = "1.2.2"
lifecycle = "2.11.1"
activityCompose = "1.13.0"
coreKtx = "1.19.1"
room3 = "3.0.3"
datastore = "1.3.0"
work = "2.12.0"
paging = "3.5.3"
hilt = "2.60.1"
androidxHilt = "1.4.0"
coroutines = "1.11.0"
serialization = "1.13.0"
ktor = "3.6.1"
okhttp = "5.5.1"
retrofit = "3.0.0"
coil = "3.6.3"
glance = "1.2.0"
credentials = "1.6.0"
googleid = "1.2.1"
firebaseBom = "35.2.0"
baselineprofile = "1.5.0"
benchmark = "1.5.0"
profileinstaller = "1.4.1"
startup = "1.2.0"
splashscreen = "1.2.0"
robolectric = "4.18.1"
roborazzi = "1.79.0"
```

Gradle wrapper 9.9.2, JDK 17 (the Studio JBR is fine), compileSdk 37, targetSdk 37 (36 is the current Play minimum). Pick minSdk yourself: AndroidX defaults to 24, Glance needs 23 or higher, Room 3 and Credential Manager work from 24.

## Items marked unverified
- The literal wording "Navigation 3 is recommended for new apps" (only "use it in production" and "consider migrating" were found).
- Whether `FloatingActionButtonMenu` is stable in M3 1.5.0.
- The exact symbol names of the expressive theme APIs and the `NavigationSuiteType` enum.
- The Play target API 37 deadline (not announced yet).
- The internal testing cap of 100 testers, the organization-account D-U-N-S requirement, and the AAB-required date (all from memory).
- The default-deny behavior of `SCHEDULE_EXACT_ALARM` for fresh installs on Android 14 (from memory).
- Whether Gradle 9.x needs Java 17+ to *run* (from memory; AGP's JDK 17 requirement is verified).
- Whether Convex ships an Android/Kotlin client.
