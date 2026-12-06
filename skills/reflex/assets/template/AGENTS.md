# Starter: instructions for agents

The app is built on the Reflex architecture. For any work on it, load the `reflex` skill (`$reflex` in Codex, `/reflex` in Claude Code): it describes the layers, the contracts, how to add a screen, action, route or dependency, and the platforms. The README describes how to build and test each platform.

## Map

- `core/Sources/AppCore` — Core: `AppModel`, `AppNavigator`, the screens' ViewModels, dependency protocols in `AppDependencies`. No Foundation: it also builds for Embedded Swift.
- `core/Sources/AppIntrospection` — introspection nodes for every screen and `SaveFailureInjector`.
- `core/Sources/ReflexCLI` — the headless CLI; `tests` — scenarios and expected replies; `tools/reflex.py` — requests to the CLI and to Debug builds.
<!-- reflex:if ios macos -->
- `apple` — `project.yml` for xcodegen and `Shared` (Core startup and the debug socket).
<!-- reflex:end -->
<!-- reflex:if ios -->
- `apple/iOS` — UIKit.
<!-- reflex:end -->
<!-- reflex:if macos -->
- `apple/macOS` — AppKit.
<!-- reflex:end -->
<!-- reflex:if android -->
- `android` — `bridge` (the Swift `AppSession` wrapper for swift-java) and `app` (Compose).
<!-- reflex:end -->
<!-- reflex:if linux windows -->
- `desktop` — SwiftCrossUI: one interface codebase for the desktop platforms.
<!-- reflex:end -->
<!-- reflex:if linux -->
  On Linux it runs on GTK 4.
<!-- reflex:end -->
<!-- reflex:if windows -->
  On Windows it runs on WinUI 3.
<!-- reflex:end -->
<!-- reflex:if web -->
- `web` — ElementaryUI on Embedded Swift.
<!-- reflex:end -->

## Rules

- Behavior, validation, navigation and error texts live only in Core. A host shows `state`, sends actions through `send` and makes no decisions.
- Every behavior change goes through all hosts, introspection and a scenario in `tests/test_behavior.py`; the expected replies are rewritten from the CLI (`REFLEX_UPDATE_EXPECTED=1`) and reviewed in the diff.
- Swift: the latest from the installed Xcode, Swift 6, `SWIFT_STRICT_CONCURRENCY = complete`, the upcoming concurrency features enabled, warnings as errors. Don't relax these settings in any target.
<!-- reflex:if ios -->
- iOS 26+, modern UIKit only, no SwiftUI: `UICollectionView` with a compositional layout and a diffable data source, `UIButton.Configuration`, `updateProperties()`, Liquid Glass wherever it is UIKit's system behavior.
<!-- reflex:end -->
<!-- reflex:if macos -->
- macOS 26+, AppKit only: no SwiftUI and no Catalyst.
<!-- reflex:end -->
<!-- reflex:if ios android web -->
- A shown keyboard can always be dismissed: by tapping the background and, on screens with a list or a chat, by scrolling.
<!-- reflex:end -->
- Test it yourself, on everything that runs locally, and in CI:
  - the headless CLI — always;
<!-- reflex:if ios -->
  - iOS — on a simulator;
<!-- reflex:end -->
<!-- reflex:if macos -->
  - macOS — on this Mac;
<!-- reflex:end -->
<!-- reflex:if android -->
  - Android — on an emulator;
<!-- reflex:end -->
<!-- reflex:if web -->
  - Web — in a headless browser;
<!-- reflex:end -->
<!-- reflex:if linux -->
  - Linux — in CI, and the GTK host also locally on the Mac with GTK from Homebrew;
<!-- reflex:end -->
<!-- reflex:if windows -->
  - Windows — in CI.
<!-- reflex:end -->
- Before reporting, run `REFLEX_HOSTS=local python3 -m unittest tests.test_behavior`: the CLI and every host that starts on this Mac.
<!-- reflex:if ios -->
- For iOS, create your own simulator and pass its UDID to the tests in `REFLEX_SIMULATOR`: other people's simulators may be booted too.
- The owner's iPhone is only for the owner's manual checks: don't run tests on it. After changes to the iOS app, install a Release build on it if it is connected (commands in the README).
<!-- reflex:end -->
- CI minutes are limited: don't add macOS runners and don't run CI needlessly.
