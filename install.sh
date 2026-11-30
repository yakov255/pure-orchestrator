#!/usr/bin/env bash
# Install the Pure Orchestrator pack into an OpenCode config directory.
#
#   ./install.sh              install into ${XDG_CONFIG_HOME:-$HOME/.config}/opencode
#   ./install.sh --dry-run    show what would change, touch nothing
#   ./install.sh --force      overwrite existing agent and skill files (backup kept)
#   OPENCODE_DIR=... ./install.sh   install into another directory
#
# Every replaced file is copied to <file>.bak-<timestamp> first.
# Existing opencode.json is merged, never rewritten from scratch.

set -euo pipefail

SRC="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TARGET="${OPENCODE_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/opencode}"
STAMP="$(date +%Y%m%d-%H%M%S)"
DRY=0
FORCE=0

for arg in "$@"; do
  case "$arg" in
    --dry-run) DRY=1 ;;
    --force) FORCE=1 ;;
    -h|--help) sed -n '2,12p' "$0"; exit 0 ;;
    *) echo "unknown flag: $arg" >&2; exit 2 ;;
  esac
done

say() { printf '%s\n' "$*"; }
run() { if [ "$DRY" = 1 ]; then say "would: $*"; else "$@"; fi; }

say "pack:   $SRC"
say "target: $TARGET"
say "mode:   $([ "$DRY" = 1 ] && echo dry-run || echo apply)$([ "$FORCE" = 1 ] && echo ', force' || echo '')"
mkdir -p "$TARGET/agents" "$TARGET/skills"

install_file() {
  local src="$1" dst="$2"
  if [ -f "$dst" ]; then
    if cmp -s "$src" "$dst"; then
      say "same:     ${dst#$TARGET/}"
      return 0
    fi
    if [ "$FORCE" = 0 ]; then
      say "exists:   ${dst#$TARGET/} (kept; use --force to replace)"
      return 0
    fi
    run cp -p "$dst" "$dst.bak-$STAMP"
    say "backup:   ${dst#$TARGET/}.bak-$STAMP"
  fi
  run mkdir -p "$(dirname "$dst")"
  run cp -p "$src" "$dst"
  say "install:  ${dst#$TARGET/}"
}

for f in "$SRC"/agents/*.md; do
  install_file "$f" "$TARGET/agents/$(basename "$f")"
done

for d in "$SRC"/skills/*/; do
  name="$(basename "$d")"
  install_file "$d/SKILL.md" "$TARGET/skills/$name/SKILL.md"
done

CONFIG="$TARGET/opencode.json"
if [ "$DRY" = 1 ]; then
  say "would: merge config/patch.json into opencode.json"
else
  if [ -f "$CONFIG" ]; then
    cp -p "$CONFIG" "$CONFIG.bak-$STAMP"
    say "backup:   opencode.json.bak-$STAMP"
  fi
  python3 - "$CONFIG" "$SRC/config/patch.json" <<'PY'
import json, os, sys

target, patch_path = sys.argv[1], sys.argv[2]
patch = json.load(open(patch_path, encoding="utf-8"))

def merge(dst, src):
    for key, value in src.items():
        if isinstance(value, dict) and isinstance(dst.get(key), dict):
            merge(dst[key], value)
        else:
            dst[key] = value
    return dst

data = {}
if os.path.exists(target):
    with open(target, encoding="utf-8") as handle:
        text = handle.read().strip()
    if text:
        data = json.loads(text)

merge(data, patch)
with open(target, "w", encoding="utf-8") as handle:
    json.dump(data, handle, indent=2, ensure_ascii=False)
    handle.write("\n")
print("merge:    opencode.json (experimental.subagent_depth)")
PY
fi

say ""
say "done. next:"
say "  opencode debug agents | grep -E 'orchestrator|researcher|developer'"
say "  select 'orchestrator' in the agent picker, or set \"default_agent\": \"orchestrator\" in opencode.json"
say "config reloads on save; no restart needed"
