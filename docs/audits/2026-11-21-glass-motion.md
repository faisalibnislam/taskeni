# Liquid Glass motion and interaction pass (2026-11-21)

Branch `claude/glass-motion-dc0419`, cut from `ios-polish` at `6a880ac` and rebased onto `1039991` (dark-mode primary labels, `tkListRowFill`). Scope: every animation, transition and press, hover, drag and selection response in the native apps in `apple/` (iPhone and iPad app, Mac menu bar panel and quick add). Skills used: `liquid-glass-motion`, `apple-motion-feel`, `swiftui-animation`, `swiftui-expert-skill`.

Owner's rules kept: press scale 0.96 with a damped release, no bouncy springs, icon swaps cross-fade with scale 0.25→1, opacity and blur 4→0, no animation on first appearance, the web's corners, SF for UI and Geist for content, system controls left as they are, 44pt targets. Deployment targets iOS 26.1 and macOS 26; every API used below exists there (most since iOS 17 / macOS 14), so nothing needed an `#available` gate.

## How the audit was run

`grep` over `App/`, `iOS/`, `macOS/` and `Shared/` for `withAnimation`, `.animation(`, `.transition(`, `spring`, `matchedGeometryEffect`, `glassEffect`, `GlassEffectContainer`, `PhaseAnimator`, `KeyframeAnimator`, `scaleEffect`, `contentTransition`, `symbolEffect`, `onHover`, every `ButtonStyle`, `DragGesture` / pans, `.blur`, `.shadow` and `NSAnimationContext`. About 160 sites in 38 files, each read in place. Widgets, the Live Activity and the share extensions have no authored animation.

## Glass: where it is, and what that means for motion

The app draws **no glass of its own**: there is no `glassEffect`, `GlassEffectContainer`, `glassEffectID` or `.buttonStyle(.glass)` anywhere. All Liquid Glass is the system's (tab bar, navigation bars, toolbar buttons, sheets, menus, alerts, the Mac popover), per `docs/IOS_NATIVE_GLASS.md` ("glass only on the navigation and controls layer"). So:

- Glass morphing inside one screen (`glassEffectID`, `glassEffectUnion`, `glassEffectTransition`) has nothing to apply to without adding glass to content, which the owner's rule forbids. Not added.
- Nothing fades or hand-animates glass (the `liquid-glass-motion` hard rule 1): no opacity, scale or offset is applied to a system bar, toolbar or sheet. Clean.
- Sheets carry no `presentationBackground`, so they keep the system's glass and its own presentation morph. Clean.
- **The one native glass-to-glass transition available, and missing:** a sheet opened from a toolbar button can grow out of that glass button (`matchedTransitionSource` on the `ToolbarItem`, `.navigationTransition(.zoom)` on the sheet). Quick add (+) and Keni AI slid up from the bottom instead. **Fixed** (see G1).

## Findings and fixes

Severity: **H** visibly wrong or against an owner's rule, **M** inconsistent or not interruptible, **L** polish.

### Timing and tokens

