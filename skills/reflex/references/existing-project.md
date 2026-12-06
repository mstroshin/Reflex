# Moving an existing project to Reflex

The goal is one Swift Core for the behavior and native hosts that only show it. The move goes one user scenario at a time, and every step leaves the app working.

## 1. Survey

1. Find where the behavior lives now: ViewModels, controllers, stores, services. Note which of them depend on the UI framework, Foundation and platform SDKs.
2. Find the navigation: who decides which screen is open, and where "back" is handled.
3. Find the external dependencies: storage, network, time, system services.
4. Compare the project with [the owner's rules](owner-rules.md): SwiftUI on iOS or macOS, Catalyst and relaxed Swift settings are separate tasks. Name them to the owner and don't mix them into the move.
5. Pick the first scenario: a short one, with a state change, a transition between screens and at least one dependency.

## 2. Scaffolding next to the app

Generate a reference app with the same platforms in a temporary directory and bring into the project whatever it doesn't have yet:

```sh
python3 <skill>/scripts/new_app.py <Name> --bundle-id <bundle> --platforms <platforms> --dest "$TMPDIR/<Name>-reference" --no-git
```

- `core/Package.swift` with the strict settings and the modules `AppCore`, `ReflexJSON`, `IntrospectionKit`, `AppIntrospection`, `AppStorage`, `ReflexCLI`. `ReflexJSON` and `IntrospectionKit` move over unchanged.
- `tests` and `tools/reflex.py` with the app's ports.
- Each host's debug socket: `apple/Shared/DebugServer.swift`, `android/app/src/debug`, `desktop/Sources/ReflexDebugServer`, `web/src/debug-bridge.ts` with `tools/web_host.py`.
- CI jobs for Core and the CLI.

If the project already has a core package, keep its name and module boundaries. Add what is missing: the strict settings, the introspection module, the CLI.

## 3. The first scenario

1. Move the behavior of the scenario's screens into Core following the contracts in [architecture.md](architecture.md#core): `State`, `Action`, `send`, a private `update`, effects, the navigator. Everything that depends on Foundation or an SDK goes behind a protocol in `AppDependencies`.
2. Add introspection nodes and a scenario in `tests/test_behavior.py`, with expected replies from the CLI.
3. Switch the hosts to Core following [add-feature.md](add-feature.md#4-hosts): a screen reads `state` and sends an `Action`, and navigation shows the navigator's stack. The old behavior code for this scenario is deleted, not kept alongside.
4. Run the scenario on the CLI and on every host, take screenshots and compare them with the behavior before the move.

## 4. The remaining scenarios

Move the remaining scenarios one at a time the same way. Until the move is finished, Core's root navigator may own only the moved screens, and the host opens the rest the old way. Note in the project's `AGENTS.md` which screens are already in Core.

## 5. Finishing

- All behavior code is in Core; the hosts only show it.
- The scenarios cover every screen and every action.
- The README and `AGENTS.md` describe the project the same way as in an app from the generator.
- CI builds Core and runs the scenarios on the CLI, and on Linux and Windows if the project has them.
