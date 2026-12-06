# Reflex

An architecture for cross-platform apps: one Swift core and a native interface on every platform. The core describes the screens, their state, actions, navigation and dependency contracts. The hosts on iOS (UIKit), macOS (AppKit), Android (Jetpack Compose), the Web (ElementaryUI on Embedded Swift), Linux (GTK 4) and Windows (WinUI 3) only show its state and pass input to it. The same Core runs in a headless CLI, and Debug builds of the apps answer the same JSON introspection requests over a local socket. That is why one scenario checks the behavior on every platform, and an agent can drive any app without a screen. It is based on [Shopify's Reflex architecture](https://shopify.engineering/reflex).

The full description of the architecture: [skills/reflex/references/architecture.md](skills/reflex/references/architecture.md).

## What's in the repository

| Path | What it is |
| --- | --- |
| `skills/reflex/SKILL.md` | The skill for Claude Code and Codex: short rules and a table of which reference to read |
| `skills/reflex/references` | The architecture, the owner's rules, creating an app, adding a screen and a platform, tests, moving an existing project |
| `skills/reflex/scripts/new_app.py` | The app generator |
| `skills/reflex/scripts/test_new_app.py` | The generator's tests |
| `skills/reflex/assets/template` | The template: the Starter app with every platform, from which the generator builds a new one |
| `examples/inventory` | The reference example: an inventory app on all six platforms |
| `scripts/install-skill.sh` | Installs the skill for Claude Code and Codex |
| `.github/workflows/template.yml` | The template's CI: the generator's tests, then an app with every platform on Linux and Windows |
| `.github/workflows/example.yml` | The example's CI on Linux and Windows |

## A new app

```sh
python3 skills/reflex/scripts/new_app.py Mira
python3 skills/reflex/scripts/new_app.py Mira --platforms ios,macos,android --bundle-id net.maxpax.mira --dest ~/Workspace/Apps/Mira
```

| Option | Default |
| --- | --- |
| `NAME` | required: a PascalCase name in Latin letters |
| `--platforms` | `all`: `ios`, `macos`, `android`, `windows`, `linux`, `web`, comma-separated; the CLI is always included |
| `--bundle-id` | `net.maxpax.<name>` |
| `--dest` | `~/Workspace/Apps/<Name>` |
| `--port-base` | `7331`: the first of six debug ports; a second app next to it gets a different one |
| `--team` | the team of the only Apple Development certificate |
| `--no-git` | create without a Git repository |

The app gets Core, introspection, a headless CLI, unit and scenario tests, a host on every chosen platform, CI for the chosen platforms only, a README, `AGENTS.md` and a Git repository with a first commit. Nothing from the platforms left out gets into the app. The starter scenario is a list of notes and a note screen: the real app is built in its place.

## The skill

```sh
scripts/install-skill.sh --dry-run   # show what would change
scripts/install-skill.sh
```

The script creates symbolic links to `skills/reflex`, so a `git pull` in the repository updates the skill everywhere:

- `~/.claude/skills/reflex` — Claude Code, invoked as `/reflex`;
- `~/.agents/skills/reflex` — Codex, invoked as `$reflex`.

Codex also reads the old `~/.codex/skills` directory. An old version of the `reflex` skill there is moved to `~/.codex/skills-backup` so that two skills with the same name don't load together. Other directories in the way of the links are also moved to a backup rather than deleted.

The skill triggers on requests to create a cross-platform app, add a screen or an action, add or remove a platform, move a project to Reflex, or drive an app through the CLI and introspection, and on mentions of Reflex, Core, ViewModel and introspection.

## Checks

```sh
python3 -m unittest discover -s skills/reflex/scripts -v
```

The generator's tests check the platform markers in every template file, apps with each platform on its own and with all of them together, renaming, ports and the refusal to overwrite a directory. The template's CI creates an app with every platform and builds and tests it on Linux and Windows. The Apple platforms, Android and the Web are checked locally on a Mac: the commands are in [platforms.md](skills/reflex/references/platforms.md). There are no macOS runners because CI minutes on private repositories are limited. Each workflow runs only when its own directory changes.
