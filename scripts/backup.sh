#!/usr/bin/env bash
# backup.sh — copy installed rules and skills from ~/.agents back into this repo, prefix stripped.
#
#   ~/.agents/rules/<prefix>-<name>.md  ->  rules/<name>.md
#   ~/.agents/skills/<prefix>-<name>/   ->  skills/<name>/
#
# Use it after editing a rule or skill in the agent folder so the change lands in version control.
# Copy-only: matching files are overwritten, NOTHING in the repo is ever deleted — a rule deleted
# in the agent folder stays in the repo and is reported. Only items carrying THIS repo's prefix are
# touched; other prefixes and unprefixed items are ignored. ".env" and friends never enter the repo.
# Byte-identical in every rules repo — only rulesync.cfg (prefix=) differs.
#
# Exit codes: 0 ok (warnings included) | 1 config error | 2 copy failure
set -uo pipefail
shopt -s nullglob

SCRIPT_DIR=$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
REPO=$(CDPATH= cd -- "$SCRIPT_DIR/.." && pwd)
SCRIPT_VERSION=1
MODE=backup                  # backup | dry-run

usage() {
  cat <<'USAGE'
backup.sh — bring ~/.agents edits back into this rules repo (prefix from rulesync.cfg)

  --dry-run    print what would be copied, write nothing
  -h, --help   this help

The prefix comes from rulesync.cfg; the folders are fixed
(~/.agents/rules + ~/.agents/skills  ->  repo rules/ + skills/).
Never deletes. Ends with 'git status --short' on the repo. See scripts/README.md.
USAGE
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --dry-run) MODE=dry-run ;;
    -h|--help) usage; exit 0 ;;
    *) echo "ERROR: unknown argument: $1" >&2; usage; exit 1 ;;
  esac
  shift
done

CFG="$REPO/rulesync.cfg"
[[ -f $CFG ]] || { echo "ERROR: no rulesync.cfg at $CFG" >&2
                  echo "       run this script from inside a rules repo" >&2
                  exit 1; }

