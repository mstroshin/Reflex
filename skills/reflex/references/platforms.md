# Platforms: building, running, adding and removing

Run the commands from the app's root. `<Name>` is the app's name and `<bundle>` its bundle ID. The ports are given for `--port-base 7331`. With a different base, every port is shifted by the same amount: the debug ports are in `LIVE_PORTS` in `tools/reflex.py`, and the Web page port (8734 + the shift) is in `Browser.http_port` in `tests/hosts.py`.

Before launching, check that the app's ports are free: `lsof -nP -iTCP -sTCP:LISTEN | grep -E ':(<ports>)'`. If someone else's app answers, the tests will talk to it.

## Tools on the Mac

| What | For | Check |
| --- | --- | --- |
| Xcode with the latest Swift | Core, CLI, iOS, macOS | `swift --version` |
| `xcodegen` | the Xcode project from `apple/project.yml` | `which xcodegen` |
| A swift.org toolchain of the same version as Xcode's | Android and Web | `ls ~/Library/Developer/Toolchains` |
| Swift SDKs for Android and for Wasm (`wasm-embedded`) | Android and Web | `swift sdk list` |
| Android SDK 36, NDK r30, JDK 17, an emulator | Android | `~/Library/Android/sdk/emulator/emulator -list-avds` |
| Node.js and Playwright Chromium | Web | `npx playwright --version` in `web` |
| GTK 4 from Homebrew | the Linux host on the Mac | `brew list gtk4` |

The one-time Android setup (the NDK for the SDK and SwiftKitCore in the local Maven repository) is described in the app's README.

## Core and CLI

```sh
swift build --package-path core
swift test --package-path core
python3 -m unittest tests.test_behavior -v
```

## iOS

Tests run only on a simulator. Use a dedicated simulator so you don't get in the way of other agents and apps: simulators share the Mac's network, and someone else's app on port 7331 would answer instead of yours.

```sh
xcrun simctl create "<Name> iPhone 17" "iPhone 17"     # prints the UDID
xcrun simctl boot <UDID>
(cd apple && xcodegen)
xcodebuild -project apple/<Name>.xcodeproj -scheme <Name>-iOS -destination 'platform=iOS Simulator,id=<UDID>' -derivedDataPath apple/build build
xcrun simctl install <UDID> apple/build/Build/Products/Debug-iphonesimulator/<Name>.app
REFLEX_SIMULATOR=<UDID> REFLEX_HOSTS=ios python3 -m unittest tests.test_behavior
```

Manual launch and a screenshot:

```sh
xcrun simctl launch <UDID> <bundle> --reflex-debug --reflex-reset
tools/reflex.py ios run openNote '{"id":"1"}'
xcrun simctl io <UDID> screenshot /tmp/ios-note.png
```

iOS and macOS build into the shared `apple/build`: run their builds one after the other, not in parallel.

When you're done, delete your simulator: `xcrun simctl shutdown <UDID> && xcrun simctl delete <UDID>`.

### Release on the owner's iPhone

Installation only, no tests. Do it after changes to the iOS app if the iPhone is connected:

```sh
xcrun devicectl list devices      # a physical iPhone, not a simulator: connected or available (paired)
xcodebuild -project apple/<Name>.xcodeproj -scheme <Name>-iOS -configuration Release -destination 'generic/platform=iOS' -derivedDataPath apple/build -allowProvisioningUpdates build
xcrun devicectl device install app --device <UDID> apple/build/Build/Products/Release-iphoneos/<Name>.app
```

Installation works in both states. If the iPhone isn't listed, is `unavailable` or signing fails, say so in the report.

## macOS

```sh
xcodebuild -project apple/<Name>.xcodeproj -scheme <Name>-macOS -derivedDataPath apple/build build
REFLEX_HOSTS=macos python3 -m unittest tests.test_behavior
```

Manual launch and a window screenshot:

