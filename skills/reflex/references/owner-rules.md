# The owner's rules

These rules apply in every Reflex app. Depart from them only when the owner asks directly.

## Interface

- **iOS:** iOS 26 minimum, modern UIKit only, no SwiftUI.
  - Lists on `UICollectionView` with a compositional layout and a diffable data source.
  - Buttons on `UIButton.Configuration`. Buttons in the navigation bar are `UIBarButtonItem`: iOS 26 draws them on glass by itself.
  - Screens update in `updateProperties()`; use the other current iOS 26 APIs too.
  - Liquid Glass wherever UIKit provides it as system behavior: bars, glass button configurations, `UIGlassEffect`. Don't draw glass yourself.
- **macOS:** macOS 26 minimum, AppKit only. No Catalyst and no SwiftUI.
- **Keyboard:** a shown keyboard can always be dismissed.
  - By tapping the background, on every screen.
  - By scrolling, on screens with a list or a chat: `keyboardDismissMode = .interactive` or `.onDrag` on iOS, clearing focus on scroll on Android, `touchmove` on the Web.
  - The keyboard never covers the input field above it: `keyboardLayoutGuide`, `imePadding`, `interactive-widget=resizes-content`.

## Swift

- The latest Swift from the installed Xcode, Swift 6 language mode.
- `SWIFT_STRICT_CONCURRENCY = complete`.
- The upcoming concurrency features are enabled: `NonisolatedNonsendingByDefault`, `InferIsolatedConformances`.
- Warnings are errors.
- All of this on every platform and in every target. The settings are never relaxed: library limitations are worked around in code.

## Verification

- The agent tests on its own:
  - the headless CLI — always;
  - iOS — on a simulator;
  - macOS — on this Mac;
  - Android — on an emulator;
  - Web — in a headless browser;
  - Linux and Windows — in CI.
- A task isn't finished until the scenarios pass on every host that runs locally and every interface change is checked with a screenshot.
- **The owner's iPhone is only for the owner's manual checks.** Tests, scenarios and Debug builds never run on it.
- After changes to the iOS app, install the current Release build on the owner's iPhone if it is connected (`xcrun devicectl list devices`). If it isn't connected, say so in the report. The commands are in `platforms.md`.

## CI

- CI minutes on private repositories are limited.
- Don't add macOS runners.
- Don't run CI needlessly: batch changes into one push, don't rerun a green build, don't push just to check what can be checked locally.
- Documentation-only changes don't trigger CI (`paths-ignore`). Keep it that way.

## New apps

- Default bundle ID: `net.maxpax.<lowercase name>`.
- Default directory: `~/Workspace/Apps/<Name>`.
- A new app is created by the generator, not by copying the example: that way it contains only the chosen platforms.
