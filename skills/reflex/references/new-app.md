# A new app

The generator `scripts/new_app.py` creates an app from the `assets/template` template. Script paths are given from the skill directory (where `SKILL.md` lives).

```sh
python3 <skill>/scripts/new_app.py Mira
python3 <skill>/scripts/new_app.py Mira --platforms ios,macos,android --bundle-id net.maxpax.mira --dest ~/Workspace/Apps/Mira
```

| Option | Default | What it does |
| --- | --- | --- |
| `NAME` | required | A PascalCase name in Latin letters: `Mira`, `NotesPro`. It names the Xcode project, the window titles and the directory |
| `--platforms` | `all` | Comma-separated: `ios`, `macos`, `android`, `windows`, `linux`, `web`. The CLI is always included |
| `--bundle-id` | `net.maxpax.<name>` | The bundle ID and the Android application ID. Parts are lowercase Latin letters, digits and `_`; Kotlin and Java keywords are not allowed |
| `--dest` | `~/Workspace/Apps/<Name>` | The directory must not exist or must be empty. The generator never overwrites anything |
| `--port-base` | `7331` | The first debug port. If something on this Mac already answers on the app's ports, the generator creates nothing and suggests a free base: otherwise the tests would talk to someone else's app. Run the command again with it |
| `--team` | the team of the only Apple Development certificate | `DEVELOPMENT_TEAM` for signing |
| `--no-git` | — | Don't create a repository |
| `--allow-busy-ports` | — | Create the app even if its ports are busy |

If the user didn't name the platforms, ask. If they said "cross-platform" without details, create the app with all of them.

## What you get

- The Starter app renamed to the new name: a list of notes with an input field (`notes`) and a note screen with deletion (`note`). It is a working example of every contract, not a stub: the app's real scenario is built in its place.
- Core, introspection, the CLI, unit tests, scenario tests with expected replies.
- A host for every chosen platform and nothing from the others: no directories, no lines in shared files, no CI jobs.
- `.github/workflows/ci.yml`: a `linux` job with Core and the CLI always, the GTK host with Linux, a `windows` job with Windows.
- `README.md` with building and testing for every platform, `AGENTS.md`, `CLAUDE.md`.
- `apple/<Name>.xcodeproj` from `xcodegen` if iOS or macOS is chosen and `xcodegen` is installed.
- A Git repository with a first commit on `main`. The generator doesn't create a remote repository: a GitHub repository is created only by the owner, or by an agent when the owner asks directly.

## After generating

Build and check everything that runs on this Mac. The commands for each platform are in the app's README and in [platforms.md](platforms.md).

```sh
cd ~/Workspace/Apps/Mira
swift build --package-path core && swift test --package-path core
python3 -m unittest tests.test_behavior -v
```

Then one platform at a time: build, install, `REFLEX_HOSTS=<host> python3 -m unittest tests.test_behavior`, a screenshot. Before reporting, run the scenarios in one go on the CLI and every host that starts on this Mac: `REFLEX_SIMULATOR=<UDID> REFLEX_HOSTS=local python3 -m unittest tests.test_behavior`.

First builds are slow: the Web takes 10–15 minutes with almost no output, Android and GTK a few minutes each. Almost all of that time goes into building dependencies. Start them in the background right after generating and write Core meanwhile. If a build fails at the end because of code you changed, run it again: the dependencies are already built, and the rerun takes seconds.

## Turning Starter into your app

1. Describe the app's scenario as screens, actions and routes: what the user sees, what they can do, where they go, which external dependencies are needed.
2. Rename or replace `Note`, `NotesViewModel`, `NoteViewModel`, `NoteStore` following [add-feature.md](add-feature.md): Core and introspection first, then the scenarios, then each host. Delete Starter's screens only together with their code in every host, their scenarios and expected replies.
3. Replace the `tests/fixtures/notes.json` fixture and `Note.samples` with your app's data. If the fixture format changes, change `Fixture` in `core/Sources/ReflexCLI/ReflexCLI.swift`.
4. Rewrite the README and `AGENTS.md` for the app: what it does, which screens and which dependencies it has.

## If the generator refuses

- `already exists and is not empty` — choose another `--dest` or ask the user. Don't delete someone else's directory.
- `Something on this Mac already answers on …` — a port is taken by another app or an `adb forward`. Run the command again with the suggested `--port-base`. The generator can't see an app that is installed but not running: check the ports again before testing.
- Give a temporary test app a unique name: apps with the same bundle ID get in each other's way on a shared emulator, in the simulator and in the macOS container.
- `xcodegen is not installed` — `brew install xcodegen`, then `xcodegen` in `apple`.
- `no Apple team found` — the app will build for the simulator and the Mac. For an iPhone, set `DEVELOPMENT_TEAM` in `apple/project.yml` and run `xcodegen`.