```sh
apple/build/Build/Products/Debug/<Name>.app/Contents/MacOS/<Name> --reflex-debug --reflex-reset & APP_PID=$!
tools/reflex.py macos run openNote '{"id":"1"}'
OWNER=<Name>
WINDOW=$(swift -e 'import CoreGraphics
let owner = CommandLine.arguments[1]
let windows = CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as? [[String: Any]] ?? []
if let w = windows.first(where: { $0[kCGWindowOwnerName as String] as? String == owner }) { print(w[kCGWindowNumber as String]!) }' "$OWNER")
screencapture -o -x -l "$WINDOW" /tmp/macos-note.png
kill $APP_PID
```

Stop the app by the saved PID: a forgotten process holds the port, and the next scenario run fails with `another app still answers`. An app launched from the terminal doesn't come to the front, so its active buttons look inactive on the screenshot. If that matters, launch it with `open -n apple/build/Build/Products/Debug/<Name>.app --args --reflex-debug --reflex-reset` and stop it with `pkill -f '<Name>.app/Contents/MacOS/<Name>'`.

## Android

`adb` is often missing from `PATH`. The tests find it in `ANDROID_HOME` or `~/Library/Android/sdk` on their own, and the commands below keep it in a variable:

```sh
ADB=~/Library/Android/sdk/platform-tools/adb
~/Library/Android/sdk/emulator/emulator -list-avds
~/Library/Android/sdk/emulator/emulator -avd <AVD> -no-window -no-audio -no-boot-anim &
$ADB wait-for-device
JAVA_HOME=<JDK 17> ANDROID_HOME=~/Library/Android/sdk ./android/gradlew -p android :app:assembleDebug
$ADB install -r android/app/build/outputs/apk/debug/app-debug.apk
REFLEX_HOSTS=android python3 -m unittest tests.test_behavior
```

On a Mac with Apple silicon the emulator is `arm64-v8a`, which is the default ABI. For an x86_64 emulator, add `-Preflex.abis=x86_64`. JDK 17 from Homebrew: `/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home`. Screenshot: `$ADB exec-out screencap -p > /tmp/android.png`. Taps and scrolling to check the keyboard: `$ADB shell input tap X Y`, `$ADB shell input swipe X1 Y1 X2 Y2`; whether the keyboard is shown: `$ADB shell dumpsys input_method | grep mInputShown`.

If another agent already started the emulator, use it and don't stop it. If several devices are connected, set `ANDROID_SERIAL=emulator-5554`: both `adb` and the tests read it. When you're done, remove your port forward and the app:

```sh
$ADB forward --remove tcp:<android port>
$ADB uninstall <bundle>
```

## Web

```sh
cd web && npm install && npx playwright install chromium
PATH=~/Library/Developer/Toolchains/swift-6.4.2-RELEASE.xctoolchain/usr/bin:$PATH npm run build:debug
cd .. && REFLEX_HOSTS=web python3 -m unittest tests.test_behavior
```

The toolchain version in `PATH` matches the version of the Swift SDK for Wasm. The first build takes 10–15 minutes with almost no output: SwiftPM builds swift-syntax for the ElementaryUI macros. Run it in the background. If you changed Core meanwhile and the build failed at the end, just run it again: later builds take seconds.

Manual launch: `tools/web_host.py` serves the page, and `node web/scripts/browser.mjs "http://127.0.0.1:8734/?reflex-debug&reflex-reset"` opens it in headless Chromium. The script reads commands from stdin and answers `ok` or `error: …` to each:

| Command | What it does |
| --- | --- |
| `screenshot PATH` | a screenshot of the page |
| `click SELECTOR` | a click, for example `click button.back` |
| `fill SELECTOR TEXT` | types text into a field |
| `press KEY` | a key press, for example `press Escape` |

The page is easiest to drive from Python: `host = tests.hosts.make_host("web")`, `host.start(0)`, requests through `tools.reflex.request_live(host.port, ...)`, browser commands as lines written to `host.page.stdin` with the answer read from `host.page.stdout`, and `host.stop()` and `host.relay.terminate()` at the end.

