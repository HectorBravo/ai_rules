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
