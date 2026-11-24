# Taskeni for Android

Native Android app for phones, foldables, tablets and Chromebooks. Kotlin, Jetpack Compose,
Material 3 Expressive. Plan, research and the owner's decisions: `docs/ANDROID_NATIVE.md`.
Backend contract: `docs/android/api-contract.md`. Feature reference: the iOS app
(`docs/IOS_REBUILD.md`, `docs/ios-rebuild/inventory/`).

## Build and run

```bash
export JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home   # JDK 17
cd android
echo "sdk.dir=$HOME/Library/Android/sdk" > local.properties                     # once, git-ignored
./gradlew :app:assembleDebug                 # debug APK
./gradlew :app:testDebugUnitTest             # JVM unit + Robolectric Compose tests
./gradlew :app:installDebug                  # onto a running emulator/device
./gradlew :app:assembleRelease && scripts/check-release-keeps.sh   # R8 build + serializer keep check
scripts/tour.sh <out-dir> [serial:label ...] # demo screenshots of every screen, light and dark
```

When the Mac is short on memory (several projects building), add
`--no-daemon -Dorg.gradle.jvmargs=-Xmx2560m -Pkotlin.compiler.execution.strategy=in-process` and boot
one emulator at a time.

Toolchain: AGP 9.5.2 (built-in Kotlin: no `kotlin-android` plugin), Kotlin 2.4.21, Gradle 9.9.2,
compileSdk 37.2, targetSdk 37, minSdk 31. Versions live in `gradle/libs.versions.toml`.

**Demo mode (Debug builds):** sample data on the device, no account, nothing sent anywhere.

```bash
adb shell am start -n app.taskeni.android/.MainActivity --ez demo true [--es section <name>]
```

Sections: `home`, `mytasks`, `inbox`, `search`, `boards`, `board` (`board-list`, `board-calendar`),
`task`, `quickadd`, `settings`, `settings.<page>`.

Emulators (Android 17): `Taskeni_Phone_API37` (Pixel 10), `Taskeni_Tablet_API37` (Pixel Tablet),
`Taskeni_Desktop_API37` (large desktop window, the Chromebook stand-in).

## Code layout (`app/src/main/java/app/taskeni/android/`)

| Package | What |
| --- | --- |
| `model` | Serializable API shapes (snake_case on the wire via `Wire.rest`). |
| `network` | `RestClient` (REST, `tk_` token), `ConvexHttp` (Convex functions), `ApiException`, `ServerConfig`, `json(...)` body helper. |
| `session` | `SessionStore` (Keystore-encrypted), `ConvexSession` (device JWT), `NativeAuth` (sign-in calls), `Ids`. |
| `data` | `TaskeniApi` (+ `RemoteApi`, `DemoApi`), Room 3 `SnapshotCache` + `OfflineQueue`, repositories, `AppRefresher`, `UserMessages`. |
| `domain` | Pure logic ported from iOS: `QuickAdd` parser, `TaskDraft`/`DeepLink`, `QuickAddService`, `DueText`/`DueStatus`, `DayMath`. |
| `designsystem` | `TaskeniTheme` (colours, Geist roles), `LucideIcon`, components (`TaskRow`, `CompletionCheck`, `Avatar`, `BoardTile`, `DueBadge`, `LabelChip`, `EmptyState`, …). |
| `shell` | `MainActivity`, `TaskeniRoot`/`MainShell` (NavigationSuiteScaffold + Navigation 3), navigation keys, `Navigator`, `RootTopBar`, `NewTaskFab`. |
| `feature/<name>` | One package per screen family. |

## Rules for screens

1. **State.** Each screen is `XScreen()` (gets its `@HiltViewModel` with `hiltViewModel()` from
   `androidx.hilt.lifecycle.viewmodel.compose`, collects `StateFlow`s with
   `collectAsStateWithLifecycle()`) wrapping a stateless `XContent(state, actions...)`. Tests and
   previews use `XContent` with fixture state. One immutable `UiState` data class per screen.
2. **Data.** View models read repository `Flow`s (the Room cache, so pages open instantly and work
   offline) and call `refresh()` on start and on pull-to-refresh (`PullToRefreshBox`). Never call
   `TaskeniApi` from a screen; add a repository method if one is missing. Edits go through
   `TaskRepository.update(id, TaskPatch(...))` / `setDone`, which apply optimistically everywhere.
   Errors: catch `ApiException` and call `UserMessages.error(e)` (snackbar). Undo:
   `UserMessages.show("Marked done", "Undo") { ... }`.
3. **Navigation.** `val nav = LocalNavigator.current`; `nav.openTask(id)`, `nav.openBoard(id)`,
   `nav.quickAdd(boardId)`, `nav.openSettings(page)`, `nav.back()`. On wide windows a task opens
   beside the list automatically.
4. **Chrome.** Tab roots use `Scaffold(topBar = { RootTopBar(title, scrollBehavior) },
   floatingActionButton = { NewTaskFab() })` with
   `TopAppBarDefaults.exitUntilCollapsedScrollBehavior()` and `Modifier.nestedScroll`. Pushed pages
   use a `TopAppBar`/`MediumFlexibleTopAppBar` with a back `IconButton` (`LucideIcon("arrow-left",
   "Back")`). Respect insets: Scaffold handles them; lists add `contentPadding`.
5. **Look.** Colours only from `TaskeniTheme.colors` / `MaterialTheme.colorScheme`, never hex.
   Task names `TaskeniTheme.type.taskName`; big numbers `.bigNumber`; everything else
   `MaterialTheme.typography`. Icons: `LucideIcon(name, contentDescription)` with web names (see
   `designsystem/LucideNames.kt`; add icons via `scripts/gen_lucide.py` EXTRA). Page background
   `TaskeniTheme.colors.page`, cards `TaskeniCard` (surface, 24dp radius). Material 3 Expressive
   components (ButtonGroup, ToggleButton, SplitButton, FloatingToolbar, LoadingIndicator with
   opt-in) are welcome where they fit. Dynamic colour stays off.
6. **Adaptive.** Use `isWide()` / `currentWindowAdaptiveInfo().windowSizeClass` breakpoints, never
   "is tablet". Content max width `Modifier.readable()` on wide windows for text-heavy pages. Support
   keyboard (`onPreviewKeyEvent` for shortcuts, focus order), mouse hover and right-click
   (`TaskRow` does it), drag and drop where iOS has it.
7. **Performance.** Lazy lists with stable `key = { it.id }` and `contentType`; no work in
   composition (derive in the view model, `remember` with keys); defer animated reads to lambda
   modifiers; models are `@Immutable`.
8. **Accessibility.** Every icon-only control has a `contentDescription`; rows merge semantics and
   expose swipes as custom actions; headings use `semantics { heading() }`; text in `sp`; layouts
   reflow at 200% font scale (no fixed heights on text).
9. **Tests.** Unit-test view models with `kotlinx-coroutines-test` and a fake `TaskeniApi`
   (`DemoApi` works) and Compose UI tests of `XContent` under Robolectric
   (`@RunWith(AndroidJUnit4::class)`, `@Config(sdk = [36])`, `createComposeRule()`).
