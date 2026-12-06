# A screen, action, route or dependency

Every behavior change goes through all layers in the same order: Core → introspection → the scenario on the CLI → each host → the scenario on each host. The app's hosts are listed in `tools/reflex.py` (`LIVE_PORTS`). The model for every step is Starter's screens: `notes` (a list, an input field, an action with an argument) and `note` (a route, an action with an effect, Core closing the screen).

## 1. Core

### A new action on an existing screen

1. Add a case to the ViewModel's `Action`: `case rename(String)`.
2. Handle `.viewAction(.rename(...))` in `update`: change `state` or return an `Effect`. Validation and restrictions go here.
3. If you need an effect, add a case to `Effect`, run it in `send` and return the result to `update` as a new `Message` case.
4. Add new state fields to `State` with `fileprivate(set)`.

### A new screen and route

1. Create `core/Sources/AppCore/<Name>ViewModel.swift` on the model of `NoteViewModel.swift`: `@MainActor`, `@Observable` under `#if canImport(Observation)`, `State: Equatable, Sendable`, `Action: Sendable`, private `Message`, `Effect` and `update`. The `init` is internal: only the navigator creates screens.
2. Add a case to `AppNavigator.Route` and to its `id`.
3. Add a private method to the navigator that creates the ViewModel with all its dependencies and pushes the route onto `stack`. The screen that opens the new one gets a callback in its initializer and calls it from an effect: `callback(self) { $0.open<Name>($1) }` with a value or `callback(self) { $0.open<Name>() }` without one.
4. If the screen closes on the result of an action, pass it a callback after which the navigator removes the route, like `deleted` for `note`.
5. Find every place that inspects routes and decide for each what to do with the new one: `grep -rn "stack.last\|stack.removeAll\|case .note" core apple android desktop web`. In the template these are `AppNavigator.open` (it replaces the stack and doesn't open a screen twice), `AppNavigator.deleted` (it also removes dependent screens), the row selection in the macOS sidebar (`NotesViewController.render()`), the `AppSession` snapshots on Android, and `refresh()` and `frame` in desktop and the Web. The compiler catches only exhaustive `switch` statements, not `if case`.
6. If the new screen shows data from another screen, such as the number of notes, keep it current in Core: the source screen tells the navigator about the change, and the navigator updates the dependent screen. On macOS the sidebar list stays available while another screen is open, so a copy goes stale unless it is updated.

The Embedded Swift restrictions always apply: no Foundation, key paths, `weak` or `Codable` outside `#if !hasFeature(Embedded)`.

### A new dependency

1. Declare a protocol in Core: `@MainActor public protocol Clock: AnyObject { func now() -> Int }`. Its types come from Core or the standard library.
2. Add a field to `AppDependencies` and pass it through the navigator to the ViewModel that needs it.
3. Implement the protocol for every environment:
   - hosts with Foundation — in `core/Sources/AppStorage` or a new module next to it;
   - the Web — in `web/Sources/AppWeb`, without Foundation;
   - the CLI — a deterministic implementation in `ReflexCLI.swift` with data from the fixture;
   - unit tests — in `core/Tests/AppCoreTests`.
4. Build `AppDependencies` with the new implementation in every host:

   | Host | Where |
   | --- | --- |
   | iOS, macOS | `apple/Shared/AppLaunch.swift` |
   | Android | `android/bridge/Sources/AppBridge/AppBridge.swift`, `AppSession.init` |
   | Linux, Windows | `desktop/Sources/AppDesktop/DesktopHost.swift`, `init` |
   | Web | `web/Sources/AppWeb/main.swift` |
   | CLI | `core/Sources/ReflexCLI/ReflexCLI.swift` |

5. If the scenarios need the dependency to fail, add a wrapper on the model of `SaveFailureInjector`, a launch option in every host (table in [architecture.md](architecture.md#debug-socket)) and a field in the CLI fixture.

An asynchronous dependency needs a change signal and deterministic replies: see "Effects" in [architecture.md](architecture.md#effects).

## 2. Introspection

In `core/Sources/AppIntrospection/AppModel+Introspection.swift`:

- for a new screen — `extension <Name>ViewModel { fileprivate var introspectionNode: IntrospectionNode }` with the screen name in lowercase, an explicit projection of `state` and the actions;
- for a new route — a case in `AppNavigator.introspectionNode`, in `switch self.stack.last`;
- for a new action — a description in `actions`: `IntrospectionAction(...)` without input, `.text(...)` for a string, `.integer(...)` for an integer. The order of actions in the list is their order in the reply.

Leave out optional state fields when there is no value. Screen, action and input field names are stable English `camelCase`: the scenarios rely on them.

## 3. Tests and the CLI

1. A ViewModel unit test in `core/Tests/AppCoreTests/AppCoreTests.swift`: swift-testing, `MemoryStore` or another in-memory dependency.
2. A scenario in `tests/test_behavior.py`:
   - a new entry in `JOURNEYS`: `"rename_note": (0, [("open", run("openNote", id="1")), ("rename", run("rename", text="New")), ...])`, or new steps in an existing scenario;
   - a `test_<scenario>` method in `ExpectedReplies` that checks what the replies mean: the screen, state fields, the list of actions, errors.
3. Build, expected replies, check:

   ```sh
   swift build --package-path core && swift test --package-path core
   REFLEX_UPDATE_EXPECTED=1 python3 -m unittest tests.test_behavior
   git status --short tests/expected && git diff tests/expected
   python3 -m unittest tests.test_behavior -v
   ```

   A new scenario is a new file and doesn't show up in `git diff`: open it in full. In the diff, only the replies that were meant to change have changed. If a screen's list of actions changed, the replies of every scenario where it is visible change too, and that is expected.
4. Walk through the action by hand: `tools/reflex.py cli` with NDJSON on stdin (see [testing.md](testing.md)).

## 4. Hosts

Each host only shows the new state and sends the new action. Each host below applies only if the app has it.

### iOS — `apple/iOS`

- A new screen: `<Name>ViewController: UIViewController, RouteViewController` on the model of `NoteViewController.swift`, with `routeID` set to `ObjectIdentifier(model)`. Render in `updateProperties()`: UIKit tracks the `model.state` read there.
- A new route: a case in `AppNavigationController.makeViewController(for:)`.
- An action: `UIButton(configuration: .glass())` or `.prominentGlass()` with `UIAction { [weak self] _ in self?.model.send(action: ...) }`. iOS 26 draws the title or symbol of a `.prominentGlass()` button in a light shade of its own blue that is hard to read, so on iOS 26 use a `.filled()` capsule instead, like `addButton` in `NotesViewController.swift`. An action in the navigation bar is a `UIBarButtonItem` with `primaryAction`. Lists use a compositional layout and a diffable data source, as in `NotesViewController.swift`.
- Keyboard: a background tap already dismisses it across the window, but a tap on a `UIControl` or `UITextView` doesn't; a scrolling screen has `keyboardDismissMode = .onDrag`, a list has `.interactive`. Pin a field at the bottom of the screen to `view.keyboardLayoutGuide`.
- New files get into the project only after `xcodegen` in `apple`. iOS and macOS build into the shared `apple/build`: one after the other, not in parallel.

### macOS — `apple/macOS`

- A new screen: an `NSViewController` in `ContentPaneViewController.swift` or a separate file, rendering in `trackChanges { [weak self] in self?.render() }`.
- A new route: a case in `ContentPaneViewController.makeViewController(for:)`.
- An action: an `NSButton` with `bezelStyle = .glass`, a keyboard shortcut through `keyEquivalent`.
- After adding files, run `xcodegen` in `apple`.

### Android — `android`

1. `bridge/Sources/AppBridge/AppBridge.swift`:
   - a screen snapshot `public struct <Name>Screen: Sendable` made of simple types (`String`, `Int`, `Bool`, arrays of structs, optionals);
   - a snapshot method `public func <name>() -> <Name>Screen?` that returns a value only when the screen is on top of the stack;
   - a method for every action, with all of its code inside `MainActor.assumeIsolated { ... }`.
2. `app/src/main/kotlin/<package>/Core.kt`: a `data class <Name>Ui`, a property `var <name> by mutableStateOf<<Name>Ui?>(null)`, its update in `refresh()`, and a function for every action through `send { session.<method>() }`.
   jextract quirks: a method that returns a struct takes an `arena`; an optional comes as `Optional`; a `Bool` field `canAdd` reads as `isCanAdd`; a Swift `Int` is a `Long`.
3. `app/src/main/kotlin/<package>/MainActivity.kt`: a `@Composable` screen, a branch in `AppNavigation` (the topmost screen is checked first), and `BackHandler` enabled while any screen above the root is open.
4. Keyboard: `dismissKeyboardOnTap` on the background, clearing focus when the list scrolls, `imePadding` on a field at the bottom.

### Linux and Windows — `desktop`

- `Sources/AppDesktop/DesktopHost.swift`: a case in `Screen` with the screen's state, computing it in `refresh()`, and a `send(_ action: <Name>ViewModel.Action)` overload that finds the model on top of the stack.
- `Sources/AppDesktop/DesktopApp.swift`: a `struct <Name>View: View` and a case in `RootView`.
- `tools/screenshot.py`: a screenshot of the new screen, so that CI saves it for Linux and Windows.

### Web — `web`

- `Sources/AppWeb/WebHost.swift`: a case in `Screen`, computing it in `CoreHost.frame`, and `send` overloads in `CoreHost` and `WebHost` (`WebHost` calls `CoreHost` through `onMainActor`).
- `Sources/AppWeb/Views.swift`: an `@View struct <Name>View` and a case in `RootView`. Handlers are `.onClick { host.send(<Name>ViewModel.Action.<action>) }`.
- Styles go in `src/style.css`. Only `onMainActor` hops onto the main actor: don't add other unsafe spots.
- An input field is an `input` with `.bindValue(Binding(get:set:))`, as in `NotesView`: `set` sends the action only if the text differs from `state`. In ElementaryUI 0.9 only `input` has `bindValue`; check the binding separately for a multiline `textarea`.

## 5. Scenarios on the hosts

Build each host, install it and run the scenarios on all local hosts, then look at a screenshot of the new screen on every platform. The commands are in [platforms.md](platforms.md).

```sh
REFLEX_SIMULATOR=<UDID> REFLEX_HOSTS=local python3 -m unittest tests.test_behavior
```

`local` means the CLI and every host of the app that runs on a Mac, including the GTK host for Linux. `REFLEX_SIMULATOR` is needed if several simulators are booted. CI checks Windows.

## Checklist

- [ ] Core: `State`, `Action`, `update`, effects, the navigator, dependencies
- [ ] Introspection: the screen node, the route case, the action description
- [ ] `swift test --package-path core`
- [ ] `JOURNEYS`, `ExpectedReplies`, `tests/expected`, the diff reviewed
- [ ] Every host from `LIVE_PORTS`: screen, route, action, keyboard
- [ ] `tools/screenshot.py` if there is Linux or Windows
- [ ] `xcodegen` if files were added in `apple`
- [ ] `REFLEX_HOSTS=local`, screenshots on every platform
- [ ] Your own processes, simulator, app on the emulator and `adb forward` cleaned up
- [ ] README and `AGENTS.md` if screens or dependencies changed
- [ ] A Release build on the owner's connected iPhone if the iOS app changed
