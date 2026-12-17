#!/usr/bin/env bash
# install-vendor-skills.sh — sync the third-party skills each user curates (idempotent).
#
#   template (tracked)  <repo>/vendor-skills.txt              comments only; never used as input
#   your list (ignored) <repo>/vendor-skills.local.txt        created from the template on first run
#
# It is a SYNC, not a blind installer. Every run:
#   1. reads installed global skills straight from `npx skills list -g --json` — no cache file,
#      the CLI is the single source of truth, so nothing drifts when you install by hand
#   2. adds only the entries that are NOT installed yet
#   3. removes tracked skills whose <author>/<repo> left your list (never touches untracked ones)
#   4. runs `npx skills update -g` so everything listed is at its latest version
#
# Telemetry of the `skills` CLI itself is always off before it runs (its own anonymous usage telemetry +
# security-audit requests; nothing to do with the vendored skills): DISABLE_TELEMETRY=1 + DO_NOT_TRACK=1
# in the environment of every npx call, plus `npx skills config set -g telemetry false`
# (~/.config/skills/config.yaml).
# https://github.com/vercel-labs/skills/blob/main/docs/troubleshooting.md#telemetry
#
# node/npx is a prerequisite: Windows → install Node.js from the web (nodejs.org); Linux/macOS →
#   sudo apt update && sudo apt install nodejs npm -y
# The `skills` CLI itself needs no separate install: npx fetches it on first use. JSON parsing uses
# node for the same reason — jq is not guaranteed to exist on Windows.
#
# Exit codes: 0 ok (warnings included) | 1 prerequisite/config error | 2 add or remove failure
set -uo pipefail

SCRIPT_DIR=$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
REPO=$(CDPATH= cd -- "$SCRIPT_DIR/.." && pwd)
MODE=add                      # add | dry-run-add
LIST=""

export DISABLE_TELEMETRY=1 DO_NOT_TRACK=1

usage() {
  cat <<'USAGE'
install-vendor-skills.sh — sync the skills listed in <repo>/vendor-skills.local.txt

Adds what is missing, removes tracked skills that left your list, then updates everything.

  --list <f>    use another list file instead of <repo>/vendor-skills.local.txt
  --dry-run     print the plan, change nothing
  --no-update   skip the final `npx skills update -g`
  -h, --help    this help

Telemetry of the skills CLI itself is disabled for every call (DISABLE_TELEMETRY=1, DO_NOT_TRACK=1,
and `npx skills config set -g telemetry false`). See scripts/README.md.
USAGE
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --list)      shift; LIST=${1:-}; [[ -n $LIST ]] || { echo "ERROR: --list needs a file" >&2; exit 1; } ;;
    --dry-run)   MODE=dry-run-add ;;
    --no-update) NO_UPDATE=1 ;;
    -h|--help)   usage; exit 0 ;;
    *) echo "ERROR: unknown argument: $1" >&2; usage; exit 1 ;;
  esac
  shift
done

[[ -n ${HOME:-} ]] || { echo "ERROR: HOME is not set" >&2; exit 1; }
TEMPLATE="$REPO/vendor-skills.txt"
[[ -n $LIST ]] || LIST="$REPO/vendor-skills.local.txt"

fail=0; warned=0; added=0; removed=0; skipped=0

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
[[ $MODE == dry-run-add ]] && echo "mode   : dry-run (nothing changed)"

# --- read the list: one <author>/<repo>[@<skill>] per line, '#' comments, blanks ignored ---
entries=()
while IFS= read -r line || [[ -n $line ]]; do
  entry=${line%%#*}
  # trim leading/trailing whitespace
  entry=$(printf '%s' "$entry" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')
  [[ -z $entry ]] && continue
  case "$entry" in
    */*) ;;
    *) echo "WARN: skipping '$entry' — expected <author>/<repo> or <author>/<repo>@<skill>" >&2; warned=$((warned+1)); continue ;;
  esac
  entries+=("$entry")
done < "$LIST"

[[ ${#entries[@]} -eq 0 ]] && { echo "NOTE   : no entries in $LIST — nothing to sync"; exit 0; }

# --- diff the list against what the CLI reports installed (node: already a prerequisite, unlike jq) ---
# One line per decision: "skip <entry>" | "add <entry>..." | "del <skill-name>". Keyed on the repo
# (<author>/<repo>, case-insensitive) because that is how `skills` tracks sources; an @skill suffix
# selects one skill of a repo already installed and must not re-add the whole repo.
plan=$(printf '%s\n' "${entries[@]}" | node -e '
let raw="";process.stdin.on("data",d=>raw+=d).on("end",()=>{
  const want=new Map();                                  // repo -> [full entries]
  for (const l of raw.split("\n")) {
    const e=l.trim(); if(!e) continue;
    const repo=e.split("@")[0].toLowerCase();
    if(!want.has(repo)) want.set(repo,[]);
    want.get(repo).push(e);
  }
  let out="";
  try {
    const inst=JSON.parse(require("child_process").execSync(
      "npx --yes skills@latest list -g --json",
      {stdio:["ignore","pipe","ignore"],env:{...process.env,DISABLE_TELEMETRY:"1",DO_NOT_TRACK:"1"}}
    ).toString());
    const have=new Set(inst.filter(s=>s.source&&s.status==="tracked")
                           .map(s=>String(s.source).toLowerCase()));
    for (const [repo,list] of want) out+=(have.has(repo)?"skip ":"add  ")+list.join(" ")+"\n";
    for (const s of inst) {                              // stale = tracked, source no longer listed
      const src=String(s.source||"").toLowerCase();
      if (src && !want.has(src)) out+="del   "+s.name+"\n";
    }
  } catch(e){ console.error("ERROR: could not read installed skills: "+e.message); process.exit(3); }
  process.stdout.write(out);
});' ) || exit 1

[[ -z $plan ]] && echo "NOTE   : nothing to do — list and installed skills already match"

while IFS= read -r row; do
  [[ -z $row ]] && continue
  action=${row%%[[:space:]]*}
  rest=$(printf '%s' "${row#"$action"}" | sed -e 's/^[[:space:]]*//')

  case "$action" in
    skip) skipped=$((skipped+1)) ;;
    add)
      for e in $rest; do
        added=$((added+1))
        run_skills add "$e" -g -y || { echo "ERROR: failed to add $e" >&2; fail=$((fail+1)); }
      done ;;
    del)
      removed=$((removed+1))
      echo "       (no longer in your list)"
      run_skills remove "$rest" -g -y || { echo "ERROR: failed to remove $rest" >&2; fail=$((fail+1)); } ;;
  esac
done <<< "$plan"

# --- final update so everything listed is at its latest version ---
if [[ -n ${NO_UPDATE:-} ]]; then
  echo "update : skipped (--no-update)"
elif [[ $MODE == dry-run-add ]]; then
  echo "update : would run npx skills update -g"
else
  echo "update : npx skills update -g"
  run_skills update -g -y || { echo "WARN: update reported a problem — re-run: npx skills update -g" >&2; warned=$((warned+1)); }
fi

echo "done   : added=$added removed=$removed up-to-date=$skipped warnings=$warned failures=$fail"
echo "note   : refresh these any time with: npx skills update -g"
(( fail > 0 )) && exit 2
exit 0
