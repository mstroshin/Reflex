# Starter

An app built on the Reflex architecture: one Swift core and a native interface on every platform. The core describes screens, actions, navigation and dependencies; the hosts only show its state and pass user input to it. The headless CLI runs the same scenarios without an interface, and Debug builds of the apps answer the same introspection requests over a local socket.

For now the app has an initial two-screen scenario: a list of notes with a field for a new note (`notes`) and a note screen with deletion (`note`). Notes are stored locally: in a JSON file, or in `localStorage` in the browser.

| Layer | Where |
| --- | --- |
| Core: screens, actions, navigation, dependency contracts | `core/Sources/AppCore` |
| Introspection | `core/Sources/AppIntrospection`, `core/Sources/IntrospectionKit`, `core/Sources/ReflexJSON` |
| File storage | `core/Sources/AppStorage` |
| Headless CLI | `core/Sources/ReflexCLI` |
| Scenario tests | `tests` |

| Platform | Interface | Directory | Debug port |
| --- | --- | --- | --- |
<!-- reflex:if ios -->
| iOS 26+ | UIKit | `apple/iOS` | `7331` |
<!-- reflex:end -->
<!-- reflex:if android -->
| Android | Jetpack Compose, core via swift-java | `android` | `7332` |
<!-- reflex:end -->
<!-- reflex:if macos -->
| macOS 26+ | AppKit | `apple/macOS` | `7333` |
<!-- reflex:end -->
<!-- reflex:if web -->
| Web | ElementaryUI, Embedded Swift in Wasm | `web` | `7334` via `tools/web_host.py` |
<!-- reflex:end -->
<!-- reflex:if linux -->
| Linux | GTK 4 via SwiftCrossUI | `desktop` | `7335` |
<!-- reflex:end -->
<!-- reflex:if windows -->
| Windows | WinUI 3 via SwiftCrossUI | `desktop` | `7336` |
<!-- reflex:end -->

The architecture, contracts and rules are described in the Reflex skill: `references/architecture.md` in the Reflex repository. For agents: `AGENTS.md`.

## How it works

Each screen is a ViewModel in `AppCore` with a public read-only `state`, typed `Action` values and a single entry point, `send(action:)`. Every state change goes through a private `update`: both the screen's actions and the results of dependency work. Core gets storage, network and other external services through protocols in `AppDependencies`, and the hosts pass in the implementations.

`AppNavigator` owns navigation: the root `notes` screen and the `stack` of routes above it. The host shows exactly this stack and reports the system back gesture with the `goBack` action. After a note is deleted, Core closes its screen itself.

Introspection finds the active screen: the top of the stack, or `notes`. The reply contains the screen name, its state and the available actions: the screen's own actions first, then the actions the navigator explicitly gave it (`goBack` while the stack is not empty).

## Swift settings

The core and all hosts are built with the latest Swift from the installed Xcode, in the Swift 6 language mode with `SWIFT_STRICT_CONCURRENCY = complete`. `NonisolatedNonsendingByDefault` and `InferIsolatedConformances` are enabled, and warnings are treated as errors. These settings must not be relaxed in any target: library limitations are worked around in code.
<!-- reflex:if android -->

Android needs a swift.org toolchain of the same version as Xcode's and the Swift SDK for Android: the SDK works only with that toolchain.
<!-- reflex:end -->
<!-- reflex:if web -->

Web needs a swift.org toolchain of the same version as Xcode's and the Swift SDK for Wasm: the SDK works only with that toolchain.
<!-- reflex:end -->

## Checking behavior

`tests/expected` holds the expected reply for every step of the scenarios in `tests/test_behavior.py`. The test first checks the expected replies themselves, then drives each selected host through the same steps and compares every reply in full. The `REFLEX_HOSTS` variable selects the hosts, comma-separated: `cli` by default, any host from `LIVE_PORTS` in `tools/reflex.py`, or `local` for the CLI and every host that runs on a Mac. The CLI is checked only if it is in the list. Before each scenario the app is relaunched with debug options: open the socket, restore the initial notes, reject the next N saves.

```sh
swift build --package-path core
swift test --package-path core
python3 -m unittest tests.test_behavior -v
```

On macOS the headless process runs under Seatbelt: any network operation terminates it.
<!-- reflex:if windows -->
Linux and Windows in CI have no Seatbelt, so there the test runs with `REFLEX_UNSANDBOXED=1`.
<!-- reflex:end -->
<!-- reflex:unless windows -->
Linux in CI has no Seatbelt, so there the test runs with `REFLEX_UNSANDBOXED=1`.
<!-- reflex:end -->

After changing behavior, rewrite the expected replies from the CLI and review the diff. The checks in `ExpectedReplies` run for new files too.

