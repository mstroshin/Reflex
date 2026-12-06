# The Reflex architecture

One Swift core describes the app's behavior: the screens, their state, user actions, navigation and the contracts of external dependencies. The host on each platform shows the core's state with the platform's native tools and passes user input to the core. The same core runs without an interface in a headless CLI, and Debug builds of the apps answer the same JSON introspection requests over a local socket. That is why one scenario checks the behavior on every platform, and an agent can drive any app without a screen. It is based on [Shopify's Reflex architecture](https://shopify.engineering/reflex).

The reference implementation is the `assets/template` template in this skill. It is the Starter app that the generator turns into new apps. The paths below are given for an app created by the generator. The Reflex repository the skill is installed from also has a second example with a longer scenario, `examples/inventory`; it isn't needed for the work.

## Layers

| Layer | Where | What it holds | Depends on |
| --- | --- | --- | --- |
| Core | `core/Sources/AppCore` | screen ViewModels, `AppNavigator`, domain models, dependency protocols | the Swift standard library only |
| Introspection | `core/Sources/AppIntrospection`, `IntrospectionKit`, `ReflexJSON` | the JSON projection of screens, action descriptions, the request protocol, test wrappers for dependencies | Core |
| Adapters | `core/Sources/AppStorage`, the hosts | dependency implementations: a file, `localStorage`, the network, system services | Core, Foundation where available |
| Headless CLI | `core/Sources/ReflexCLI` | Core with fixtures, NDJSON over stdin and stdout | Core, introspection |
| Hosts | `apple`, `android`, `desktop`, `web` | the native interface, Core assembled with real dependencies, the debug socket | Core, introspection, adapters |
| Tests | `core/Tests`, `tests` | Core unit tests, scenarios over the introspection protocol | the CLI, debug sockets |

Dependencies go only from the top of the table down. Core knows nothing about the hosts, introspection or Foundation. Introspection knows nothing about the hosts. A host makes no behavior decisions.

Core is always written without Foundation, even when the Web isn't chosen: that way the platform can be added later without rewriting the core. The core also builds for Embedded Swift (the Web), so the restrictions from the "Embedded Swift" section apply to it.

## Core

### A screen is a ViewModel

```swift
@MainActor
#if canImport(Observation)
@Observable
#endif
public final class NoteViewModel {
    public struct State: Equatable, Sendable {
        public fileprivate(set) var note: Note
        public fileprivate(set) var error: String?
    }

    public enum Action: Sendable {
        case delete
    }

    private enum Message {
        case viewAction(Action)
        case deleted
        case deleteFailed
    }

    private enum Effect {
        case delete(Note.ID)
    }

    public private(set) var state: State

    public func send(action: Action) {
        guard let effect = update(state: &state, message: .viewAction(action)) else { return }
        // Runs the effect and feeds its result back into update as a Message.
    }

    private func update(state: inout State, message: Message) -> Effect? {
        switch message {
        case .viewAction(.delete): return .delete(state.note.id)
        case .deleted: state.error = nil
        case .deleteFailed: state.error = "Couldn’t delete the note. Try again."
        }
        return nil
    }
}
```

- **`state`** is a value struct, `Equatable` and `Sendable`, read-only from outside. It holds everything the screen shows and introspection sees: data, drafts of input fields, derived flags such as `canAdd`, errors as ready-made text. The host computes nothing from the state except formatting.
- **`Action`** is a public `enum`, `Sendable`, with one case per user intent and typed arguments. Case names match the action names in introspection.
- **`send(action:)`** is the screen's only public entry point.
- **`update(state:message:) -> Effect?`** is private and the only place where the state changes. It does nothing itself: it doesn't write to disk, go to the network or call callbacks. Validation and restrictions live in it: for example, `add` with an empty draft changes nothing.
- **`Message`** is private: `viewAction(Action)` and the results of effects. An effect's result never becomes a public action.
- **`Effect`** is a private description of work: storage, the network, a move to another screen. An effect runs outside `update`, and its result goes back into `update` as a `Message`.
- Domain errors sit in `state.error` as ready-made text for the user. The texts live in Core, so every platform shows the same thing.
- Core also prepares text that depends on values: plural forms ("1 note", "2 notes") and labels with numbers. The host doesn't inflect words or assemble phrases.
- A confirmation of a dangerous action is Core state too: the `clearAll` action moves the screen into `confirmingClear`, and `confirmClear` and `cancelClear` end it. The host shows a system dialog while that state is present and sends the answer as an action. That way the confirmation is visible in introspection and checked by a scenario.
- All of Core is isolated to `@MainActor`. `@Observable` sits under `#if canImport(Observation)` because Embedded Swift has no Observation.

### Navigation

`AppNavigator` owns navigation:

- the root screen (`notes`), created lazily and marked `@ObservationIgnored`;
- `stack: [Route]`, the screens above the root, read-only from outside;
- `enum Route` with a ViewModel as the associated value and an `id: ObjectIdentifier` of that ViewModel. By the `id` the host recognizes a screen it already shows;
- `enum Action { case goBack }` and `send(action:)`;
- the lifetime of child ViewModels: the navigator creates them with all their dependencies and callbacks and releases them when it removes the route.

A screen asks to move through an effect: the ViewModel calls a callback it got from the navigator (`open: callback(self) { $0.open($1) }`). The navigator alone decides what to open and what to close: for example, after a note is deleted it removes the note's screen and tells the list. The host shows exactly `stack` and reports the system back action (a button, a gesture, Esc, `BackHandler`) with the `goBack` action. A host never adds or removes screens itself.

`callback(owner, body)` holds the owner weakly, and strongly in Embedded Swift: there is no `weak` there, and the Web creates one `AppModel` for the whole lifetime of the page.

Modals, tabs and panels are navigator state too: `sheet: Route?`, `tab: Tab`. The navigator passes actions such as `dismiss` or `selectTab` to introspection.

### Dependencies

Core gets everything external through protocols: storage, the network, time, identifier generators, system services. The protocols are declared in Core, `@MainActor` and `AnyObject`, and gathered in `AppDependencies`, which is passed to `AppModel(dependencies:)`. The implementations live outside Core:

| Implementation | Where | Used by |
| --- | --- | --- |
| `FileNoteStore` | `core/Sources/AppStorage` | hosts with a file system and Foundation |
| `BrowserNoteStore` | `web/Sources/AppWeb` | the Web, `localStorage` |
| `FixtureStore` | `core/Sources/ReflexCLI` | the headless CLI, fixture data in memory |
| `SaveFailureInjector` | `core/Sources/AppIntrospection` | a wrapper for Debug builds and the CLI: rejects the next N saves |

Everything that affects an introspection reply must be deterministic in the CLI: time, identifiers, randomness. So these are passed in as dependencies too, and the CLI substitutes fixed values. In the template, a new note's identifier is the largest numeric one plus one.

### Effects

In the template all effects are synchronous: the store answers right away, and the introspection reply after `run` already contains the result. The first asynchronous dependency, such as the network, changes three things:

1. The protocol method becomes `async throws`. The ViewModel starts it in `Task { @MainActor in ... }`, keeps the task and passes the result to `update` as a `Message`. The state gains a pending flag (`isLoading`), and a stale result is dropped by a request identifier or by cancelling the task.
2. Hosts that copy the state after every action (Android, the Web, SwiftCrossUI) must learn about a late change. Add a change signal to Core: `AppModel` keeps a list of observers, the ViewModel notifies them after every `update` from an effect, and the host subscribes and refreshes its copy. UIKit and AppKit see changes through Observation and don't use the signal.
3. The introspection reply must be deterministic. Either the CLI and Debug builds get a dependency that answers synchronously, or the scenario polls `ls` until the pending state is gone. The second way needs support for waiting in `tests/test_behavior.py`.

### Embedded Swift

The Web builds Core in Embedded Swift for Wasm. Core can't use:

- Foundation: strings are processed through `unicodeScalars`, like `trimmingWhitespace` in the template;
- `Codable`: the models have it only under `#if !hasFeature(Embedded)`, and only the storage adapters need it;
- key paths: write `map { $0.json }`, not `map(\.json)`;
- `weak`: use `callback`;
- Observation: only under `#if canImport(Observation)`.

`swift build --package-path web` builds Core in Embedded mode and shows a violation right away.

## Introspection

Introspection describes a tree of nodes: `app` → `navigator` → the focused screen. An `IntrospectionNode` sets the name, the JSON projection of the state, its own actions, the actions the node passes to its descendants (`inheritedActions`) and a child node. The focus is the deepest node. The list of actions in a reply: the focused screen's actions first, then the actions passed down by its ancestors, from the nearest to the root. When names collide, the first one wins. The navigator passes `goBack` only while the stack is not empty.

The state projection lists its fields explicitly. An optional field without a value is left out rather than written as `null`. Key order doesn't matter: the tests compare JSON objects.

Action descriptions from `IntrospectionKit`:

| Description | Input | Schema |
| --- | --- | --- |
| `IntrospectionAction("add", title:) { ... }` | no input | none; any `input` is an error |
| `.text("setDraft", title:, field: "text") { ... }` | one string | `{"text": string}` |
| `.integer("setQuantity", title:, field: "quantity") { ... }` | one integer in the `Int32` range | `{"quantity": integer}` |

Each description publishes an `inputSchema` with `additionalProperties: false` and checks the input against that schema itself. An action with several fields needs a new description in `IntrospectionKit` on the same model: one function defines both the schema and the parsing.

### Protocol

One request line, one reply line (NDJSON).

```json
{"command":"ls"}
{"command":"run","action":"openNote","input":{"id":"1"}}
{"command":"run","action":"add"}
```

The reply contains the focused screen after the action has run:

```json
{"ok":true,"screen":{"name":"note","state":{"note":{"id":"1","text":"Plan the first screen"}},"actions":[{"name":"delete","title":"Delete the note"},{"name":"goBack","title":"Go back"}]}}
```

A request error returns `ok: false`, `error.code`, `error.message` and the current screen:

| Code | When |
| --- | --- |
| `invalid_request` | not JSON, an unknown command, extra request fields, an empty action name |
| `unknown_action` | neither the focused screen nor its ancestors have the action |
| `invalid_input` | the input doesn't match the action's schema |

A domain error, such as a failed save, is `ok: true` with `screen.state.error`.

A single function, `AppModel.introspectionReply()`, builds the reply. Both the CLI and every host's debug socket call it, so all hosts answer the same way.

### Debug socket

Debug builds listen on `127.0.0.1`. A connection carries one request and one reply. The request runs on the main thread with the same `AppModel` the interface shows, so an action from `run` shows up on screen right away. Release builds have neither the socket nor the launch options: `#if DEBUG` in Swift, the `debug` source set on Android, the `REFLEX_DEBUG` flag in the Web Debug build.

| Platform | Port | How |
| --- | --- | --- |
| iOS | 7331 | the simulator shares the Mac's network |
| Android | 7332 | `adb forward tcp:7332 tcp:7332` |
| macOS | 7333 | directly |
| Web | 7334 | `tools/web_host.py` listens on the port and passes the request to the page by long polling |
| Linux | 7335 | directly; GTK on the Mac listens on the same port |
| Windows | 7336 | directly |

The generator shifts all ports with the `--port-base` option so that two apps can run at the same time.

Launch options for Debug builds:

| What | iOS, macOS, Linux, Windows | Android, intent extras | Web, URL parameter |
| --- | --- | --- | --- |
| Open the socket | `--reflex-debug` | `reflex_debug` | `reflex-debug` |
| Restore the initial data | `--reflex-reset` | `reflex_reset` | `reflex-reset` |
| Reject N saves | `--reflex-save-failures N` | `reflex_save_failures` | `reflex-save-failures=N` |

A new test wrapper for a dependency, such as "network unavailable", needs its own option on every host and a field in the CLI fixture.

## Hosts

Rules shared by all platforms:

- A host creates one `AppModel` per process (per page on the Web) with real dependencies.
- A host reads `state` and sends an `Action` through `send`. A host has no validation, rules, navigation decisions or error texts.
- A host shows exactly the navigator's stack and sends the system back action as `goBack`.
- Only view state lives in a host: focus, scroll position, animations. An input field sends every change to Core (`setDraft`) and doesn't overwrite text that already matches `state`, so as not to move the cursor.
- A Debug build opens the socket when given the launch option and refreshes the screen after every request.
- A shown keyboard is dismissed by tapping the background and, on screens with a list or a chat, also by scrolling.
- A new route is added to the single function that maps routes to screens. In every host it is marked with the comment "Add a case here for every new route".

### iOS (`apple/iOS`)

iOS 26 and later, UIKit only, no SwiftUI.

- A screen updates in `updateProperties()`: UIKit 26 tracks the `@Observable` properties read in this method and calls it again when they change.
- Lists are `UICollectionView` with a compositional layout (`UICollectionLayoutListConfiguration`) and `UICollectionViewDiffableDataSource`. `UITableView` and manual `reloadData` are not used.
- Buttons are `UIButton.Configuration`: `.prominentGlass()`, `.glass()` and other system styles. The navigation bar has `UIBarButtonItem`s, which iOS 26 draws on glass by itself.
- Liquid Glass appears only where UIKit provides it as system behavior: navigation bars, glass buttons, `UIGlassEffect` for floating panels. There are no home-made imitations of glass.
- `AppNavigationController` maps `navigator.stack` to view controllers by `routeID` and calls `setViewControllers`, and in `didShow` it sends `goBack` if the user went back with a gesture or the button.
- Keyboard: `keyboardDismissMode = .interactive` for lists and `.onDrag` for scrolling screens, a background tap dismisses the keyboard (`KeyboardDismissal` in `AppDelegate.swift`), and input fields are pinned to `keyboardLayoutGuide`.

### macOS (`apple/macOS`)

macOS 26 and later, AppKit only: no SwiftUI and no Catalyst.

- `NSSplitViewController`: the root screen in the sidebar, the top of the stack in the main pane. The sidebar stays available while another screen is open, so Core itself keeps the root data shown by the open screen up to date.
- Lists are `NSTableView` with `NSTableViewDiffableDataSource`.
- `trackChanges` (`TrackChanges.swift`), built on `withObservationTracking`, tracks changes.
- Glass buttons (`bezelStyle = .glass`), a toolbar, keyboard shortcuts: Esc sends `goBack`.
- App Sandbox with the `network.server` entitlement for the debug socket.

### Android (`android`)

Jetpack Compose, with the Swift Core through swift-java.

- `android/bridge` is both a Swift package and an Android library. The jextract plugin in JNI mode generates Java classes for `AppSession`. The class can't be named after the module: jextract gives that name to the module's own class.
- `AppSession` has one method per action and one state snapshot per screen: structs of simple types (`String`, `Int`, `Bool`, arrays, optionals). The methods call Core inside `MainActor.assumeIsolated`, so Kotlin calls them only on the main thread.
- `Core.kt` copies the snapshots into Compose state after every action and every introspection request.
- `MainActivity.kt`: `AppNavigation` shows a screen from the navigation snapshot, and `BackHandler` sends `goBack`.
- Keyboard: `windowSoftInputMode="adjustResize"`, `imePadding` on the input field, and a background tap and list scrolling clear the focus.
- The debug socket is in `src/debug`, with an empty implementation in `src/release`.

### Web (`web`)

ElementaryUI on Embedded Swift in Wasm. The whole interface is in Swift; TypeScript only starts the module, dismisses the keyboard, maps Esc to the back button and, in a Debug build, relays introspection requests.

- ElementaryUI views aren't isolated, so `WebHost` enters the main actor through `onMainActor`. This is the only unsafe spot: `wasm32-unknown-wasip1` has a single thread.
- There is no Observation, so `CoreHost` returns a `Frame`, a copy of the state of all screens, and a `@Reactive Snapshot` redraws the page.
- Storage is `BrowserNoteStore` on `localStorage`.
- Keyboard: a `pointerdown` outside input fields and a `touchmove` clear the focus (`src/main.ts`), and `index.html` sets `interactive-widget=resizes-content`.
- Esc presses the current screen's `button.back` (`src/main.ts`) wherever the focus is.

### Linux and Windows (`desktop`)

One interface codebase on SwiftCrossUI: GTK 4 on Linux, WinUI 3 on Windows. These are each platform's native widgets.

- SwiftCrossUI tracks its own `ObservableObject`s, not Observation, so `DesktopHost` copies the screens' state into `@Published` after every action and request.
- The backend is set explicitly: `SCUI_DEFAULT_BACKEND=GtkBackend` or `WinUIBackend`. SwiftPM 6.4 builds the `DefaultBackend` dependencies for all platforms at once.
- The debug socket is `ReflexDebugServer` on POSIX sockets or Winsock.
- On the Mac the same code runs with GTK from Homebrew and listens on the Linux port.

## Tests

| Level | What | Where it runs |
| --- | --- | --- |
| Core unit tests | `core/Tests`, swift-testing, in-memory dependencies | `swift test --package-path core`: the Mac and CI |
| Expected replies | `ExpectedReplies` in `tests/test_behavior.py`: what must hold in `tests/expected` | together with the scenarios |
| Scenarios on the CLI | `HostReplies` with `REFLEX_HOSTS=cli` | the Mac and CI |
| Scenarios on the apps | `HostReplies` with `REFLEX_HOSTS=local` on the Mac, `linux` and `windows` in CI | the iOS simulator, this Mac, the Android emulator, headless Chromium, GTK on the Mac; CI for Linux and Windows |
| Native behavior | screenshots, the keyboard, gestures, the system back action | the agent itself on the simulator, the emulator and in the browser; CI saves Linux and Windows screenshots |

A scenario (`JOURNEYS`) is the number of saves that must fail and a list of steps: a label and a request. The CLI writes the expected replies (`REFLEX_UPDATE_EXPECTED=1`), the difference is reviewed in `git diff`, and `ExpectedReplies` checks the meaning: which screens, which fields, which errors. Every host goes through the same steps, and every reply is compared with the expected one in full. A live host is relaunched before each scenario with `--reflex-debug --reflex-reset --reflex-save-failures N`.

On macOS the CLI runs under Seatbelt: any network operation terminates the process, even if the app caught the error. Linux and Windows in CI have no Seatbelt, so there the test runs with `REFLEX_UNSANDBOXED=1`.

The agent tests on its own: the CLI always, iOS on a simulator, macOS on this Mac, Android on an emulator, the Web in a headless browser, Linux and Windows in CI. The owner's iPhone is only for the owner's manual checks.

## CI

The app's `.github/workflows/ci.yml`:

- a `linux` job on `ubuntu-latest` in the `swift:6.4.2-noble` container: building and testing Core, the scenarios on the CLI, and, if Linux is chosen, building the GTK host, running the scenarios on it under `xvfb-run` and taking screenshots;
- a `windows` job on `windows-latest` if Windows is chosen: Swift for Windows, building Core, the tests, the scenarios on the CLI, building the WinUI host, the Windows App Runtime, the scenarios and screenshots;
- a `.build` cache keyed by the hash of `Package.swift` and `Package.resolved`, restoring symbolic links on Windows;
- `paths-ignore` for `docs/**` and `**.md`, and `concurrency` that cancels the previous run.

There are no macOS runners: they burn minutes ten times faster, and private repositories have a monthly limit. The Apple platforms, Android and the Web are checked locally. CI isn't run needlessly: don't push every small fix separately, and don't rerun a green build.

## Swift settings

The latest Swift from the installed Xcode, Swift 6 language mode, strict concurrency checking, the upcoming concurrency features, warnings as errors. On every platform and in every target:

| Where | How |
| --- | --- |
| SwiftPM packages | `let strictSwift: [SwiftSetting] = [.swiftLanguageMode(.v6), .enableUpcomingFeature("NonisolatedNonsendingByDefault"), .enableUpcomingFeature("InferIsolatedConformances"), .treatAllWarnings(as: .error)]` on every target |
| Xcode (`apple/project.yml`) | `SWIFT_VERSION: 6.0`, `SWIFT_STRICT_CONCURRENCY: complete`, `SWIFT_APPROACHABLE_CONCURRENCY: YES`, `SWIFT_UPCOMING_FEATURE_NONISOLATED_NONSENDING_BY_DEFAULT: YES`, `SWIFT_UPCOMING_FEATURE_INFER_ISOLATED_CONFORMANCES: YES`, `SWIFT_TREAT_WARNINGS_AS_ERRORS: YES`, `GCC_TREAT_WARNINGS_AS_ERRORS: YES` |
| Android and Web | a swift.org toolchain of the same version as Xcode's and the Swift SDK for the platform: an SDK works only with its own toolchain |

No target relaxes these settings. Library limitations are worked around in code: `onMainActor` for ElementaryUI, `MainActor.assumeIsolated` in `AppSession`, copying state into `@Published` for SwiftCrossUI.

## What is required and what depends on the platforms

Required in every app:

- Core without Foundation, with `AppModel`, `AppNavigator`, the screen ViewModels and the dependency protocols;
- `IntrospectionKit`, `ReflexJSON`, and `AppIntrospection` with a node for every screen;
- the headless CLI (`reflex-cli`) with a fixture and test wrappers;
- `core/Tests`, `tests/test_behavior.py`, `tests/expected`, `tests/fixtures`, `tests/hosts.py`, `tools/reflex.py`;
- the strict Swift settings;
- a `linux` CI job that builds Core, runs its tests and runs the scenarios on the CLI;
- `README.md`, `AGENTS.md` and `CLAUDE.md` (`@AGENTS.md`), a Git repository.

Depends on the set of platforms:

| Platform | Directories and files | CI | Port |
| --- | --- | --- | --- |
| iOS | `apple/project.yml`, `apple/Shared`, `apple/iOS` | none, locally on a simulator | 7331 |
| macOS | `apple/project.yml`, `apple/Shared`, `apple/macOS` | none, locally | 7333 |
| Android | `android` | none, locally on an emulator | 7332 |
| Web | `web`, `tools/web_host.py` | none, locally in headless Chromium | 7334 |
| Linux | `desktop`, `tools/screenshot.py` | the GTK host in the `linux` job | 7335 |
| Windows | `desktop`, `tools/screenshot.py` | the `windows` job | 7336 |

Each platform's code in the shared files (`tests/hosts.py`, `tools/reflex.py`, `ci.yml`, `.gitignore`, `desktop/Package.swift`, `apple/project.yml`) is marked with `reflex:if <platforms>` … `reflex:end` comments. With them the agent finds what to remove or add together with a platform.