| # | Sev | Finding | Fix |
| --- | --- | --- | --- |
| T1 | M | Motion tokens existed only on iOS (`TK.Motion`). The Mac panel used bare `.easeOut(duration: 0.15)` and `withAnimation { }` (the system default spring, not the project's). | One token set, `TKMotion` in `Shared/TKMotion.swift`, compiled into both apps. `TK.Motion` and the new `MacTheme.Motion` are aliases of it. |
| T2 | H | Two bouncy hand-rolled springs against the "no bounce" rule: marking a task done in My tasks (`.spring(response: 0.42, dampingFraction: 0.86)`) and adding a card on the board (`0.38 / 0.84`). | Both use `TK.Motion.spring` (critically damped, 0.32). |
| T3 | M | Two implementations of the same icon swap (`AnyTransition.tkIconSwap` in the checkbox, `tkGlyphSwap(reduceMotion:)` for copy and star), at two speeds (0.14 curve vs 0.3 spring). | One transition, `.tkIconSwap`, and one curve, `TK.Motion.glyph` (0.3, no bounce), for the checkbox, star, copy → check and the board's star. `tkGlyphSwap` names stay as thin wrappers. |
| T4 | M | Bare `withAnimation { }` ("nobody chose"): Home's notification card dismiss, Settings' hidden developer section, Mac quick add's "Added" line. | Named tokens, through the Reduce Motion helpers. |
| T5 | L | The signed-in/welcome swap (0.3) and the sign-in overlay (0.25) used two ad-hoc ease-in-outs for the same full-screen crossfade. | `TK.Motion.crossfade` (0.25) for both. |
| T6 | M | The toast had two animation sources: the host's implicit `slowOut` overrode every caller's `fadeOut`, so dismissals ran at the entry speed. | One source on the host: `slowOut` coming in, `fadeOut` going out, keyed on the toast's id. Callers just set the value. |

### Selection, press, hover

| # | Sev | Finding | Fix |
| --- | --- | --- | --- |
| S1 | M | Segmented thumb (`TKSegmented`), tab underline (`TKTabs`) and switch knob (`TKSwitch`) moved on fixed-duration curves (0.2 / 0.14). Tapping fast across segments restarted each move from zero velocity, so the thumb stuttered. | Thumbs, underline and knob move on `TK.Motion.spring` (critically damped): a new tap retargets the running spring and keeps its velocity. Colour and label weight still change with the thumb. |
| S2 | H | The Mac panel's tab switcher had no sliding thumb: the old thumb faded out and the new one faded in (an identity change, which can't interpolate). | A `matchedGeometryEffect` thumb that slides on the shared spring, as on iOS; a crossfade with Reduce Motion. |
| S3 | M | Seven press styles (`PrimaryButtonStyle`, `SecondaryButtonStyle`, `PressableCardStyle`, `WebButtonStyle`, `TKPressStyle`, `SettingsActionStyle`, `GoogleButtonStyle`) each wrote their own scale + press animation, and all still shrank with Reduce Motion. | One modifier, `tkPressEffect(_:scales:)`, used by all seven: 0.96 on touch-down, back on the damped spring. With Reduce Motion the press dims to 70% instead of shrinking, so a press is never motion-only. |
| S4 | L | Row press highlights (`TKRowPressStyle`, `PropertyPressStyle`, the stepper) snapped on and off; one ran the press spring on a colour. | In at once on touch-down, out on the `fadeOut` curve on release, as iOS rows do. The animation is scoped to the fill (`.animation(_:body:)`), so an animation the tap starts inside the row (the star's swap on All boards) keeps its own curve. |
| S5 | L | Pointer hover fills on iPad (`TKHover`) snapped. | Hover fills fade on `TK.Motion.fast`. Colour only, so it also runs with Reduce Motion. |

### Gestures and physics

| # | Sev | Finding | Fix |
| --- | --- | --- | --- |
| P1 | H | `TKSwipe` release: the row settled on a spring that started at zero velocity, so a quick flick visibly stalled then caught up. Its resting point was projected linearly (`velocity × 0.08`). | The release hands the pan's velocity to the spring (`TK.Motion.release(velocity:distance:)`, an `interpolatingSpring` with `initialVelocity`, bounce 0), and the resting point uses exponential-decay projection (`TK.Motion.project`, rate 0.998). Tracking stays 1:1 with the finger, with the existing rubber band past the actions. |
| P2 | M | Keni's drag-to-see-times released on a zero-velocity spring too. | Same velocity hand-off. |
| P3 | M | With Reduce Motion, swipe rows jumped to open or shut. | They settle on `TK.Motion.reduced` (0.12, no bounce). Tracking under the finger is unchanged. |
| P4 | M | Home's focus deck chained `DispatchQueue.main.asyncAfter` to time the two halves of a flip; the step buttons also wrapped the flip in a second `withAnimation` (two sources). | The flip's halves chain on `withAnimation(_:completionCriteria:_:completion:)`, so the second half starts when the first actually finishes; the extra wrapper is gone. The deck still queues one flip, as designed. |
| P5 | — | Board card drag uses the system's `.draggable` lift and drop; drops reflow the cards on the shared spring. | Kept: the system owns the lift, the preview and the cancel animation. |

### Opening and closing

| # | Sev | Finding | Fix |
| --- | --- | --- | --- |
| G1 | M | Quick add and Keni AI (iPhone sheet) slid up from the screen's bottom edge though they're opened from glass toolbar buttons. | They grow out of the + and Keni buttons (`ToolbarItem.matchedTransitionSource(id:in:)` + `.navigationTransition(.zoom(sourceID:in:))`, iOS 26 toolbar API) and shrink back into them. Only when opened from the toolbar; from a shortcut, a link or a board's New task they open as before. Reduce Motion keeps the standard sheet. Keni on iPad stays an inspector. |
| G2 | M | `TKInfoTip` only faded (0.14) and appeared from nowhere in particular. | It opens with a fade and a small scale (0.94 → 1) toward the ⓘ it belongs to, on a critically damped spring (`UIView.animate(springDuration:bounce:)`), and closes by fading from wherever it is (`beginFromCurrentState`), so tapping it shut mid-open doesn't jump. Reduce Motion: fade only. |
| G3 | M | Quick add's board list dropped 230pt from the top edge while fading (`.move(edge: .top)`): a large slide for a dropdown. | Fades in with a slight scale from its top edge (0.98), the same as the board composer and the web's menus. |
| G4 | M | The toast slid with `.move(edge: .top)` even with Reduce Motion (a 0.28 slide). | `tkSlide(edge:)`: a renderer-side offset of the toast's own height plus a fade; Reduce Motion keeps the fade only. Same for the composer's hide-keyboard button. |
| G5 | — | Sheets, alerts, menus, context menus, the Mac popover (`NSPopover`, `animates = true`) and the board's view switch (`.opacity`). | Kept: system-managed or already a crossfade. |

### Reduce Motion, continuous animation, GPU

| # | Sev | Finding | Fix |
| --- | --- | --- | --- |
| A1 | M | `tkWithAnimation` and `tkAnimation` removed animation entirely with Reduce Motion, so state changes (a thumb, a row folding open, a card arriving) cut with no feedback. | They substitute `TK.Motion.reduced`: a 0.12 ease-out with no bounce. Large motion is replaced at the source instead (zoom → standard sheet, slides → fades, scale presses → dims). |
| A2 | M | `TKSpinner` and `TKSkeleton` started `repeatForever` inside `withAnimation` in `onAppear`. Anything else that changed in that transaction (a sheet's layout settling, a row arriving) joined the endless animation: the known "drifting spinner" bug. | The repeat is scoped to the rotation / opacity alone (`.animation(_:body:)`); `onAppear` only flips the state. |
| A3 | — | Keni's thinking breath, the sign-in mark's pulse, the board shimmer and the Mac timer's `symbolEffect(.pulse)`. | Kept: already still with Reduce Motion (the symbol effect follows the system setting) and each has a text or spinner cue as well. |
| A4 | — | Reduce Transparency and Increase Contrast. | Nothing in this pass touches materials; the glass is the system's and adapts itself. The press dim (S3) and the tip (G2) keep their solid fills. |
| A5 | — | GPU: blur runs only on a 15–20pt icon for 0.3 s during a swap; shadows are drawn from shapes (`tkShadow(_:fill:radius:)`), the deck's from its shape alone; the Mac thumb's shadow is 1pt. No `drawingGroup`, no full-screen blur, no animated shadow radius. | Kept. The new zoom and tip animations are system/Core Animation transforms. |

## Kept, with the reason

- No app-drawn glass, so no `glassEffectID` / `GlassEffectContainer` morphs (owner: glass never on content).
- Home's deck flips on release rather than tracking the finger sideways: the flip turns the card about its bottom edge, and a sideways follow would add a second motion the design doesn't have.
- The Mac popover's own open and close, and window zoom (`setFrame(_:display:animate:)`), are AppKit's.
- The full-swipe "armed" widening of the first action stays a step with a haptic, as in Mail.
- Mac row hover highlights stay instant, as native menus are.

## What feels different (before → after)

- **Quick add and Keni AI:** before, a sheet rose from the bottom edge, unrelated to the + you tapped. Now the + lifts off as a glass droplet and grows into the sheet (about 0.2 s), and closing shrinks it back into the button. Opened any other way, they still rise from the bottom.
- **Segmented controls, tabs, switches:** before, each tap restarted a 0.2 s curve, so tapping quickly across segments stuttered. Now the thumb glides and changes course mid-flight. On the Mac panel the thumb now slides between Today, Upcoming and Inbox instead of blinking from one to the next.
- **Swipe rows:** before, a quick flick slowed to a stop at release, then the spring picked the row up again. Now the row carries on at your finger's speed into its open or shut position, and a short fast flick opens it as far as a long slow drag does.
- **Presses:** the same 0.96 dip and damped release as before, now from one place. With Reduce Motion, buttons dim instead of shrinking. Row highlights appear the instant you touch and fade out when you let go, instead of blinking.
- **Info-tip:** before, it faded in place. Now it opens out of its ⓘ with a slight grow, and closes from wherever it was (also mid-open).
- **Reduce Motion:** before, most changes simply cut. Now they cross-fade or settle in 0.12 s. Zooms become standard sheets, slides become fades, and presses dim.
- **Toast:** before, it left as slowly as it arrived. Now it leaves quickly.
- **Unchanged on purpose:** sheet, menu, alert and popover presentation (the system's), the board's drag and drop, the deck's flip, and every timing the owner set (0.96, no bounce, the icon swap).

## Verification

- **Builds:** `Taskeni-iOS`, `Taskeni-macOS` and `TaskeniWidgets` build (Debug). `xcodegen` was run for the new `Shared/TKMotion.swift`.
- **Tests** (rebased onto `ios-polish` `1039991`, fresh simulators "Motion iPhone 17" and "Motion iPad Air 11", iOS 27.2, screenshot tour on):
  - iPhone 17: 12 unit tests passed; 33 UI tests with 0 failures (18 skipped: the backend flows need a local token, and the iPad-only layout tests don't run on a phone).
  - iPad Air 11": 12 unit tests passed; 33 UI tests with 0 failures (11 skipped: the backend flows, and the keyboard tests on this Mac).
- **APIs checked against the iOS 27.2 SDK interfaces for the iOS 26.1 / macOS 26 targets:** `ToolbarContent.matchedTransitionSource(id:in:)` (iOS 26.0), `navigationTransition(.zoom(sourceID:in:))` (iOS 18), `Animation.interpolatingSpring(duration:bounce:initialVelocity:)` (iOS 17), `View.animation(_:body:)` (iOS 17 / macOS 14), `withAnimation(_:completionCriteria:_:completion:)` (iOS 17), `visualEffect` (iOS 17), `UIView.animate(springDuration:bounce:…)` (iOS 17). No `#available` gates needed.
- **Seen on the simulator (iPhone 17, iOS 27.2, demo data), recorded with `simctl io recordVideo` and checked frame by frame:**
  - Quick add grows out of the + button: the button lifts off at about 0.06 s and becomes the sheet by about 0.2 s. On close it shrinks back.
  - Four segmented taps in about one second: the thumb changes direction mid-flight each time, without restarting.
  - A 90pt, 80ms flick on a Home list row: the row keeps moving after the finger lifts and settles fully open (152pt) about 0.08 s later.
  - The toolbar's + and Keni AI still share one glass capsule (two `ToolbarItem`s, no spacer).
  - `TKSpinner` still turns after the rescoped animation (frames compared).
- **Rapid and interrupted interactions under Time Profiler** (`xctrace record --template "Time Profiler" --attach`, 25 s): Quick add opened and closed twice in quick succession, a scroll, segment taps, a list-row swipe reversed mid-drag, a tab switch, and a checkbox toggled twice in a row.
  - 2.3 s of CPU in 25 s.
  - Two microhangs (276 ms and 262 ms). Both were the first build of a screen: Quick add's content on its first open, and My tasks on its first tab switch. 25% of their samples were Swift protocol-conformance lookups (cold metadata caches in a Debug build). Motion code (`TKReducedMotion`) was in 3 of 229 samples, so this is not animation cost.
  - The simulator gives no Animation Hitches or SwiftUI lanes, so frame pacing still needs a device or the Mac.
- **Not checked:** the Mac menu bar panel was built but not run (its sliding thumb is checked by reading the code only). The info-tip and Keni AI zoom weren't opened, because demo mode has no data behind the info-tips' cards and no Keni server. Reduce Motion wasn't switched on in the simulator. No device.
- **Captures** are in this worktree's `.claude/motion-captures/` (MP4 recordings plus frame sheets; not committed).