```sh
REFLEX_UPDATE_EXPECTED=1 python3 -m unittest tests.test_behavior
git diff tests/expected
```

To walk through a scenario by hand, run `tools/reflex.py cli`. Each request line gets one reply line, and the state lasts until the end of the session.

```sh
tools/reflex.py cli <<'JSON'
{"command":"ls"}
{"command":"run","action":"setDraft","input":{"text":"Buy milk"}}
{"command":"run","action":"add"}
{"command":"run","action":"openNote","input":{"id":"3"}}
{"command":"run","action":"delete"}
JSON
```

A request error returns `ok: false` and `error.code`: `invalid_request`, `unknown_action` or `invalid_input`. Domain errors, such as a failed save, show up in `screen.state.error`, and the request gets `ok: true`.

Before reporting, run the scenarios in one go on the CLI and every host that starts on this Mac:

```sh
REFLEX_HOSTS=local python3 -m unittest tests.test_behavior
```
<!-- reflex:if ios -->

If several simulators are booted, add `REFLEX_SIMULATOR=<UDID>`.
<!-- reflex:end -->

## Apps

Debug builds accept debug options and open an introspection socket on `127.0.0.1`. The socket takes one request per connection and answers on the main thread, so an action from `run` shows up on screen right away. Release builds have neither the socket nor the options.

Launch options: `--reflex-debug` opens the socket, `--reflex-reset` restores the initial notes, `--reflex-save-failures N` rejects the next N saves.
<!-- reflex:if android -->
On Android these are the intent extras `reflex_debug`, `reflex_reset` and `reflex_save_failures`.
<!-- reflex:end -->
<!-- reflex:if web -->
On the Web these are URL parameters: `?reflex-debug&reflex-reset&reflex-save-failures=N`.
<!-- reflex:end -->

```sh
tools/reflex.py <host> ls
tools/reflex.py <host> run openNote '{"id":"1"}'
```
<!-- reflex:if ios macos -->

### Xcode project

The `apple/Starter.xcodeproj` project is generated from `apple/project.yml` by `xcodegen` (run it in `apple` after changing `project.yml` or adding files).
<!-- reflex:if ios -->

#### iOS

The `Starter-iOS` scheme is a modern UIKit app for iOS 26: a list on `UICollectionView` with a compositional layout and a diffable data source, glass buttons on `UIButton.Configuration`, and a Liquid Glass field for a new note above the keyboard. Screens update in `updateProperties()`, where UIKit tracks `@Observable` by itself. The keyboard is dismissed by tapping the background and by scrolling the list.

```sh
xcrun simctl create "Starter iPhone 17" "iPhone 17"     # prints the UDID
xcrun simctl boot <UDID>
xcodebuild -project apple/Starter.xcodeproj -scheme Starter-iOS -destination 'platform=iOS Simulator,id=<UDID>' -derivedDataPath apple/build build
xcrun simctl install <UDID> apple/build/Build/Products/Debug-iphonesimulator/Starter.app
REFLEX_SIMULATOR=<UDID> REFLEX_HOSTS=ios python3 -m unittest tests.test_behavior
```

The simulator shares the Mac's network, so port `7331` is reachable directly. A dedicated simulator doesn't get mixed up with other booted ones, and `REFLEX_SIMULATOR` points the tests at it. Tests are not run on the owner's iPhone; after changes to the iOS app, a Release build goes onto the connected iPhone:

```sh
xcodebuild -project apple/Starter.xcodeproj -scheme Starter-iOS -configuration Release -destination 'generic/platform=iOS' -derivedDataPath apple/build -allowProvisioningUpdates build
xcrun devicectl list devices
xcrun devicectl device install app --device <UDID> apple/build/Build/Products/Release-iphoneos/Starter.app
```
<!-- reflex:end -->
<!-- reflex:if macos -->

#### macOS

The `Starter-macOS` scheme is an AppKit app for macOS 26: `NSSplitViewController`, the notes in a sidebar on `NSTableView` with a diffable data source, the note in the main pane, and glass buttons.

```sh
xcodebuild -project apple/Starter.xcodeproj -scheme Starter-macOS -derivedDataPath apple/build build
REFLEX_HOSTS=macos python3 -m unittest tests.test_behavior
```
<!-- reflex:end -->
<!-- reflex:end -->
<!-- reflex:if android -->

### Android

`android/bridge` is both a Swift package and an Android library. The jextract plugin from swift-java generates Java classes for `AppSession` in JNI mode, and Gradle builds the shared libraries with the Swift SDK for Android and packs them into the APK together with the Swift runtime. Compose reads the screen state from Swift after every action. The core is isolated to the main actor, so Kotlin calls it only on the main thread. The keyboard is dismissed by tapping the background and by scrolling the list.

