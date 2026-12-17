# scripts/ — install and backup

Four files, **byte-identical in every rules repo**; the only thing that changes per repo is
`../rulesync.cfg` (`prefix=`, exclusions, `cline_link=`). Two directions, both **copy-only — never delete**:

| direction | command | mapping |
|---|---|---|
| repo → agent folder | `install.sh` / `install.bat` | `rules/<name>.md` → `~/.agents/rules/<prefix>-<name>.md` · `skills/<name>/` → `~/.agents/skills/<prefix>-<name>/` |
| agent folder → repo | `backup.sh` / `backup.bat` | the reverse, prefix stripped |

The folders are **hardcoded**, not configurable: `rules/` and `skills/` in the repo,
`~/.agents/rules` and `~/.agents/skills` as destination (`$HOME/.agents` on Linux/macOS,
`%USERPROFILE%\.agents` on Windows). A repo must use that layout.

## Flags (all four scripts)

| flag | meaning |
|---|---|
| `--dry-run` | print the plan (including what the cline link would do), write nothing |
| `-h`, `--help` | usage |

Nothing else is configurable on the command line: the **prefix** and the **cline link path** come from
`rulesync.cfg`, the **folders are hardcoded** (see above), and the repo is the folder holding the
script. Exit codes: `0` ok (warnings possible) · `1` config error · `2` copy failure.

## install-vendor-skills.sh / .bat — third-party skills (per-user list)

Different mechanism from install/backup: the **skills CLI** (`npx skills`) installs these, they are
**not prefixed**, and each user keeps their own curated list. Same pattern as `.env`: a tracked template
plus a git-ignored local file, both in the **repo root**. The scripts **sync** that list — safe to re-run.

| what | where |
|---|---|
| template (tracked, self-labelled, comments only) | `vendor-skills.txt` |
| your real list (git-ignored, created on first run) | `vendor-skills.local.txt` |

One entry per line: `<author>/<repo>@<skill>` for one skill, `<author>/<repo>` for every skill of that
repo; `#` starts a comment (inline too). Each entry runs `npx skills add <entry> -g -y` (`-g` global,
`-y` never ask).

```bash
scripts/install-vendor-skills.sh --dry-run    # show the plan, change nothing
scripts/install-vendor-skills.sh              # sync: add missing, remove stale, then update
```
```bat
scripts\install-vendor-skills.bat --dry-run
scripts\install-vendor-skills.bat
```

**What a run does** (idempotent — re-running changes nothing):

1. reads what is installed from `npx skills list -g --json` — **no cache file**; the CLI is the single
   source of truth, so the plan stays correct even if you install or remove skills by hand;
2. adds only the entries that are not installed yet (keyed on `<author>/<repo>`, case-insensitive, because
   that is how `skills` tracks sources — an `@skill` suffix selects one skill of a repo already installed);
3. removes tracked skills whose `<author>/<repo>` left your list (`npx skills remove <name> -g -y`).
   Skills with no source — e.g. this repo's own rules — are **never** removed;
4. runs `npx skills update -g` so everything listed is at its latest version, then prints the reminder.

Flags: `--list <f>` another list file · `--dry-run` plan only · `--no-update` skip step 4 · `-h`.
Exit codes: `0` ok (warnings possible) · `1` prerequisite/config error · `2` add or remove failure.
- **Prerequisite**: `npx` must exist — Windows: Node.js from nodejs.org (web installer); Linux/macOS:
  `sudo apt update && sudo apt install nodejs npm -y`. The script never installs anything; it exits `1`
  with those instructions when `npx` is missing. The `skills` CLI itself needs no install — `npx` fetches
  it on first use, and the first skill installed puts the `find-skills` helper in place.
- **Telemetry disabled** — this is the **skills CLI's own** telemetry (anonymous usage events + security-audit
  requests), not anything belonging to the vendored skills: `DISABLE_TELEMETRY=1` + `DO_NOT_TRACK=1` in the
  environment of every call, plus `npx skills config set -g telemetry false` (writes
  `~/.config/skills/config.yaml` / `%USERPROFILE%\.config\skills\config.yaml`).
  Source: <https://github.com/vercel-labs/skills/blob/main/docs/troubleshooting.md#telemetry>.
- **Deleting**: dropping an entry from the list removes that skill on the next run (step 3 above). To keep a
  skill without listing it, install it by hand — untracked skills are never removed. Update any time with
  `npx skills update -g` (`-y` only skips the confirmation prompt).
- Flags: `--dry-run`, `--list <file>` (another list), `-h`. Exit codes: `0` ok · `1` missing
  `npx`/bad flag/template · `2` an add failed.

## Examples