## Linux and Windows

In CI. Locally on the Mac, the GTK host builds and runs the same scenarios as on Linux:

```sh
brew install gtk4
SCUI_DEFAULT_BACKEND=GtkBackend swift build --package-path desktop
REFLEX_HOSTS=linux python3 -m unittest tests.test_behavior
```

Manual launch and a window screenshot on the Mac. The build path depends on the SwiftPM version, so `built_product` finds it. The window belongs to the `AppDesktop` process:

```sh
APP=$(python3 -c 'from tools.reflex import built_product; print(built_product("desktop", "AppDesktop", "REFLEX_DESKTOP"))')
"$APP" --reflex-debug --reflex-reset & APP_PID=$!
tools/reflex.py linux run openNote '{"id":"1"}'
```

Then capture the window with the command from the macOS section using `OWNER=AppDesktop`, and run `kill $APP_PID`. In CI, `tools/screenshot.py` takes the Linux and Windows screenshots; it doesn't work on the Mac. The linker warns that the GTK libraries from Homebrew were built for a newer macOS: these aren't Swift warnings, and the "warnings are errors" rule doesn't apply to them.

Windows builds only on Windows: `$env:SCUI_DEFAULT_BACKEND = "WinUIBackend"; swift build --package-path desktop`. Look at the result in CI: the `windows` job and the `windows-screenshots` artifact.

## Adding a platform

The platform's code comes from a reference app that the generator creates with the same name, bundle ID and port base.

1. Create the reference in a temporary directory with the existing platforms plus the new one:

   ```sh
   python3 <skill>/scripts/new_app.py <Name> --bundle-id <bundle> --port-base <base> --platforms <all of the app's platforms>,<new one> --dest "$TMPDIR/<Name>-reference" --no-git
   ```

2. Copy the platform's directories:

   | Platform | Directories |
   | --- | --- |
   | iOS | `apple/iOS`, or all of `apple` if there is no `apple` yet |
   | macOS | `apple/macOS`, or all of `apple` if there is no `apple` yet |
   | Android | `android` |
   | Web | `web`, `tools/web_host.py` |
   | Linux, Windows | `desktop`, `tools/screenshot.py` (if `desktop` already exists, it is shared) |

3. Bring the new platform's blocks into the shared files. Compare each of the app's files with the reference and take only the `reflex:if` blocks with the new platform. Don't overwrite the app's own changes:

   ```sh
   for f in tests/hosts.py tools/reflex.py tools/screenshot.py .github/workflows/ci.yml .gitignore apple/project.yml desktop/Package.swift README.md AGENTS.md; do
     diff -u "$f" "$TMPDIR/<Name>-reference/$f"
   done
   ```

4. The reference shows Starter's screens. Keep the host's skeleton: startup, dependencies, the debug socket, the mapping of routes to screens. Rewrite the screens for the app's current Core following [add-feature.md](add-feature.md). Build `AppDependencies` the same way as in the other hosts.
5. Build the new host, run the scenarios on it and on the CLI, and take screenshots. For iOS and macOS, run `xcodegen` first.
6. Delete the reference.

## Removing a platform

1. Delete the platform's directories from the table above. `apple` and `desktop` are shared: delete them entirely only if both of their platforms go.
2. Find the platform's blocks:

   ```sh
   grep -rn "reflex:if" --include='*' . | grep -w <platform>
   ```

   Delete a block for this platform alone together with its markers. In a block for several platforms, remove the platform's name from the marker.
3. Check the places without markers: README tables and sections, `AGENTS.md` lines, the CI job. A comparison with a reference without this platform shows what else to change. For example, without Linux the `linux` CI job is called `Linux · Core and CLI` and installs Python itself.
4. `grep -rni <platform> .` no longer finds anything except conditional compilation such as `#if os(Windows)`. Build Core and run the scenarios on the CLI and the remaining hosts.
