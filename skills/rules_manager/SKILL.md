---
name: hector-rules_manager
description: >-
  Install rules and skills from a rules repo into the agent folder (~/.agents), or back up
  edits made there into the repo. Use for "install the rules", "install just this rule",
  "sync my rules/skills", "apply the repo rules", "back up the rule you just edited",
  "push that rule change to the repo", and after ANY edit to ~/.agents/rules or
  ~/.agents/skills. Runs the repo's install/backup scripts, reports the mapping, and
  commits the repo change per the git rules.
---

# Skill: Rules Manager — install ⇄ backup

## Facts you need

- Two one-way copy tools, **never destructive**:
  - **install** `<repo>/rules/<name>.md` → `~/.agents/rules/<prefix>-<name>.md` and `<repo>/skills/<name>/` → `~/.agents/skills/<prefix>-<name>/`.
  - **backup** runs the reverse, prefix stripped — use it so edits made in `~/.agents` reach version control.
- The prefix is the `prefix=` value in `<repo>/rulesync.cfg`; this repo's skill installs as `hector-rules_manager`, so **your prefix = your own installed skill folder name with the `-rules_manager` suffix removed**. Sibling repos share the identical scripts with a different prefix.
- **Nothing is ever deleted** by either direction. Renaming/removing on one side leaves the other side's copy; the scripts print `ORPHAN` / `NOTE:` lines — relay them verbatim and let the user delete by hand.
- Registry (per machine, written by install, read by everything): `~/.agents/ai_rules/sources/<prefix>.cfg`, key `repo=` = absolute repo path. Owned-item list: `~/.agents/ai_rules/manifest/<prefix>.txt`.
- **Cline link**: Cline reads rules from `~/.cline/rules`, **not** `~/.agents/rules`. When Cline is detected, `install` points `~/.cline/rules` at `~/.agents/rules` (`ln -s`; a junction on Windows) and prints `created` / `re-pointed (was -> …)` / `up to date`. If a **real folder** sits there, install **moves it to `~/.cline/rules_old`**, links, and prints a `NOTE` saying so — relay that line verbatim. Only refuses when `rules_old` already exists. `cline_link=` empty in `rulesync.cfg` disables the link repo-wide.
- Never touch another prefix's items; never rewrite rule/skill content or frontmatter while syncing; never edit `~/.agents/.skill-lock.json`.

## Locate the repo

```bash
# Linux/macOS — P is your prefix, e.g. hector
cat "$HOME/.agents/ai_rules/sources/P.cfg" | sed -n 's/^repo=//p'
```
```bat
rem Windows cmd
for /f "tokens=1,* delims==" %%k in ('findstr /b "repo=" "%USERPROFILE%\.agents\ai_rules\sources\P.cfg"') do echo %%l
```
Registry missing → find a repo and run install (it records the path):
```bash
find "$HOME" -maxdepth 4 -name rulesync.cfg -not -path '*/.git/*' 2>/dev/null
```
```powershell
Get-ChildItem "$env:USERPROFILE" -Filter rulesync.cfg -Recurse -Depth 4 -ErrorAction SilentlyContinue | Select-Object -ExpandProperty FullName
```
Several `sources/*.cfg` files = several rules repos installed; each owns only its own prefix.

## Always dry-run first, show the plan, then run

```bash
R=$(sed -n 's/^repo=//p' "$HOME/.agents/ai_rules/sources/P.cfg")
"$R/scripts/install.sh" --dry-run && "$R/scripts/install.sh"
"$R/scripts/backup.sh"  --dry-run && "$R/scripts/backup.sh"
```
```bat
for /f "tokens=1,* delims==" %%k in ('findstr /b "repo=" "%USERPROFILE%\.agents\ai_rules\sources\P.cfg"') do set R=%%l
"%R%\scripts\install.bat" --dry-run && "%R%\scripts\install.bat"
"%R%\scripts\backup.bat"  --dry-run && "%R%\scripts\backup.bat"
```
```powershell
$R = (Get-Content "$env:USERPROFILE\.agents\ai_rules\sources\P.cfg" | Where-Object { $_ -like 'repo=*' }).Split('=',2)[1]
& "$R\scripts\install.bat" --dry-run; & "$R\scripts\install.bat"
```
Windows: use the `.bat`. The `.sh` pair needs bash (Git Bash) and covers Linux + macOS.
Flags: `--dry-run` and `--help` only — everything else comes from `rulesync.cfg`. Details: `scripts/README.md`.

## Recipes

1. **Install everything** → dry-run, run, report `would_copy=` (dry-run) / `copied=` (real) with `warnings=`, list `~/.agents/rules/P-*.md`, and say a session reload is needed for rules/skills to load. Relay any `link :` / `NOTE :` cline line.
2. **Install one item only** → a plain copy (commands in the repo `README.md`): prefix the **file** for a rule, the **folder** for a skill.
3. **"You just edited a rule — save it back"** → `backup.sh` (dry-run first), then commit; see below.
4. **Who owns this rule / which repo?** → `sources/*.cfg` + `manifest/<prefix>.txt`.
5. **Drift check** → `--dry-run` on both directions plus `git -C "$R" diff -- rules skills`; the two sides only agree when neither shows anything to copy.

## After a backup, commit the repo

```bash
# Linux/macOS
cd "$R" && git status --short
GIT_AUTHOR_NAME=AI_bot GIT_COMMITTER_NAME=AI_bot git commit -m "docs(rules): [ai] update core ruleset"
```
```bat
rem Windows cmd
cd /d "%R%" && git status --short
set GIT_AUTHOR_NAME=AI_bot&& set GIT_COMMITTER_NAME=AI_bot&& git commit -m "docs(rules): [ai] update core ruleset"
```
Follow the repo's git rules: never push to the user's current branch, create `<type>/ai-<desc>` and push with `-u`, keep `ai/AI_TASKLOG.md` as its own dedicated commit, and never set `GIT_*_EMAIL` or touch `git config`.

## Safety

- Deleting a rule or skill is **manual**: the scripts only report orphans; quote them and confirm before removing anything by hand.
- The scripts exclude `.env`, so a skill's local credentials never enter the repo. If a secret ever does get copied, apply the secrets-disclosure rule (name the path, never echo the value, tell the user to rotate).
- Skill edits are synced too: editing `~/.agents/skills/P-rules_manager/SKILL.md` then backing up writes `<repo>/skills/rules_manager/SKILL.md`. Authored frontmatter keeps this repo's prefix; another rules repo authors its own `name:` (e.g. `repo2-rules_manager`).
- Back up **before** editing a rule inside `~/.agents` if the repo copy may be older — otherwise install would overwrite the repo with whatever is installed.