```bash
scripts/install.sh --dry-run          # see the plan
scripts/install.sh                    # install everything
scripts/backup.sh  --dry-run          # see what would come back
scripts/backup.sh                     # bring ~/.agents edits into the repo
```
```bat
scripts\install.bat --dry-run
scripts\install.bat
scripts\backup.bat --dry-run
scripts\backup.bat
```

One item only, without any flag: copy it by hand. Add the prefix to the name yourself if you want the
scripts to keep tracking that item — without it the copy is yours alone: installed and used, but never
picked up by `backup` nor reported as an orphan.

## What is copied

- Rules: only `.md` files **directly** in the repo's `rules/` — nested rule files are reported and skipped.
- Skills: every folder in the repo's `skills/`, recursively, keeping relative paths; only the top folder
  gets the prefix. Dot-folders skipped; symlinks inside a skill are not copied; the bash version
  skips empty folders (robocopy `/E` copies them — the only behaviour difference).
- Skipped everywhere (`exclude` / `exclude_dir` in `rulesync.cfg`): `.env`, `*.log`, `.DS_Store`,
  `Thumbs.db`, `desktop.ini`, `.git`, `__pycache__`, `node_modules`. `.env` matches **exactly**, so
  `.env.example` still travels.
- Destination-only files (a skill's local `.env`, generated state) are left untouched, because
  nothing deletes anything.

## Guards

- **Own prefix only**: `<other-prefix>-*` items are invisible to both scripts — safe to run in
  parallel from sibling repos.
- **Double prefix**: a repo item already named `<prefix>-x` is skipped with a warning instead of
  becoming `<prefix>-<prefix>-x`.
- **Orphans**: installed items of your prefix with no repo counterpart are reported. Nothing is
  removed — the repo `README.md` ("Nothing is deleted") says why: you remove them by hand after
  checking them.
- **Prefix claim change**: if `sources/<prefix>.cfg` points at a different repo path, the scripts say
  so and the registry is updated to the repo you just ran.

## Cline rules link

Cline does not read `~/.agents/rules`; it reads `<home>/.cline/rules`. When `cline_link` is set in
`rulesync.cfg` (default `.cline/rules`) **and** cline is detected, `install.bat` / `install.sh` point
that path at `~/.agents/rules`, so one copy feeds both. Only `install` touches the link; `backup`
never does.

Detection: `cline` on `PATH`, or `%USERPROFILE%\.cline` / `~/.cline`, or the VSCode extension
(`…\saoudrizwan.claude-dev*`, `…\globalStorage\saoudrizwan.claude-dev`). Not detected → `NOTE:` and no
link.

Behaviour (idempotent):

| state of `<home>/.cline/rules` | what happens |
|---|---|
| absent | created (`ln -s` / `mklink /J`), parent created if missing |
| link already pointing at `~/.agents/rules` | `up to date`, nothing done |
| link pointing elsewhere | replaced, **previous target reported** |
| **real folder** (or file) | **moved to `<home>/.cline/rules_old`**, then linked, and you are told where the old rules went — nothing is deleted |
| real folder with `rules_old` already there | refused: both left untouched, message tells you to move one away |

`--dry-run` prints which of those it would do. `cline_link=` empty in `rulesync.cfg` turns the link
off for the whole repo.

Windows uses a **directory junction** (`mklink /J`), which needs no admin and no Developer Mode,
unlike `mklink /D`; re-pointing removes the junction with `rmdir` (never `/s`), and the old folder is
renamed with `ren`, so no content is ever touched.

## Machine state (never committed)

```
~/.agents/ai_rules/sources/<prefix>.cfg     prefix= repo= repo_url= installed= script_version=
~/.agents/ai_rules/manifest/<prefix>.txt    rules:<name> · skills:<name> — what this repo installed
```
`backup` and the `rules_manager` skill read these to find the repo without arguments.

## Requirements

- **Linux/macOS**: bash (works on macOS's stock bash 3.2), `find`, `cp`, `mv`, `sed`, `sort`, `ln`,
  `readlink`. No `rsync`, no `tar`. `chmod +x scripts/*.sh` after a fresh clone if the exec bit was
  lost.
- **Windows**: `cmd` + `robocopy` (built in since Windows Vista); the rules link uses `mklink /J`,
  `ren`, `dir /al` and `fsutil reparsepoint query` — all standard and **no admin rights, no Developer
  Mode** (only `mklink /D` would need them). `robocopy` exit codes below 8 are treated as success;
  `--dry-run` uses `robocopy /L`.
- Rule/skill **content is never modified** — the prefix is applied to names only, and each repo
  authors its own frontmatter (`name: <prefix>-<rule>`).
