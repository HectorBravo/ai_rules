#!/usr/bin/env bash
# install-vendor-skills.sh — first install (or refresh) of the third-party skills each user curates.
#
#   template (tracked)  <repo>/vendor-skills.txt              comments only; never used as input
#   your list (ignored) <repo>/vendor-skills.local.txt        created from the template on first run
#   every entry         npx skills add <entry> -g -y          (-g global, -y never ask)
#
# Telemetry of the `skills` CLI itself is always off before it runs (its own anonymous usage telemetry +
# security-audit requests; nothing to do with the vendored skills): DISABLE_TELEMETRY=1 + DO_NOT_TRACK=1
# in the environment of every npx call, plus `npx skills config set -g telemetry false`
# (~/.config/skills/config.yaml).
# https://github.com/vercel-labs/skills/blob/main/docs/troubleshooting.md#telemetry
#
# node/npx is a prerequisite: Windows → install Node.js from the web (nodejs.org); Linux/macOS →
#   sudo apt update && sudo apt install nodejs npm -y
# The `skills` CLI itself needs no separate install: npx fetches it on first use.
# Nothing is deleted; skills removed from the list stay installed until you remove them by hand.
#
# Exit codes: 0 ok (warnings included) | 1 prerequisite/config error | 2 add failure
set -uo pipefail

SCRIPT_DIR=$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
REPO=$(CDPATH= cd -- "$SCRIPT_DIR/.." && pwd)
MODE=add                      # add | dry-run-add
LIST=""

export DISABLE_TELEMETRY=1 DO_NOT_TRACK=1

usage() {
  cat <<'USAGE'
install-vendor-skills.sh — first install (or refresh) of the skills listed in <repo>/vendor-skills.local.txt

  --list <f>    use another list file instead of <repo>/vendor-skills.local.txt
  --dry-run     print the commands, install nothing
  -h, --help    this help

Telemetry of the skills CLI itself is disabled for every call (DISABLE_TELEMETRY=1, DO_NOT_TRACK=1,
and `npx skills config set -g telemetry false`). Never deletes. See scripts/README.md.
USAGE
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --list)    shift; LIST=${1:-}; [[ -n $LIST ]] || { echo "ERROR: --list needs a file" >&2; exit 1; } ;;
    --dry-run) MODE=dry-run-add ;;
    -h|--help) usage; exit 0 ;;
    *) echo "ERROR: unknown argument: $1" >&2; usage; exit 1 ;;
  esac
  shift
done

[[ -n ${HOME:-} ]] || { echo "ERROR: HOME is not set" >&2; exit 1; }
TEMPLATE="$REPO/vendor-skills.txt"
[[ -n $LIST ]] || LIST="$REPO/vendor-skills.local.txt"

fail=0; warned=0; done_add=0

# --- prerequisite: node + npx (never installed by this script) ---
if ! command -v npx >/dev/null 2>&1; then
  echo "ERROR: npx not found — Node.js is required." >&2
  echo "       Windows: install Node.js from https://nodejs.org (web installer)." >&2
  echo "       Linux/macOS: sudo apt update && sudo apt install nodejs npm -y" >&2
  exit 1
fi
echo "npx    : $(command -v npx) ($(node -v 2>/dev/null))"

# --- telemetry of the skills CLI itself off: env vars (exported above) + persisted global config ---
if [[ $MODE == dry-run-add ]]; then
  echo "telemetry: would set DISABLE_TELEMETRY=1 DO_NOT_TRACK=1 and run: npx skills config set -g telemetry false"
else
  if npx --yes skills@latest config set -g telemetry false >/dev/null 2>&1; then
    echo "telemetry: skills CLI disabled (env DISABLE_TELEMETRY=1 DO_NOT_TRACK=1 + global config telemetry=false)"
  else
    echo "WARN: could not write the global skills config — env vars still disable it" >&2
    warned=$((warned+1))
  fi
fi

run_skills() {                # run the skills CLI; dry-run prints instead of running
  # </dev/null is REQUIRED: the skills CLI reads stdin, and without it it swallows the rest of
  # the list fed to the while loop below, so only the first entry would ever be installed.
  if [[ $MODE == dry-run-add ]]; then echo "  + npx skills $*"; return 0; fi
  npx --yes skills@latest "$@" </dev/null
}

if [[ ! -f $LIST ]]; then            # per-user list; created from the tracked template on first run
  [[ -f $TEMPLATE ]] || { echo "ERROR: no template at $TEMPLATE" >&2; exit 1; }
  if [[ $MODE == dry-run-add ]]; then
    echo "list   : would create $LIST from vendor-skills.txt (empty — add your own entries)"
  else
    cp -p -- "$TEMPLATE" "$LIST" || { echo "ERROR: cannot create $LIST" >&2; exit 1; }
    echo "list   : created $LIST from vendor-skills.txt — edit it, then re-run"
  fi
  exit 0
fi

echo "repo   : $REPO"
echo "list   : $LIST"
[[ $MODE == dry-run-add ]] && echo "mode   : dry-run (nothing installed)"

n=0
while IFS= read -r line || [[ -n $line ]]; do
  entry=${line%%#*}
  # trim leading/trailing whitespace
  entry=$(printf '%s' "$entry" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')
  [[ -z $entry ]] && continue
  case "$entry" in
    */*) ;;
    *) echo "WARN: skipping '$entry' — expected <author>/<repo> or <author>/<repo>@<skill>"; warned=$((warned+1)); continue ;;
  esac
  n=$((n+1)); done_add=$((done_add+1))
  echo "skill $n: npx skills add $entry -g -y"
  run_skills add "$entry" -g -y || { echo "ERROR: failed to add $entry" >&2; fail=$((fail+1)); }
done < "$LIST"

[[ $n == 0 ]] && echo "NOTE   : no entries in $LIST — nothing to install"

echo "done   : added=$done_add warnings=$warned failures=$fail"
(( fail > 0 )) && exit 2
exit 0