cfg() { sed -n "s/^$1=//p" "$CFG" | head -n1 | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//'; }

PREFIX=$(cfg prefix)
[[ -n $PREFIX ]] || { echo "ERROR: prefix= is missing in $CFG" >&2; exit 1; }
[[ $PREFIX =~ ^[A-Za-z0-9][A-Za-z0-9._-]*$ ]] || { echo "ERROR: invalid prefix '$PREFIX'" >&2; exit 1; }
[[ -n ${HOME:-} ]] || { echo "ERROR: HOME is not set" >&2; exit 1; }

AGENT_HOME="$HOME/.agents"          # fixed layout: ~/.agents/rules + ~/.agents/skills
RULES_SRC="$REPO/rules"
SKILLS_SRC="$REPO/skills"
RULES_DST="$AGENT_HOME/rules"
SKILLS_DST="$AGENT_HOME/skills"
REG_DIR="$AGENT_HOME/ai_rules/sources"
read -r -a EXCLUDE <<< "$(cfg exclude)"
read -r -a EXCLUDE_DIR <<< "$(cfg exclude_dir)"

COPIED=0; FAILED=0; WARNED=0

is_excluded_file() {          # basename matches an 'exclude' pattern (glob)
  local base=${1##*/} pat
  (( ${#EXCLUDE[@]} > 0 )) || return 1
  for pat in "${EXCLUDE[@]}"; do [[ -n $pat && $base == $pat ]] && return 0; done
  return 1
}

in_excluded_dir() {           # any path component matches an 'exclude_dir' pattern
  local pat part
  (( ${#EXCLUDE_DIR[@]} > 0 )) || return 1
  local IFS=/
  for part in $1; do
    for pat in "${EXCLUDE_DIR[@]}"; do
      [[ -n $pat && $part == $pat ]] && return 0
    done
  done
  return 1
}

copy_file() {                 # src -> dst inside the repo (dry-run prints instead of writing)
  local s=$1 d=$2
  if [[ $MODE == dry-run ]]; then echo "  + $s  ->  ${d#"$REPO"/}"; COPIED=$((COPIED+1)); return 0; fi
  mkdir -p -- "$(dirname -- "$d")" || { echo "ERROR: mkdir $(dirname -- "$d")" >&2; FAILED=$((FAILED+1)); return 2; }
  cp -p -- "$s" "$d" 2>/dev/null || cp -f -- "$s" "$d" || { echo "ERROR: copy $s -> $d" >&2; FAILED=$((FAILED+1)); return 2; }
  COPIED=$((COPIED+1))
}

copy_tree() {                 # all files of an installed skill folder back into the repo
  local src=$1 dst=$2 f rel rc=0
  [[ -d $src ]] || { echo "ERROR: no such folder $src" >&2; return 2; }
  while IFS= read -r -d '' f; do
    rel=${f#./}
    in_excluded_dir "$rel" && continue
    is_excluded_file "$rel" && continue
    copy_file "$src/$rel" "$dst/$rel" || rc=2
  done < <(cd -- "$src" && find . -type f -print0)
  return $rc
}

# --- backup rules and skills ---

backup_rules() {
  local f name
  [[ -d $RULES_DST ]] || { echo "WARN: no installed rules at $RULES_DST (run scripts/install.sh first)"; WARNED=$((WARNED+1)); return 0; }
  for f in "$RULES_DST/$PREFIX-"*.md; do
    name=${f##*/}; name=${name#"$PREFIX"-}; name=${name%.md}
    [[ -n $name ]] || continue
    if [[ $name == "$PREFIX-"* ]]; then
      echo "WARN: double-prefixed installed rule skipped: $f"; WARNED=$((WARNED+1)); continue
    fi
    copy_file "$f" "$RULES_SRC/$name.md"
  done
}

backup_skills() {
  local d name
  [[ -d $SKILLS_DST ]] || { echo "WARN: no installed skills at $SKILLS_DST (run scripts/install.sh first)"; WARNED=$((WARNED+1)); return 0; }
  for d in "$SKILLS_DST/$PREFIX-"*; do
    [[ -d $d ]] || continue
    name=${d##*/}; name=${name#"$PREFIX"-}
    [[ -n $name ]] || continue
    if [[ $name == "$PREFIX-"* ]]; then
      echo "WARN: double-prefixed installed skill skipped: $d"; WARNED=$((WARNED+1)); continue
    fi
    echo "skill: $name  ->  skills/$name/"
    copy_tree "$d" "$SKILLS_SRC/$name"
  done
}

# repo-side items that are not installed: nothing to back up, reported so a stray rename is visible
note_missing_rules() {
  local f name
  for f in "$RULES_SRC"/*.md; do
    name=${f##*/}; name=${name%.md}
    [[ -e $RULES_DST/$PREFIX-$name.md ]] && continue
    echo "NOTE: rules/$name.md is not installed — nothing to back up"
    WARNED=$((WARNED+1))
  done
}

note_missing_skills() {
  local d name
  for d in "$SKILLS_SRC"/*/; do
    [[ -d $d ]] || continue
    d=${d%/}; name=${d##*/}
    [[ -d $SKILLS_DST/$PREFIX-$name ]] && continue
    echo "NOTE: skills/$name is not installed — nothing to back up"
    WARNED=$((WARNED+1))
  done
}

check_registry() {
  local reg
  if [[ ! -f $REG_DIR/$PREFIX.cfg ]]; then
    echo "NOTE: no registry entry for prefix '$PREFIX' — run scripts/install.sh to record this repo path for the agent"
    WARNED=$((WARNED+1)); return 0
  fi
  reg=$(sed -n 's/^repo=//p' "$REG_DIR/$PREFIX.cfg" | head -n1)
  [[ -n $reg && $reg != "$REPO" ]] && { echo "NOTE: registry says prefix '$PREFIX' lives in $reg — this backup writes to $REPO"; WARNED=$((WARNED+1)); }
}

# --- run ---

echo "repo   : $REPO"
echo "prefix : $PREFIX"
echo "source : $AGENT_HOME"
[[ $MODE == dry-run ]] && echo "mode   : dry-run (nothing written)"

check_registry
backup_rules
backup_skills
note_missing_rules
note_missing_skills

if [[ $MODE == dry-run ]]; then verb=would_copy; else verb=copied; fi
echo "done   : $verb=$COPIED warnings=$WARNED failures=$FAILED"

if [[ $MODE == backup ]] && git -C "$REPO" rev-parse --git-dir >/dev/null 2>&1; then
  echo "--- repo git status (rules, skills) ---"
  git -C "$REPO" status --short -- rules skills | sed 's/^/  /'
  git -C "$REPO" diff --stat -- rules skills | sed 's/^/  /'
  echo "  review then commit: git -C $REPO add rules skills"
fi

(( FAILED > 0 )) && exit 2
exit 0