You need the toolchain and the Swift SDK for Android from swift.org, NDK r30, JDK 17 and Android SDK 36. Once, link the NDK to the SDK and publish SwiftKitCore to the local Maven repository (this step needs JDK 25):

```sh
cd ~/Library/org.swift.swiftpm/swift-sdks/swift-6.4.2-RELEASE_android.artifactbundle/swift-android
ANDROID_NDK_HOME=~/Library/Android/sdk/ndk/30.0.16248370 ./scripts/setup-android-sdk.sh
cd -
swift package --package-path android/bridge resolve
JAVA_HOME=/path/to/jdk-25 android/bridge/.build/checkouts/swift-java/gradlew \
  --project-dir android/bridge/.build/checkouts/swift-java :SwiftKitCore:publishToMavenLocal
```

```sh
JAVA_HOME=/path/to/jdk-17 ANDROID_HOME=~/Library/Android/sdk ./android/gradlew -p android :app:assembleDebug
~/Library/Android/sdk/platform-tools/adb install -r android/app/build/outputs/apk/debug/app-debug.apk
REFLEX_HOSTS=android python3 -m unittest tests.test_behavior
```

The `arm64-v8a` ABI is built by default. Set other ABIs with `-Preflex.abis=arm64-v8a,x86_64`, the toolchain path with `-Preflex.swift` and the SDK path with `-Preflex.swiftSdk`.
<!-- reflex:end -->
<!-- reflex:if web -->

### Web

The whole interface is written in Swift with ElementaryUI and built with the Swift SDK for Embedded Wasm. TypeScript only starts the module, dismisses the keyboard on a background tap and on scrolling, presses the back button on Esc and, in a Debug build, relays introspection requests. A page can't listen on a socket, so `tools/web_host.py` serves the Debug build at `http://127.0.0.1:8734/?reflex-debug` and relays requests to it from port `7334`. The test opens the page in headless Chromium through Playwright. The first build takes 10–15 minutes: SwiftPM builds swift-syntax for the ElementaryUI macros.

```sh
cd web && npm install && npx playwright install chromium
PATH=~/Library/Developer/Toolchains/swift-6.4.2-RELEASE.xctoolchain/usr/bin:$PATH npm run build:debug
cd .. && REFLEX_HOSTS=web python3 -m unittest tests.test_behavior
```

`npm run build` builds Release into `web/dist`.
<!-- reflex:end -->
<!-- reflex:if linux windows -->

<!-- reflex:if linux -->
<!-- reflex:if windows -->
### Linux and Windows

`desktop` is a single interface codebase on SwiftCrossUI: GTK 4 on Linux and WinUI 3 on Windows.
<!-- reflex:end -->
<!-- reflex:unless windows -->
### Linux

`desktop` is the interface on SwiftCrossUI with GTK 4.
<!-- reflex:end -->
<!-- reflex:end -->
<!-- reflex:unless linux -->
### Windows

`desktop` is the interface on SwiftCrossUI with WinUI 3.
<!-- reflex:end -->
The backend is set explicitly because SwiftPM 6.4 builds the `DefaultBackend` dependencies for all platforms at once.
<!-- reflex:if linux -->
On macOS the same code runs with GTK from Homebrew and listens on port `7335`, like Linux.

```sh
brew install gtk4
SCUI_DEFAULT_BACKEND=GtkBackend swift build --package-path desktop
REFLEX_HOSTS=linux python3 -m unittest tests.test_behavior
```
<!-- reflex:end -->
<!-- reflex:if windows -->

Windows needs Swift for Windows of the same version and Windows App Runtime 1.5:

```powershell
$env:SCUI_DEFAULT_BACKEND = "WinUIBackend"
swift build --package-path desktop
$env:REFLEX_HOSTS = "windows"; $env:REFLEX_UNSANDBOXED = "1"; python -m unittest tests.test_behavior
```
<!-- reflex:end -->
<!-- reflex:end -->

## CI

`.github/workflows/ci.yml` on `ubuntu-latest` builds and tests the core and runs the scenarios through the CLI.
<!-- reflex:if linux -->
It also builds the GTK host, runs the scenarios against the live app on a virtual display and saves screenshots as artifacts.
<!-- reflex:end -->
<!-- reflex:if windows -->
A job on `windows-latest` does the same for the WinUI host.
<!-- reflex:end -->
<!-- reflex:if ios macos android web -->
The other platforms are checked locally on a Mac.
<!-- reflex:end -->
macOS runners are not used: CI minutes on private repositories are limited. Changes only to Markdown and `docs` don't trigger CI.
