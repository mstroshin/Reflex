# Introspection, the CLI and scenario tests

## Driving an app without a screen

`tools/reflex.py` is the single entry point to the introspection protocol. The protocol is described in [architecture.md](architecture.md#protocol).

```sh
swift build --package-path core
tools/reflex.py cli <<'JSON'
{"command":"ls"}
{"command":"run","action":"setDraft","input":{"text":"Buy milk"}}
{"command":"run","action":"add"}
{"command":"run","action":"openNote","input":{"id":"3"}}
JSON
```

- `tools/reflex.py cli` — a headless session: one request line, one reply line, and the state lasts until the end of the session. `--fixture PATH` sets the initial data, `tests/fixtures/notes.json` by default.
- `tools/reflex.py <host> ls` and `tools/reflex.py <host> run ACTION '{"field":"value"}'` — a request to a running Debug build. The reply is printed indented, and the exit code is 1 on `ok: false`.
- `tools/reflex.py <host>` without a command reads NDJSON from stdin and sends each line to the socket.

Start with `ls`: the reply shows the screen name, the state and the actions with their input schemas. Don't guess action names: take them from the reply.

## Scenarios

`tests/test_behavior.py` contains:

- `JOURNEYS` — the scenarios: name → (how many saves to reject at the start, steps). A step is a label and a request: `run("openNote", id="1")`, `LS`, a dictionary, or a raw string for deliberately invalid JSON;
- `ExpectedReplies` — checks of what the expected replies mean: screens, fields, actions, error codes. They run after the expected replies are rewritten too;
- `HostReplies` — drives every host from `REFLEX_HOSTS` through all scenarios and compares every reply with `tests/expected/<scenario>.json` in full.

A good scenario walks the user's whole path and checks what sets correct behavior apart: empty input, an unavailable action, a dependency failure and a retry, going back, invalid input. A dependency failure is set by the first element of the scenario and a wrapper such as `SaveFailureInjector`.

```sh
REFLEX_UPDATE_EXPECTED=1 python3 -m unittest tests.test_behavior   # the CLI writes the replies
git status --short tests/expected && git diff tests/expected         # new files and changes
python3 -m unittest tests.test_behavior -v                           # CLI
REFLEX_SIMULATOR=<UDID> REFLEX_HOSTS=local python3 -m unittest tests.test_behavior -v   # CLI and every host on this Mac
```

The expected replies are always written by the CLI; never edit them by hand. If a host answers differently from the CLI, the bug is in the host or in Core, not in the expected reply.

## Environment variables

| Variable | What it does |
| --- | --- |
| `REFLEX_HOSTS` | comma-separated hosts: `cli` by default, keys of `LIVE_PORTS`, or `local` for the CLI and every host that runs on a Mac (`LOCAL_HOSTS` in `tools/reflex.py`). The list replaces the default: the CLI is checked only if it is in the list |
| `REFLEX_UPDATE_EXPECTED=1` | rewrite `tests/expected` from the CLI |
| `REFLEX_UNSANDBOXED=1` | run the CLI without Seatbelt; only for Linux and Windows in CI |
| `REFLEX_SIMULATOR` | the simulator's UDID if several are booted |
| `REFLEX_READY_TIMEOUT` | how many seconds to wait for the debug socket after launch, 60 by default |
| `REFLEX_CLI`, `REFLEX_DESKTOP`, `REFLEX_MACOS_APP` | the path to the built CLI, the desktop host, the macOS app binary |
| `ADB` | the path to `adb`; without it the tests look for `adb` in `PATH`, then in `ANDROID_HOME` and `~/Library/Android/sdk` |
| `ANDROID_SERIAL` | the device for `adb` and the tests if several are connected |

## If a scenario fails

- `another app still answers on <port>` — the port is taken by another app: a process left over from a manual launch, an old build on the simulator or emulator, another Reflex app with the same port base, an `adb forward`. Find it (`lsof -nP -iTCP:<port> -sTCP:LISTEN`, `adb forward --list`) and stop it if it's yours. Leave other people's apps alone: recreate your app with a different `--port-base`.
- `no debug socket on <port>` — the app isn't built in Debug, isn't installed, crashed on launch or didn't get `--reflex-debug`. For Android, check `adb forward --list`; for the Web, check that `web/dist-debug` is built and that the Web debug port and the page port are free (7334 and 8734 by default).
- `Network guard did not kill the probe` — Seatbelt is unavailable. This shouldn't happen on a Mac; don't turn it off with `REFLEX_UNSANDBOXED`.
- A host's reply differs from the expected one — compare them field by field. Common causes: the host makes a decision itself, the host didn't refresh its copy of the state after the request, the introspection projection differs from the state.

## Native checks

Scenarios check behavior. Rendering, the keyboard, gestures and the system back action are checked by the agent itself on the simulator, the emulator and in the browser: launch with `--reflex-debug --reflex-reset`, bring the screen into the needed state through `tools/reflex.py`, take a screenshot (commands in [platforms.md](platforms.md)) and look at it. The keyboard is checked by injecting input events: `adb shell input tap X Y` and `adb shell input swipe` on Android, the `click`, `fill` and `press` commands of the `web/scripts/browser.mjs` script on the Web. The iOS simulator has no command for taps, and the template has no UI tests: check `keyboardDismissMode`, the tap recognizer in `AppDelegate.swift` and `keyboardLayoutGuide` in the code, and on the screenshot that the input field sits above the keyboard. If an app needs gesture checks on iOS, add an XCUITest target to `apple/project.yml`. The input field must stay visible above the keyboard, and a tap on the background and scrolling the list must dismiss it.
