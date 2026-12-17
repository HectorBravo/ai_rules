#!/usr/bin/env bash
# install.sh — copy this repo's rules/ and skills/ into the agent folder under the repo prefix.
#
#   rules/<name>.md      ->  ~/.agents/rules/<prefix>-<name>.md
#   skills/<name>/       ->  ~/.agents/skills/<prefix>-<name>/
#
# Copy-only: matching rules and skill files are overwritten, NOTHING is ever deleted. A file or
# folder removed or renamed on one side leaves the other side's copy in place; both scripts report
# such items as ORPHAN warnings and leave the decision to you.
# Byte-identical in every rules repo — only rulesync.cfg (prefix=) differs.
#
# Exit codes: 0 ok (warnings included) | 1 config error | 2 copy failure
set -uo pipefail
shopt -s nullglob

SCRIPT_DIR=$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
REPO=$(CDPATH= cd -- "$SCRIPT_DIR/.." && pwd)
SCRIPT_VERSION=1
MODE=install                 # install | dry-run

usage() {
  cat <<'USAGE'
install.sh — install this repo's rules and skills into ~/.agents (prefix from rulesync.cfg)

  --dry-run    print what would be copied, write nothing
  -h, --help   this help

Prefix and the cline rules link come from rulesync.cfg; the folders are fixed
(repo rules/ + skills/  ->  ~/.agents/rules + ~/.agents/skills).
Never deletes. See scripts/README.md.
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
[[ $PREFIX == *- ]] && echo "WARN: prefix '$PREFIX' ends with '-', installed names will contain '--'" >&2
[[ -n ${HOME:-} ]] || { echo "ERROR: HOME is not set" >&2; exit 1; }

AGENT_HOME="$HOME/.agents"          # fixed layout: ~/.agents/rules + ~/.agents/skills
RULES_SRC="$REPO/rules"
SKILLS_SRC="$REPO/skills"
RULES_DST="$AGENT_HOME/rules"
SKILLS_DST="$AGENT_HOME/skills"
REG_DIR="$AGENT_HOME/ai_rules/sources"
MAN_DIR="$AGENT_HOME/ai_rules/manifest"
read -r -a EXCLUDE <<< "$(cfg exclude)"
read -r -a EXCLUDE_DIR <<< "$(cfg exclude_dir)"
CLINK=$(cfg cline_link)

COPIED=0; FAILED=0; WARNED=0; MANIFEST=()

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


install_rules() {
  local src base name nested
  [[ -d $RULES_SRC ]] || { echo "WARN: no rules folder at $RULES_SRC"; WARNED=$((WARNED+1)); return 0; }
  nested=$(find "$RULES_SRC" -mindepth 2 -type f -name '*.md' 2>/dev/null | head -n3)
  if [[ -n $nested ]]; then
    echo "WARN: nested rule files are ignored, only the top level is installed:"
    printf '        %s\n' $nested
    WARNED=$((WARNED+1))
  fi
  while IFS= read -r -d '' src; do
    base=${src##*/}; name=${base%.md}
    if [[ $base == "$PREFIX-"* ]]; then
      echo "WARN: rules/$base already carries the prefix, skipped (would install as $PREFIX-$base)"
      WARNED=$((WARNED+1)); continue
    fi
    copy_file "$src" "$RULES_DST/$PREFIX-$base"
    MANIFEST+=("rules:$name")
  done < <(find "$RULES_SRC" -maxdepth 1 -type f -name '*.md' -print0)
}

install_skills() {
  local src base name
  [[ -d $SKILLS_SRC ]] || { echo "WARN: no skills folder at $SKILLS_SRC"; WARNED=$((WARNED+1)); return 0; }
  while IFS= read -r -d '' src; do
    base=${src##*/}
    case "$base" in .*) continue ;; esac
    if [[ $base == "$PREFIX-"* ]]; then
      echo "WARN: skills/$base already carries the prefix, skipped (would install as $PREFIX-$base)"
      WARNED=$((WARNED+1)); continue
    fi
    echo "skill: $base  ->  $SKILLS_DST/$PREFIX-$base"
    copy_tree "$src" "$SKILLS_DST/$PREFIX-$base"
    MANIFEST+=("skills:$base")
  done < <(find "$SKILLS_SRC" -maxdepth 1 -mindepth 1 -type d -print0)
}

warn_orphans() {              # installed items of OUR prefix with no repo counterpart
  local f d n
  for f in "$RULES_DST/$PREFIX-"*.md; do
    n=${f##*/}; n=${n#"$PREFIX"-}
    case "$n" in "$PREFIX-"*) echo "WARN: double prefix installed: $f";; esac
    n=${n%.md}
    [[ -f $RULES_SRC/$n.md ]] && continue
    echo "ORPHAN: $f  — no rules/$n.md in the repo; delete it by hand if unwanted"
    WARNED=$((WARNED+1))
  done
  for d in "$SKILLS_DST/$PREFIX-"*; do
    [[ -d $d ]] || continue
    n=${d##*/}; n=${n#"$PREFIX"-}
    [[ -d $SKILLS_SRC/$n ]] && continue
    echo "ORPHAN: $d  — no skills/$n in the repo; delete it by hand if unwanted"
    WARNED=$((WARNED+1))
  done
}

write_state() {
  [[ $MODE == install ]] || return 0
  mkdir -p -- "$REG_DIR" "$MAN_DIR" || { echo "ERROR: cannot write $REG_DIR" >&2; FAILED=$((FAILED+1)); return 2; }
  local url prev
  url=$(git -C "$REPO" remote get-url origin 2>/dev/null || echo "no-remote")
  if [[ -f $REG_DIR/$PREFIX.cfg ]]; then
    prev=$(sed -n 's/^repo=//p' "$REG_DIR/$PREFIX.cfg" | head -n1)
    [[ -n $prev && $prev != "$REPO" ]] && { echo "NOTE: prefix '$PREFIX' was installed from $prev before; registry now points at $REPO"; WARNED=$((WARNED+1)); }
  fi
  { printf 'prefix=%s\nrepo=%s\nrepo_url=%s\ninstalled=%s\nscript_version=%s\n' \
      "$PREFIX" "$REPO" "$url" "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$SCRIPT_VERSION"; } \
    > "$REG_DIR/$PREFIX.cfg" || { echo "ERROR: cannot write registry" >&2; FAILED=$((FAILED+1)); }
  if (( ${#MANIFEST[@]} > 0 )); then
    # merge, never clobber: the manifest keeps every item this repo has ever installed
    local mtmp="$MAN_DIR/$PREFIX.txt.tmp.$$"
    { cat "$MAN_DIR/$PREFIX.txt" 2>/dev/null; printf '%s\n' "${MANIFEST[@]}"; } | sort -u > "$mtmp" \
      && mv -f "$mtmp" "$MAN_DIR/$PREFIX.txt" \
      || { rm -f "$mtmp"; echo "ERROR: cannot write manifest" >&2; FAILED=$((FAILED+1)); }
  fi
}

copy_file() {                 # src -> installed dst (dry-run prints instead of writing)
  local s=$1 d=$2
  if [[ $MODE == dry-run ]]; then echo "  + ${s#"$REPO"/}  ->  $d"; COPIED=$((COPIED+1)); return 0; fi
  mkdir -p -- "$(dirname -- "$d")" || { echo "ERROR: mkdir $(dirname -- "$d")" >&2; FAILED=$((FAILED+1)); return 2; }
  cp -p -- "$s" "$d" 2>/dev/null || cp -f -- "$s" "$d" || { echo "ERROR: copy $s -> $d" >&2; FAILED=$((FAILED+1)); return 2; }
  COPIED=$((COPIED+1))
}

copy_tree() {                 # all files of a skill folder, keeping relative paths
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

cline_detected() {            # CLI on PATH, or a cline home / VSCode extension present
  command -v cline >/dev/null 2>&1 && return 0
  local d
  for d in "$HOME/.cline" "$HOME/.vscode/extensions/saoudrizwan.claude-dev*" \
           "$HOME/.config/Code/User/globalStorage/saoudrizwan.claude-dev" \
           "$HOME/.config/Cline"; do
    [[ -e $d ]] && return 0
  done
  return 1
}

link_cline() {                # cline loads rules from <home>/.cline/rules -> point it at ours
  [[ -z $CLINK ]] && return 0
  local target old cur parent kind
  case "$CLINK" in
    /*)    target=$CLINK ;;
    "~"/*) target=${CLINK#\~} ;;
    *)     target="$HOME/$CLINK" ;;
  esac
  parent=$(dirname -- "$target")
  old="${target}_old"

  if ! cline_detected; then
    echo "NOTE: cline not detected on this system — skipped the rules link $target (cline_link= in rulesync.cfg controls it)"
    WARNED=$((WARNED+1)); return 0
  fi

  if [[ $MODE == dry-run ]]; then
    if [[ -L $target ]]; then
      cur=$(readlink -- "$target")
      [[ $cur == "$RULES_DST" ]] && echo "link   : up to date ($target -> $cur)" \
                                 || echo "link   : would re-point $target -> $RULES_DST (was -> $cur)"
    elif [[ -e $target ]]; then
      kind=folder; [[ -d $target ]] || kind=file
      if [[ -e $old ]]; then
        echo "link   : $target is a real $kind and $old already exists — would leave both untouched"
      else
        echo "link   : would move $target ($kind) to $old, then point $target -> $RULES_DST"
      fi
    else
      echo "link   : would create $target -> $RULES_DST"
    fi
    return 0
  fi

  if [[ ! -d $RULES_DST ]]; then
    echo "WARN: $RULES_DST does not exist — skipped the rules link"; WARNED=$((WARNED+1)); return 0
  fi

  [[ -d $parent ]] || mkdir -p -- "$parent" || { echo "WARN: cannot create $parent"; WARNED=$((WARNED+1)); return 0; }
  if [[ -L $target ]]; then
    cur=$(readlink -- "$target")
    if [[ $cur == "$RULES_DST" ]]; then echo "link   : up to date ($target -> $cur)"; return 0; fi
    rm -f -- "$target" || { echo "WARN: cannot replace the link $target"; WARNED=$((WARNED+1)); return 0; }
    if ln -s -- "$RULES_DST" "$target"; then
      echo "link   : re-pointed $target -> $RULES_DST  (was -> $cur)"
      WARNED=$((WARNED+1))
    else
      echo "ERROR: cannot create the link $target" >&2; FAILED=$((FAILED+1))
    fi
  elif [[ -e $target ]]; then
    # a real folder (or file) sits where the link belongs: keep it as <path>_old, never delete it
    kind=folder; [[ -d $target ]] || kind=file
    if [[ -e $old ]]; then
      echo "WARN: $target is a real $kind and $old already exists — both left untouched; move one away and re-run"
      WARNED=$((WARNED+1)); return 0
    fi
    if ! mv -- "$target" "$old"; then
      echo "WARN: cannot move $target to $old — left untouched"; WARNED=$((WARNED+1)); return 0
    fi
    if ln -s -- "$RULES_DST" "$target"; then
      echo "link   : created $target -> $RULES_DST"
      echo "NOTE   : the previous $target ($kind) was moved to $old — review it, then remove it by hand when unwanted"
      WARNED=$((WARNED+1))
    else
      echo "ERROR: cannot create the link $target; the old $kind is safe at $old" >&2; FAILED=$((FAILED+1))
    fi
  elif ln -s -- "$RULES_DST" "$target"; then
    echo "link   : created $target -> $RULES_DST"
  else
    echo "ERROR: cannot create the link $target" >&2; FAILED=$((FAILED+1))
  fi
}

echo "repo   : $REPO"
echo "prefix : $PREFIX"
echo "target : $AGENT_HOME"
[[ $MODE == dry-run ]] && echo "mode   : dry-run (nothing written)"

install_rules
install_skills
warn_orphans
write_state
link_cline

if [[ $MODE == dry-run ]]; then verb=would_copy; else verb=copied; fi
echo "done   : $verb=$COPIED warnings=$WARNED failures=$FAILED"
(( FAILED > 0 )) && exit 2
exit 0
