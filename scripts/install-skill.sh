#!/usr/bin/env bash
# Installs the Reflex skill from this repository for Claude Code and Codex as symbolic links, so a
# `git pull` here updates both.
#
#   scripts/install-skill.sh            install
#   scripts/install-skill.sh --dry-run  print what would change
#
# Links:
#   ~/.claude/skills/reflex  -> <repo>/skills/reflex   (Claude Code user skills)
#   ~/.agents/skills/reflex  -> <repo>/skills/reflex   (Codex user skills)
#
# Codex still reads the legacy ~/.codex/skills too. A copy of the old reflex skill there would load
# next to the new one under the same name, so it is moved to ~/.codex/skills-backup. Any other
# folder already in place of a link is moved to a backup next to it the same way, never deleted.
set -euo pipefail

dry_run=0
case "${1:-}" in
  "") ;;
  --dry-run) dry_run=1 ;;
  -h|--help) sed -n '2,14p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
  *) echo "usage: $0 [--dry-run]" >&2; exit 2 ;;
esac

repo=$(cd "$(dirname "$0")/.." && pwd -P)
skill="$repo/skills/reflex"
stamp=$(date +%Y%m%d-%H%M%S)

if [[ ! -f "$skill/SKILL.md" ]]; then
  echo "install-skill: $skill/SKILL.md is missing" >&2
  exit 1
fi

run() {
  if (( dry_run )); then
    printf 'would run:'; printf ' %q' "$@"; printf '\n'
  else
    "$@"
  fi
}

say() {
  if (( dry_run )); then echo "would: $*"; else echo "$*"; fi
}

# Moves a real file or folder out of the way into `backup_dir`.
back_up() {
  local path=$1 backup_dir=$2
  run mkdir -p "$backup_dir"
  run mv "$path" "$backup_dir/$(basename "$path")-$stamp"
  say "moved $path to $backup_dir/$(basename "$path")-$stamp"
}

link() {
  local target=$1
  if [[ -L "$target" ]]; then
    if [[ "$(readlink "$target")" == "$skill" ]]; then
      echo "ok: $target -> $skill"
      return
    fi
    say "replacing link $target -> $(readlink "$target")"
    run rm "$target"
  elif [[ -e "$target" ]]; then
    back_up "$target" "$(dirname "$target")-backup"
  fi
  run mkdir -p "$(dirname "$target")"
  run ln -s "$skill" "$target"
  say "linked $target -> $skill"
}

link "$HOME/.claude/skills/reflex"
link "$HOME/.agents/skills/reflex"

legacy="$HOME/.codex/skills/reflex"
if [[ -L "$legacy" && "$(readlink "$legacy")" == "$skill" ]]; then
  say "removing duplicate link $legacy"
  run rm "$legacy"
elif [[ -e "$legacy" || -L "$legacy" ]]; then
  back_up "$legacy" "$HOME/.codex/skills-backup"
fi

if (( dry_run )); then
  echo "dry run: nothing changed"
else
  echo "Restart Claude Code and Codex sessions to load the skill: /reflex in Claude Code, \$reflex in Codex."
fi
