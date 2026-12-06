---
name: reflex
description: "Reflex architecture for cross-platform apps: one Swift core (Core: ViewModels, typed actions, navigation), introspection, a headless CLI and native hosts on iOS (UIKit), macOS (AppKit), Android (Compose), Web, Linux and Windows. Use when the user asks to create a new cross-platform app (\"a new cross-platform app\", \"make an app for iOS and Android\"); to add or change a screen, action, button, route or dependency in a Reflex app (\"add a screen\", \"add a button/action\"); to add, remove, build or test a platform; to bring Reflex into an existing project; to drive an app through the headless CLI or debug introspection, or write scenario tests; and whenever Reflex, Core, ViewModel, introspection, tools/reflex.py or core/Sources/AppCore come up, whatever the language of the request. Not for projects without a Reflex Core or general Swift questions unrelated to such an app."
---

# Reflex

One Swift core describes the app's behavior: screens, state, actions, navigation and dependency contracts. The host on each platform only shows its state and passes input to it. The same Core runs in a headless CLI, and Debug builds answer the same JSON introspection requests over a local socket. That is why one scenario checks the behavior on every platform.

Paths below are relative to this file's directory.

## What to read

| Task | File |
| --- | --- |
| Create a new app | [references/new-app.md](references/new-app.md) |
| Add or change a screen, action, route or dependency | [references/add-feature.md](references/add-feature.md) |
| Build, run and check a platform; add or remove a platform | [references/platforms.md](references/platforms.md) |
| Drive an app through the CLI and introspection, write scenarios | [references/testing.md](references/testing.md) |
| Move an existing project to Reflex | [references/existing-project.md](references/existing-project.md) |
| Layers, contracts, protocol, host rules, CI, Swift settings | [references/architecture.md](references/architecture.md) |
| The owner's rules | [references/owner-rules.md](references/owner-rules.md) — read before any work |

A new app comes from the generator, not from copying the example:

```sh
python3 scripts/new_app.py <Name> --platforms ios,macos,android,windows,linux,web
```

By default the bundle ID is `net.maxpax.<name>`, the directory is `~/Workspace/Apps/<Name>` and all platforms are included. The reference for every contract is the `assets/template` template (the Starter app).

## Always

- Behavior, validation, navigation and error texts live only in Core. A host reads `state`, sends an `Action` through `send`, shows the navigator's stack and reports the system back gesture with the `goBack` action.
- Core has no Foundation: it also builds in Embedded Swift for the Web.
- A behavior change goes through Core → introspection → a scenario in `tests/test_behavior.py` → every host in `tools/reflex.py`. Only the CLI writes the expected replies (`REFLEX_UPDATE_EXPECTED=1`), and the agent reviews the diff.
- Swift 6, `SWIFT_STRICT_CONCURRENCY = complete`, the upcoming concurrency features, warnings as errors. No target relaxes these settings.
- iOS 26+ on UIKit only, macOS 26+ on AppKit only, no SwiftUI and no Catalyst. A shown keyboard is dismissed by tapping the background and by scrolling the list.
- The agent tests on its own: the CLI, an iOS simulator, this Mac, an Android emulator, a headless browser; Linux and Windows in CI. Tests never run on the owner's iPhone: it only gets a Release build after changes to the iOS app, if it is connected.
- CI without macOS runners and without needless runs.

## Done when

- `swift test --package-path core` passes;
- `REFLEX_SIMULATOR=<UDID> REFLEX_HOSTS=local python3 -m unittest tests.test_behavior` passes: the CLI and every host of the app that starts on this Mac;
- the changed screens are checked with screenshots on every platform;
- the app's README and `AGENTS.md` describe the new behavior;
- the report says what was checked, what was left to CI and what was not checked.
