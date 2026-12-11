# AI Tasks Log

## Summary

| Created | Task | Status | Type | Subtasks | Time Spent | Blockers |
|---------|------|--------|------|----------|------------|----------|
| — | (nothing open) | — | — | — | — | — |

> ✅ **1 completed task(s)** — [View completed tasks](#completed-tasks)

---

## Task T1: install/backup scripts + rules_manager skill

- **Status**: <span style="background-color:#22863a;color:#fff;padding:2px 8px;border-radius:12px;font-size:12px;">done</span>
- **Type**: <span style="background-color:#22863a;color:#fff;padding:2px 8px;border-radius:12px;font-size:12px;">feat</span>
- **Created**: 11-12-2026 12:56:00
- **Last Updated**: 11-12-2026 17:40:00
- **Time Spent**: 2h 50m
- **Branch**: `feat/ai-rules-sync-scripts` — merged into `main` (merge `568a013`) and deleted after the merge, locally and on the remote
- **Commit(s)**: [1652f37](https://github.com/HectorBravo/ai_rules/commit/1652f375d7b35445808ca3cfabc13a9dd14ec3cd) (log), [e136756](https://github.com/HectorBravo/ai_rules/commit/e1367567b690a623772f6a9bc67d464614120b8e) (code), merge [568a013](https://github.com/HectorBravo/ai_rules/commit/568a013f304810834383ce73f583f8c042f80710) on `main`; root [494ca53](https://github.com/HectorBravo/ai_rules/commit/494ca53563a55fcd5e60da36a522ac5120539343) `ai_rules repo init`
- **Blockers**: none
- **Findings & Notes**:
  - Delivered by this task: `rulesync.cfg`, `scripts/install.sh`, `scripts/backup.sh`, `scripts/install.bat`, `scripts/backup.bat`, `scripts/README.md`, `skills/rules_manager/SKILL.md`, `README.md`, `.gitattributes`, `.gitignore`, `vendored/.gitkeep`.
  - The repo's own content — `rules/*.md` and `skills/{cline_session_transfer,project_indexer,zenner_extract}` — stays **untracked on purpose**: the user commits their own rules and skills.
  - Two one-way tools per OS. `install`: repo `rules/`+`skills/` → `~/.agents/rules`+`~/.agents/skills`. `backup`: the reverse. The prefix goes on the rule **file name** and on the skill **folder name**, and is stripped again on the way back; file/folder **content is never rewritten**.
  - **Copy/overwrite only — nothing is ever deleted.** A rename or deletion on one side leaves the other side's copy in place, reported as an `ORPHAN` warning; the user removes it by hand.
  - Flag surface is exactly `--dry-run` and `-h`/`--help` in all four scripts. `prefix=`, `exclude=`, `exclude_dir=`, `cline_link=` come from `rulesync.cfg`; the folders (`rules/`, `skills/`, `~/.agents`) are hardcoded; the repo is the folder holding the script. Unknown arguments exit `1`.
  - `scripts/*` must stay **byte-identical** across sibling rules repos — the only per-repo difference is `rulesync.cfg` (`prefix=`). Docs and the skill are written prefix-agnostic so they travel unchanged.
  - **Cline does not read `~/.agents/rules`** (confirmed for 3.0.76). When Cline is detected, `install` points `~/.cline/rules` at `~/.agents/rules`: creates it, keeps it if already correct, re-points it (printing the previous target), or — if it is a real folder — renames it to `~/.cline/rules_old`, links, and prints where the old rules went. Refuses only when `rules_old` already exists. Windows uses `mklink /J` (junction — no admin, unlike `/D`). `backup` never touches the link.
  - Machine state, never tracked: `~/.agents/ai_rules/sources/<prefix>.cfg` (records the repo path so `backup` and the skill run with no arguments) and `~/.agents/ai_rules/manifest/<prefix>.txt` (owned item list, informational — nothing prunes from it).
  - `~/.agents/skills/` is a live load path; `~/.agents/.skill-lock.json` tracks only GitHub-installed skills, so installed copies stay untracked there and the scripts never write the lock file.
  - `.bat` pair is **code-reviewed only — never executed**: no Windows host in this environment. `robocopy /E` copies, `/L` backs `--dry-run`, `ERRORLEVEL >= 8` is failure. Never describe the batch files as Windows-tested.

### User Confirmations

**Pending (awaiting user response):**

- [ ] (11-12-2026 13:16:00) Is this repo checked out on both Windows and Linux? If so, Rule 6 wants the local `core.filemode` unset so each machine's global governs — that mutates an existing clone, so it was not done without a yes. (Local value is currently `true`.)
- [ ] (11-12-2026 13:16:00) Remove the legacy duplicate sources under `configs/AI/` (old `hector-*.md` rules, `hector-*`/`katim-*` skill folders) and the `AI/rules2` symlink now that `~/.agents` + `~/.cline/rules` are authoritative?
- [ ] (11-12-2026 13:16:00) `rules/os_host.md` has no frontmatter at all (it starts `# Host Rules`) while the other two rules carry `name:`/`description:` — add `name: hector-os_host` + a description for consistency?
- [ ] (11-12-2026 15:33:00) A per-item `backup --item <name>` was dropped along with the other flags (a full backup is one cheap pass and one file can be copied by hand). Want it back?
- [ ] (11-12-2026 17:40:00) Two skill `name:` fields do not match their folder, so they load without the prefix (`skills/zenner_extract/SKILL.md` → `name: zenner-extract`, `skills/cline_session_transfer/SKILL.md` → `name: cline-session-transfer`; compare `hector-project_indexer` / `hector-rules_manager`). Cosmetic — `backup` maps by folder — but aligning them means editing the files by hand, since the scripts never touch content. Do it?

**Confirmed (user provided):**

- (11-12-2026 13:05:00) Sync semantics → no mirroring: one install and one backup, copy/overwrite only, never delete, orphans reported as warnings only.
- (11-12-2026 13:11:00) Rename `rules/general.md` → `rules/core.md` before the work (file, frontmatter `name: hector-core`, H1); the sibling repo had no rule file to rename.
- (11-12-2026 13:11:00) Skill name → `rules_manager`.
- (11-12-2026 13:13:00) README must document installing a **single** rule/skill by plain copy into `~/.agents` — no console snippets, and kept prefix-free on purpose (the tracking note lives in `scripts/README.md`).
- (11-12-2026 15:04:00) Simplify: `~/.cline/rules` as a real folder → rename to `rules_old` + link + notify; scripts keep only `--dry-run` (+ help); prefix read from `rulesync.cfg`.
- (11-12-2026 16:00:00) `rulesync.cfg` keeps only `prefix`, `exclude`, `exclude_dir`, `cline_link` — the `.agents`/`rules`/`skills` folders are hardcoded; configuration changes happen by editing the file, not by command line or environment.

### Subtasks / Plan

- [x] Subtask 1 — Recon: agent load paths (`~/.agents/rules` not read by Cline, `~/.agents/skills` read), prior art in the old configs repo, the sibling rules repo, rule frontmatter convention.
- [x] Subtask 2 — Design agreed with the user: per-repo prefix, machine registry, copy-only semantics, flag set, hardcoded layout.
- [x] Subtask 3 — `rulesync.cfg` (prefix + backup exclusions + cline link path).
- [x] Subtask 4 — `scripts/install.sh` + `scripts/backup.sh` (`chmod +x`, `bash -n` clean, verified live).
- [x] Subtask 5 — `scripts/install.bat` + `scripts/backup.bat` (`robocopy /E`, `/L` for dry-run, `/XF`/`/XD`, `ERRORLEVEL >= 8` = failure, `mklink /J`, no admin). **Code-reviewed only.**
- [x] Subtask 6 — Cline rules link in both installers: absent / up-to-date / re-point / real folder → `_old` + notify / refuse when `_old` exists / not detected.
- [x] Subtask 7 — `skills/rules_manager/SKILL.md` (derives its prefix from its own installed folder name, reads the registry for the repo path, always shows `--dry-run` first).
- [x] Subtask 8 — `README.md` (7 sections) + `scripts/README.md` (flags, exclusions, guards, machine state, requirements).
- [x] Subtask 9 — Live verification on Linux: both directions byte-identical round-trips, every link branch, prefix isolation, double-prefix guard, dry-run purity, flag rejection, scratch-`HOME` install into the hardcoded layout.
- [x] Subtask 10 — Push the AI branch and merge it into `main` (history rewritten: root `494ca53` with this work merged on top); the branch was deleted once merged.
- [ ] Subtask 11 — Mirror the identical files into the sibling rules repo (its own `prefix=` in `rulesync.cfg`, own task-log entry, its `rules_manager` authored with that repo's `name:` prefix).
- [ ] Subtask 12 — Execute the `.bat` pair on a real Windows host and reconcile any `robocopy` differences (empty directories are copied by `/E` but skipped by the bash version).

### Full Context Notes for AI Agents

**Goal.** Two one-way copy tools per OS plus one skill, so the `rules/` and `skills/` of a repo install
into `~/.agents/rules/` and `~/.agents/skills/` under a per-repo prefix, and back again.

**Paths.** Repo root holds `README.md`, `rulesync.cfg`, `ai/AI_TASKLOG.md`, `scripts/`, `rules/`,
`skills/`, `vendored/`. Install root is `$HOME/.agents` (Linux/macOS) / `%USERPROFILE%\.agents`
(Windows). Machine state lives outside git in `~/.agents/ai_rules/{sources,manifest}/`.
Install target names: `<prefix>-<rule>.md`, `<prefix>-<skill>/`.

**Config (`rulesync.cfg`, the only per-repo difference).** `prefix=`, `exclude=.env *.log .DS_Store
Thumbs.db desktop.ini`, `exclude_dir=.git __pycache__ node_modules`, `cline_link=.cline/rules`. One
`key=value` per line, no inline comments. `prefix` is the only mandatory key (missing → exit `1`).
`.env` matches **exactly**, so `.env.example` still travels.

**Behaviour.** Prefix added to the rule file / skill folder, stripped once on backup, own prefix only
(`<other-prefix>-*` is never touched); a repo item already named `<prefix>-x` is warned and skipped
instead of becoming `<prefix>-<prefix>-x`; skills recurse keeping relative paths; symlinks inside a
skill are skipped; `install` writes the registry + manifest and owns the Cline link; `backup` resolves
the repo from its own location and ends with `git status --short`. Exit codes: `0` ok (warnings
allowed), `1` config/usage error, `2` copy failure.

**Cline link (`install` only, path from `cline_link`).** Detected by `cline` on `PATH`, or `~/.cline` /
`%USERPROFILE%\.cline`, or the VSCode extension folders. Absent → `ln -s` / `mklink /J`; correct →
`up to date`; elsewhere → replaced with the previous target printed; **real folder → renamed to
`<path>_old`, then linked, `NOTE` printed** (refused only if `_old` exists). Never deletes; `--dry-run`
states which branch it will take.

**OS notes.** bash covers Linux **and** macOS — no `rsync`, no `tar`, no `cmp`: `find -type f` +
`mkdir -p` + `cp -p`/`cp -f` + `mv` + `sed` + `sort` + `ln` + `readlink`. Windows: `cmd` + `robocopy`,
`mklink /J`, `ren`, `dir /al`, `fsutil reparsepoint query` — no admin, no Developer Mode. Batch
self-locates with `set "REPO=%~dp0.."` + `pushd`; `setlocal enabledelayedexpansion`. `.gitattributes`
pins `*.bat`=CRLF and `*.sh`=LF, so the working tree may hold LF bytes and git converts on checkout.

**Verification recipe (Linux).** Scratch under `/tmp/ai_artifacts/YYYYMMDD_HHMMSS_<topic>/`, never
inside the repo. `rules/` and most `skills/` are **untracked** — restore from a scratch copy, never
`git checkout`. Run state-mutating steps as **one sequential command string**: `run_commands` array
entries execute concurrently and two test batches have already raced on shared scratch state.
1. `bash -n scripts/*.sh`; `--help` → 0; every removed flag → 1.
2. Scratch `HOME` with `.cline/rules` as a **real folder** holding nested content: `--dry-run` prints
   the move-to-`_old` intent and changes nothing → apply prints `created` + the `NOTE` and the content
   is readable at `.cline/rules_old/…` and through the link → apply again (`up to date`) → replace the
   link with a real folder while `_old` exists (`WARN`, both untouched, exit 0) → link pointing
   elsewhere (`re-pointed … (was -> …)`).
3. The not-detected case needs a scratch `PATH` holding only the coreutils the script uses (`cline`
   lives in `/usr/bin`, so stripping `/usr/bin` alone leaves `/bin` and detection still fires).
4. Real home: `install` → append a marker to `~/.agents/rules/<prefix>-core.md` → `backup.sh` → marker
   appears in `rules/core.md` → restore from scratch → `install.sh` → `cmp` byte-identical; same for a
   skill. Then md5 the installed tree before/after `--dry-run` (must match) and `diff -rq` the repo
   against pre-test copies.

**Do NOT.** Rewrite rule/skill content or frontmatter during sync; touch `~/.agents/.skill-lock.json` or
any `<other-prefix>-*` item; delete anything anywhere; hardcode an absolute home path or the git URL
into `scripts/` or the skill (derive from `git remote get-url origin`, the script location, or the
registry); let a `.env` into the repo; use broad name-based process kills.

**History.** The repository history was rebuilt clean on 11-12-2026 at the user's request: root
`494ca53 ai_rules repo init` → `1652f37` (this log) → `e136756` (code) → merge `568a013` on `main`;
`feat/ai-rules-sync-scripts` was then deleted (local and remote). The user committed their own content
right after: `3d3fe29 add own rules` (`rules/*.md`) and `89e76d8 add own skills` (three skills). The
pre-rewrite tip (`c2af555`) survives only locally as branch `backup/pre-rewrite`
(`git branch -D backup/pre-rewrite` when the new history is confirmed good).

**State.** `main` is the only branch on the remote and carries everything: the sync tooling plus the
user's rules and skills. Linux verification green (9 files installed, both round-trips byte-identical,
every link branch, dry-run pure, guards firing) and the live install is current — Cline reaches the
rules through `~/.cline/rules -> ~/.agents/rules`. Open: subtask 11 (sibling repo mirror), subtask 12
(real Windows run) and the pending confirmations above.

---

## Completed Tasks

| Created | Task | Type | Subtasks | Time Spent |
|---------|------|------|----------|------------|
| 11-12-2026 12:56:00 | [T1: install/backup scripts + rules_manager skill](#task-t1-installbackup-scripts--rules_manager-skill) | <span style="background-color:#22863a;color:#fff;padding:2px 8px;border-radius:12px;font-size:12px;">feat</span> | 10/12 | 2h 50m |
