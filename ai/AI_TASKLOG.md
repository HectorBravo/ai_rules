# AI Tasks Log

## Summary

| Created | Task | Status | Type | Subtasks | Time Spent | Blockers |
|---------|------|--------|------|----------|------------|----------|
| 17-12-2026 16:46:57 | [T6: Vendor-skills installer should sync, not re-install](#task-t6-vendor-skills-installer-should-sync-not-re-install) | <span style="background-color:#22863a;color:#fff;padding:2px 8px;border-radius:12px;font-size:12px;">done</span> | <span style="background-color:#22863a;color:#fff;padding:2px 8px;border-radius:12px;font-size:12px;">feat</span> | 5/7 | 0h 10m | none |
| 17-12-2026 16:28:22 | [T5: Linux `.sh` scripts break when CDPATH is set](#task-t5-linux-sh-scripts-break-when-cdpath-is-set) | <span style="background-color:#22863a;color:#fff;padding:2px 8px;border-radius:12px;font-size:12px;">done</span> | <span style="background-color:#9e6a03;color:#fff;padding:2px 8px;border-radius:12px;font-size:12px;">fix</span> | 5/5 | 0h 5m | none |
| 17-12-2026 12:08:06 | [T4: `install-vendor-skills.bat` rejects every entry](#task-t4-install-vendor-skillsbat-rejects-every-entry) | <span style="background-color:#22863a;color:#fff;padding:2px 8px;border-radius:12px;font-size:12px;">done</span> | <span style="background-color:#9e6a03;color:#fff;padding:2px 8px;border-radius:12px;font-size:12px;">fix</span> | 6/6 | 1h 5m | none |
| 15-12-2026 10:06:29 | [T3: Per-user vendored skills installer](#task-t3-per-user-vendored-skills-installer) | <span style="background-color:#22863a;color:#fff;padding:2px 8px;border-radius:12px;font-size:12px;">done</span> | <span style="background-color:#22863a;color:#fff;padding:2px 8px;border-radius:12px;font-size:12px;">feat</span> | 7/7 | 2h 0m | none |
| 12-12-2026 20:16:24 | [T2: .bat creates `*.mdph` junk folders](#task-t2-bat-creates-mdph-junk-folders) | <span style="background-color:#22863a;color:#fff;padding:2px 8px;border-radius:12px;font-size:12px;">done</span> | <span style="background-color:#9e6a03;color:#fff;padding:2px 8px;border-radius:12px;font-size:12px;">fix</span> | 5/5 | 0h 25m | none |

> ✅ **6 completed task(s)** — [View completed tasks](#completed-tasks)

---

## Task T7: `install-vendor-skills.bat` dead after the sync rewrite

- **Status**: <span style="background-color:#22863a;color:#fff;padding:2px 8px;border-radius:12px;font-size:12px;">done</span>
- **Type**: <span style="background-color:#9e6a03;color:#fff;padding:2px 8px;border-radius:12px;font-size:12px;">fix</span>
- **Created**: 17-12-2026 17:29:08
- **Last Updated**: 17-12-2026 18:00:38
- **Time Spent**: 0h 31m
- **Branch**: [`fix/ai-vendor-skills-bat-parsing`](https://github.com/HectorBravo/ai_rules/tree/fix/ai-vendor-skills-bat-parsing) — merged into `main` (`c8f086e`) and deleted (local + remote)
- **Commit(s)**: [1b4f19b](https://github.com/HectorBravo/ai_rules/commit/1b4f19b) (log), [6db7377](https://github.com/HectorBravo/ai_rules/commit/6db7377) (fix), merge [c8f086e](https://github.com/HectorBravo/ai_rules/commit/c8f086e)
- **Blockers**: none
- **Findings & Notes**:
  - User reported the `.bat` "does not run with the latest change on git" — i.e. T6 (`68088d4`, the
    sync rewrite) broke it on Windows. Reproduced: `--dry-run` printed the banner then died with
    *"La sintaxis del comando no es correcta."* (cmd's "The syntax of the command is incorrect").
  - **Bug 1 — top-level `exit /b 0` kills the rest of the file.** Lines 96 and 101 (the two
    "create the list from the template" early-exit paths) were top-level `exit /b 0`. cmd.exe stops
    *parsing* the batch at that point, so `:read_list`, the node diff and the whole sync loop below
    were dead code. Proven with probes p18–p24: any top-level `exit /b` before a later `for` loop
    truncates execution; the same logic reached through `goto :eof` runs to completion.
  - **Bug 2 — `>&2` inside a parenthesised `if (...)` block.** Lines 158/159 held
    `if "..."=="-" ( echo WARN ... >&2 & set /a WARNED+=1 & goto :eof )`. Inside the block the `>` of
    `>&2` collides with the `&` chain → parse error, script aborts. Fixed by moving the message into a
    `:bad_entry` label outside the block (probe p26 reproduces it in three lines).
  - **Bug 3 — the slash test never fires.** `if not "!L:/=!!"=="!L!"` compared equal to itself, so all
    7 entries were rejected with `WARN: skipping ... expected <author>/<repo>`. Replaced with a
    `for /f "tokens=1,* delims=/" %%q in ("!L!") do if not "%%r"=="" goto :entry_ok` split test.
  - **Bug 4 — delayed expansion eats every `!` in the generated JS.** `setlocal enabledelayedexpansion`
    is on for the whole script, so the `>>"%JSFILE%" echo ...` lines lost their `!`:
    `if(!want.has(repo))` → `if(want.has(repo))`, and `String(s.source||"")` was truncated at the `|`.
    Node then failed with `TypeError: Cannot read properties of undefined (reading 'push')` and, before
    that fix, `SyntaxError: missing ) after argument list`. Neither `^!` nor `%BANG%` survives the
    redirect (probes esc.bat/esc2.bat/esc3.bat/esc4.bat), so the JS was rewritten to avoid `!` entirely:
    `if(t==="")`, `want.has(repo)===false`, and `||` escaped as `^|^|`.
  - Also removed the now-unused `:trim` subroutine — line 155 called it but read `L`, never `RETVAL`,
    so its result was discarded; the leading-space trim is inlined instead.
  - `.sh` counterpart **untouched** — it has none of these bugs (its `exit 0` paths are inside
    functions/`if` blocks that bash parses normally).

### User Confirmations

**Pending (awaiting user response):**

- None yet.

**Confirmed (user provided):**

- (17-12-2026 18:00:01) merge to main and remove the ai branch → "it works, merge to main and remove the ai branch"

### Subtasks / Plan

- [x] Reproduce the failure on Windows and isolate the first parse error
- [x] Fix bug 1 (top-level `exit /b 0` → `goto :eof`)
- [x] Fix bug 2 (`>&2` inside a parenthesised block)
- [x] Fix bugs 3 + 4 (slash test, `!` in the generated JS)
- [x] Merge to `main`, then fast-forward and delete the AI branch

### Full Context Notes for AI Agents

> **Purpose**: self-contained knowledge base to resume/restart without other context.

**File**: `scripts/install-vendor-skills.bat` (Windows), counterpart `install-vendor-skills.sh`.
Repo root `D:\Repos\ai_rules`; remote `https://github.com/HectorBravo/ai_rules.git`.

**cmd.exe parsing rules that caused all four bugs — remember these:**

1. A **top-level `exit /b`** ends parsing of the batch file; code after it never runs. Use `goto :eof`
   when you only want to leave the current block/section and keep going. (Inside a *called* subroutine
   `exit /b 0` is fine — probe p22 confirms the caller continues.)
2. Inside a parenthesised `( ... )` block, a bare `>` in `>&2` collides with the `&` chain. Put the
   redirect outside the block (a label) or escape it.
3. With `setlocal enabledelayedexpansion`, **every `!` in an `echo`'d line is consumed** — including
   inside a `>>file` redirect. `^!` and a `%BANG%` variable do NOT survive. Write JS/bat payloads that
   avoid `!` (`===false`, `x===""`) or escape pipes as `^|^|`.
4. `if not "!VAR:/=!!"=="!VAR!"` does not detect a slash reliably here — use a `for /f delims=/` split.

**Verification performed on this Windows machine (Node v26.15.0, codepage 65001):**

- `--dry-run`: all 7 entries accepted → `done : added=0 removed=1 up-to-date=7 warnings=1 failures=0`;
  the single warning is the comment line, which is correct (no `<author>/<repo>`).
- Full run: telemetry disabled, `npx skills update -g` checked 7 sources and updated 1 skill, exit 0.
- `--help`: unchanged output.

**Do NOT.** Re-introduce a top-level `exit /b` before code that must still run; add `!` to the JS lines
in `:write_diff_js`; touch the `.sh` file for this bug class.

**State.** Done. Merged to `main` as `c8f086e`; the AI branch was fast-forwarded onto it and deleted
locally and on the remote. The fix is live and verified on Windows.

---

## Task T4: `install-vendor-skills.bat` rejects every entry

- **Status**: <span style="background-color:#22863a;color:#fff;padding:2px 8px;border-radius:12px;font-size:12px;">done</span>
- **Type**: <span style="background-color:#9e6a03;color:#fff;padding:2px 8px;border-radius:12px;font-size:12px;">fix</span>
- **Created**: 17-12-2026 12:08:06
- **Last Updated**: 17-12-2026 14:40:05
- **Time Spent**: 1h 5m
- **Branch**: [`fix/ai-fix-vendor-skills-entry-validation`](https://github.com/HectorBravo/ai_rules/tree/fix/ai-fix-vendor-skills-entry-validation) — fast-forwarded into `main` and deleted (locally + remote)
- **Commit(s)**: [a42ebf2](https://github.com/HectorBravo/ai_rules/commit/a42ebf2) on `main`
- **Blockers**: none
- **Findings & Notes**:
  - Reproduced with `scripts\install-vendor-skills.bat --dry-run`: all 7 entries of
    `vendor-skills.local.txt` reported `WARN: skipping '<entry>' - expected <author>/<repo>...`,
    `NOTE: no entries`, `done : added=0 warnings=7 failures=0`. **The symlink is NOT the cause** —
    `vendor-skills.local.txt` here is a Windows symlink to `..\configs\ai_rules\vendor-skills.local.txt`,
    but `for /f usebackq` and `if exist` both follow it correctly (the file was read; entries parsed).
  - **Bug 1 (why nothing installed)** — `install-vendor-skills.bat:105`
    `echo(!ENTRY!| findstr /r "/" >nul || ( ...reject... )`. Inside a block/`||` compound the bare `/`
    pattern is mangled by cmd's block parser → `findstr` fails with **error in the command line** and
    exits **2**, so `||` always fires. Proven: standalone `echo vercel-labs/skills@find-skills| findstr /r "/" >nul`
    → rc=0; the same inside a called label's multi-line `||` block → reject block runs + FINDSTR error.
  - **Bug 2** — `--list <file>` never worked: `shift&set "LIST=%~1"` shifted *before* reading `%~1`, so
    LIST stayed empty and the file name fell through to `unknown argument`. Fixed with a multi-line block
    (`set LIST=%~2` + two shifts). Note `set "LIST=%~2"` is still wrong — parameter substitution happens at
    parse time, so the quoted form never re-expands; use unquoted `set LIST=%~2`.
  - **Bug 3** — `call npx --yes skills@latest ...` mis-reported every successful install as
    `ERROR: failed to add <entry>` (exit 1) and aborted the rest of the batch. `skills` is a CLI, not an
    npm script; without `--` npm takes the run-script path (`npm notice run npx` / `run "add-skill"`).
    Fixed with `npx --yes -- skills@latest ...`.
  - **Bug 4 (found in `install.bat`, same class as Bug 1)** — line 175
    `echo(%NAME%| findstr /r "^\.\" >nul && goto :eof` misbehaves inside the called label, so **every**
    skill folder was skipped during install. Verified: before fix dry-run listed 0 skills; after fix all 4.
  - `install.bat:64` prefix check (`echo(%PREFIX%| findstr /r "^[A-Za-z0-9][A-Za-z0-9._-]*$" >nul ||`)
    was tested with a valid prefix and does **not** false-positive — left unchanged.
  - Unix counterparts are correct and **left untouched**: `install-vendor-skills.sh:107`
    `case "$entry" in */*)`, `install.sh:114` `case "$base" in .*) continue ;;`.

### User Confirmations

**Pending (awaiting user response):**

- None yet.

**Confirmed (user provided):**

- 17-12-2026 12:58:00 "I don't need the continue folder as I stopped using that plugin" → do not repair
  the broken `~/.continue/skills` link chain; leave it alone.

### Subtasks / Plan

- [x] Subtask 1 — Fix `install-vendor-skills.bat` `:add_entry`: replaced pipe+findstr+`||` validation with
      findstr-free substring tests (`!ENTRY:/=!` for `/`, reject leading `-`).
- [x] Subtask 2 — Fix `install.bat` `:install_skill`: replaced the broken `findstr /r "^."` guard with a
      native dot-prefix test.
- [x] Subtask 3 — Verify `.bat --dry-run` lists all 7 entries with `added=7 warnings=0`; negative cases
      (`noSlashHere`, `-dry-run`, `--force`) still rejected, whitespace/tab-padded valid entries accepted.
- [x] Subtask 4 — Live run: `added=7 warnings=0 failures=0`, exit 0; all 7 skills present in
      `%USERPROFILE%\.agents\skills`.
- [x] Subtask 5 — Regression-check `install.bat --dry-run`: 3 rules + 4 skills listed, `would_copy=3`.
- [x] Subtask 6 — Committed (`a42ebf2`), pushed, fast-forwarded into `main`, AI branch deleted.

### Full Context Notes for AI Agents

> **Purpose**: self-contained knowledge base to resume/restart without other context.

**Repo**: `https://github.com/HectorBravo/ai_rules`. Base branch `main`. Working dir
`D:\Repos\ai_rules`. Windows PowerShell (non-admin). Node v26.15.0, `npx` on PATH.

**Files changed** (final state)
- `scripts/install-vendor-skills.bat` — `--list` parsing block; telemetry + add calls now use
  `npx --yes -- skills@latest`; `:add_entry` validation rewritten with `:add_entry_bad` /
  `:add_entry_ok` labels.
- `scripts/install.bat` — `:install_skill` dot-prefix guard replaced with
  `if "!NAME:~0,1!"=="." goto :eof`.
- NOT changed (deliberately): both `.sh` files, `install.bat:64` prefix regex.

**cmd gotchas that caused the bugs**
1. Never use `echo(x| findstr <pat> >nul && | || (...)`: inside a parenthesized block or called-label
   compound, cmd's parser corrupts the pattern (bare `/` → invalid switch → rc=2) and the
   pipe+conditional combination mis-evaluates.
2. Inside one line, `set "V=%~2"` does not re-expand `%~2`, and a later `!V!` on that same line reflects
   the pre-`set` value. Use multi-line blocks with unquoted `set V=%~2` + `if not defined V`.
3. An `if A (..) else if B (..) else (..)` chain mis-evaluates here — prefer separate
   `if ... goto :label` lines.
4. Proven-safe validation form: `if not "!V:/=!"=="!V!"` (substring test, no subprocess).

**npx invocation**: `skills` ships bins `skills` + `add-skill`. Always invoke as
`npx --yes -- skills@latest <cmd>`; the missing `--` makes npm treat it as a run-script and return 1.
The `<nul` redirect stays load-bearing (the CLI reads stdin and would swallow the list; see T3).

**Validation semantics preserved**: accept when the entry contains `/`; otherwise
`WARN: skipping '<entry>' - expected <author>/<repo> or <author>/<repo>@<skill>` + `WARNED+=1`.
Leading `-` rejected so a malformed line can never be read as an option by the CLI.

**Exit codes**: 0 ok incl. warnings | 1 prerequisite/config error | 2 add failure. Counters:
`ADDED`, `WARNED`, `FAILED`, `N`.

**Known-good output after fix** — dry-run: 7 × `  + npx skills add <entry> -g -y` then
`done   : added=7 warnings=0 failures=0`; live run identical but with `skill N:` lines and exit 0.

**Environment quirk (user's machine, NOT a script bug, do not "fix")**: `~/.continue/skills` is a junction
to `D:\Repos\configs\continue\skills`, itself a symlink to `..\AI\skills`, which does not exist → the CLI
logs `ENOTDIR ... mkdir '~\.continue\skills'`. User has stopped using Continue and declined changes here.

**Cleanup**: scratch harnesses in `C:\Users\Public\probe*.bat` + `ivt-list.txt`; delete at task end. Never
leave a copy of a script inside `scripts/`, and never write stray files into the repo root.

**Current state**: done — both `.bat` fixes live on `main` (`a42ebf2`), verified; `.sh` untouched.

---

## Task T3: Per-user vendored skills installer

- **Status**: <span style="background-color:#22863a;color:#fff;padding:2px 8px;border-radius:12px;font-size:12px;">done</span>
- **Type**: <span style="background-color:#22863a;color:#fff;padding:2px 8px;border-radius:12px;font-size:12px;">feat</span>
- **Created**: 15-12-2026 10:06:29
- **Last Updated**: 15-12-2026 12:52:00
- **Time Spent**: 2h 0m
- **Branch**: [`feat/ai-vendor-skills-installer`](https://github.com/HectorBravo/ai_rules/tree/feat/ai-vendor-skills-installer) — merged into `main` (merge `86311a9`) and deleted after the merge, locally and on the remote
- **Commit(s)**: [3ab8d2c](https://github.com/HectorBravo/ai_rules/commit/3ab8d2c) (log before push), [e878bf4](https://github.com/HectorBravo/ai_rules/commit/e878bf4) (code), merge [86311a9](https://github.com/HectorBravo/ai_rules/commit/86311a9) on `main`
- **Blockers**: none
- **Findings & Notes**:
  - Mechanism: `scripts/install-vendor-skills.sh` + `.bat`, driven by a repo-root `.env`-style pair —
    tracked template **`vendor-skills.txt`** (self-labelled, comments only) and the user's own
    **`vendor-skills.local.txt`**, ignored by `.gitignore`. First run copies template → local and says
    "edit it, then re-run". Scope: **first install / refresh only**.
  - Updating installed skills is documented, not scripted: `npx skills update -g -y` (`-y` only skips the
    confirmation prompt). Stated in root `README.md`, `scripts/README.md` and the template header; the
    scripts themselves carry no update path and no comment about it (user's choice).
  - Telemetry disabling is scoped to the **skills CLI itself** (its anonymous usage telemetry + security-audit
    requests), not to the vendored skills: env `DISABLE_TELEMETRY=1 DO_NOT_TRACK=1` on every call + persisted
    `npx skills config set -g telemetry false` → `~/.config/skills/config.yaml` = `{ telemetry: false }`.
    Verified `config set` still succeeds when the env vars are already set, so the durable global config is written.
  - **Bug found and fixed during live testing**: the `skills` CLI reads stdin, so inside
    `while ... done < "$LIST"` it swallowed the rest of the list — only entry 1 was installed. Fix:
    `npx ... </dev/null` (`.sh`) / `<nul` (`.bat`). After the fix all 5 entries install in one run.
  - **Second bug found while removing `--update`**: the `.bat` telemetry block still had `goto :body` after the
    `:body` label was deleted → would fall through to EOF/undefined behaviour. Replaced with
    `if not … goto :telemetry_apply` + `:telemetry_done`. Audited every `goto` against the label list — all resolve.
  - Verified live on Linux after both reworks: 5 entries → 6 skills (`geraldolsribeiro/microCI` ships
    `microci-docs` + `microci-pipeline`), `added=5 warnings=0 failures=0`.

### User Confirmations

**Pending (awaiting user response):**

None yet.

**Confirmed (user provided):**

- (15-12-2026 10:06:29) "No commits yet as I'll want to review" → changes left uncommitted in the working tree.
- (15-12-2026 11:58:00) Template must sit at the **repo root** as `vendor-skills.txt`, self-labelled as a
      template; the user's own file follows the `.env` / `.sample.env` convention → implemented as
      git-ignored `vendor-skills.local.txt` (`.gitignore: vendor-skills.local.txt`).
- (15-12-2026 11:58:00) The telemetry flag is for **the skills CLI only**, not for each vendored skill being
      installed → wording corrected in both scripts + both READMEs; no per-skill telemetry handling exists.
- (15-12-2026 11:58:00) `vendored/skills/.gitkeep` deletion and `vendored/rules/.gitkeep` are **intentional**
      (no copies/submodules of external skills needed now) → left untouched, out of this task.
- (15-12-2026 12:20:00) The scripts must NOT update vendored skills — first install / refresh only; the user
      updates with `npx skills update -g -y` (`-y` optional, skips confirmation) → `--update` removed from both
      scripts; documented in root README, scripts README and the template header.
- (15-12-2026 12:24:00) Do not state inside the scripts that updating is not their purpose → those comment lines
      removed from `.sh` and `.bat`; the scope note lives only in the docs/template.
- (15-12-2026 12:31:00) "Use this repo for your own rules/skills" must offer **clone, copy or fork** — forking
      does the same but keeps the user's repo updatable from this one → opening sentence changed and a short
      paragraph added (add `upstream` remote once, `git fetch upstream`, merge `upstream/main`; clone/copy has
      no such link).
- (15-12-2026 12:38:00) Layout block was wrong about `vendored/`: it said "third-party rules/skills", but only
      **rules** can live there (`vendored/rules/`); vendored skills are not stored in the repo → reworded to say
      skills live in `~/.agents/skills`, installed by the skills CLI from `vendor-skills.local.txt`.
- (15-12-2026 12:45:00) "do the ceremony to end up pushing to main and deleting the ai branch" + keep
      `vendored/rules/.gitkeep` → merged `--no-ff` into `main`, final log commit on top, branch deleted local+remote.

### Subtasks / Plan

- [x] Subtask 1 — Read the skills troubleshooting page; confirm the telemetry switches.
- [x] Subtask 2 — Add `scripts/vendor-skills.txt` (tracked template, generic).
- [x] Subtask 3 — Add `scripts/install-vendor-skills.sh` (npx check → telemetry off → add each entry; `--dry-run`, `--update`, `--list`).
- [x] Subtask 4 — Add the Windows `.bat` twin.
- [x] Subtask 5 — Live-test: bootstrap of the per-user list, dry-run plan, real install of all 5 sources, `--update`.
- [x] Subtask 6 — Docs: repo `README.md` section + Layout block (incl. user's own edits, fork note, `vendored/` = rules only) and `scripts/README.md` section.
- [x] Subtask 7 — Create branch, dedicated log commit, push code with `-u`; after merge: final log on `main`, fast-forward + re-push, delete branch.

### Full Context Notes for AI Agents

**Files added/changed (working tree, uncommitted).**
```
vendor-skills.txt                        new   repo-root TEMPLATE; comments only (self-labelled)
scripts/install-vendor-skills.sh         new   bash; chmod +x applied
scripts/install-vendor-skills.bat        new   cmd; LF in worktree — .gitattributes eol=crlf normalizes at commit
.gitignore                                    + vendor-skills.local.txt
README.md                                       new section "Third-party (vendored) skills…"; Layout block updated
scripts/README.md                               new section "install-vendor-skills.sh / .bat…"
```
Not part of this task (pre-existing, intentional per the user): `vendored/.gitkeep` deleted, `vendored/rules/`.

**The user's local list (git-ignored)** `vendor-skills.local.txt`:
```
vercel-labs/skills@find-skills
cline/sdk-skill
microsoft/playwright-cli@playwright-cli
jimliu/baoyu-skills@baoyu-youtube-transcript
geraldolsribeiro/microCI
```

**Behaviour.** `install-vendor-skills.sh`: if `npx` missing → exit 1 with per-OS install instructions
(Windows: nodejs.org web installer; Linux/macOS: `sudo apt update && sudo apt install nodejs npm -y`).
Then disable the skills CLI's telemetry, then for each non-comment line
`npx --yes skills@latest add <entry> -g -y </dev/null`; entries without `/` are skipped with `WARN`.
No `vendor-skills.local.txt` → copy `vendor-skills.txt` onto it, print "edit it, then re-run", exit 0.
Flags: `--dry-run`, `--list <file>`, `-h`. Exit codes: 0 / 1 (prereq, missing template, bad flag) / 2 (add failed).
No update path in the scripts — updating is `npx skills update -g -y`, run by the user.

**skills CLI facts (verified on host, node v24.23.0, npm 11.21.3).**
- Global skills land in `~/.agents/skills/<name>` (**no prefix**) — they coexist with `<prefix>-*` items;
  install/backup ignore them (own-prefix guard), so there is no interference either way.
- Lock file: `~/.agents/.skill-lock.json`. Global config: `~/.config/skills/config.yaml`
  (`%USERPROFILE%\.config\skills\config.yaml`).
- Telemetry keys: env `DISABLE_TELEMETRY` / `DO_NOT_TRACK`; config key `telemetry` (global only); `audit`
  covers the security-audit requests.
- `npx skills update -g -p -y` updates all global skills and purges byte-identical upstream removals; new
  upstream skills are only reported (`--discover` installs them).

**Gotcha to remember.** Any interactive CLI invoked inside a loop that reads a file on stdin must get
`</dev/null`, otherwise it consumes the loop's input — this is what made the first implementation install
only the first entry.

**Current state.** Done and merged: log `3ab8d2c` → code `e878bf4` on the AI branch → merge `86311a9` on `main`;
this final log commit sits directly on top of the merge, then the AI branch was fast-forwarded onto it and
deleted locally and on the remote. Nothing further pending; a session reload picks up the newly installed skills.

---

## Task T6: Vendor-skills installer should sync, not re-install

- **Status**: <span style="background-color:#22863a;color:#fff;padding:2px 8px;border-radius:12px;font-size:12px;">done</span>
- **Type**: <span style="background-color:#22863a;color:#fff;padding:2px 8px;border-radius:12px;font-size:12px;">feat</span>
- **Created**: 17-12-2026 16:46:57
- **Last Updated**: 17-12-2026 17:02:14
- **Time Spent**: 0h 25m
- **Branch**: [`feat/ai-vendor-skills-sync`](https://github.com/HectorBravo/ai_rules/tree/feat/ai-vendor-skills-sync) — merged into `main` (merge [3fbd15c](https://github.com/HectorBravo/ai_rules/commit/3fbd15c)) and deleted locally + on the remote
- **Commit(s)**: [c7467a1](https://github.com/HectorBravo/ai_rules/commit/c7467a1) (log before push), [68088d4](https://github.com/HectorBravo/ai_rules/commit/68088d4) (code)
- **Blockers**: none
- **Findings & Notes**:
  - Requirement: the scripts must become idempotent — skip what is already installed, remove what left the user's list, then run `npx skills update -g` and tell the user that command exists. Motivation: `vendor-skills.local.txt` is user-owned and changes far more often than this repo.
  - **Ponytail decision — NO cache file.** `npx skills list -g --json` already reports the authoritative installed state (`name`, `source`, `status`), so a cached list would be a second source of truth that drifts whenever skills are added/removed by hand outside the script. Deriving state from the CLI = always correct, nothing new to gitignore/clean up.
  - Granularity is the **repo** (`<author>/<repo>`), matching how `skills` tracks sources; the `@skill` suffix filters within an already-installed repo and must not trigger a re-add of the whole repo.
  - Removal safety (verified on-host): only skills with a tracked `source` may be removed. The repo's own `hector-*` rules are installed globally but report `source: null` / `status: untracked` — they must never be touched. Proven: `npx skills remove cline-sdk -g -y` removed exactly that one skill, left all four `hector-*` intact, no dangling agent links.
  - JSON parsing uses **Node**, not `jq`: node/npx is already a hard prerequisite of both scripts, while `jq` is absent on Windows. Zero new dependencies.

### User Confirmations

**Pending (awaiting user response):**

None yet.

**Confirmed (user provided):**

- (17-12-2026 16:45:00) "Make it in a ponytail approach" → minimal design, no extra machinery.
- (17-12-2026 16:46:00) Skills no longer listed → "Remove them automatically with `npx skills remove <skill> -g -y` — true sync".

### Subtasks / Plan

- [x] Subtask 1 — Verify CLI capabilities (`list -g --json`, `remove <name> -g -y`, `update -g`).
- [x] Subtask 2 — Rewrite `scripts/install-vendor-skills.sh` as a sync (diff → add missing → remove stale → update).
- [x] Subtask 3 — Port the same behaviour to `scripts/install-vendor-skills.bat`.
- [x] Subtask 4 — Update `vendor-skills.txt`, `README.md`, `scripts/README.md` wording.
- [x] Subtask 5 — Live-test: idempotent re-run, add-new, remove-stale, dry-run.
- [x] Subtask 6 — Commit log + code, push AI branch with `-u`.
- [x] Subtask 7 — After merge: final log on main + fast-forward the AI branch.

### Full Context Notes for AI Agents

**CLI facts (verified, skills CLI via `npx --yes skills@latest`):**
```
list -g --json      → [{"name","path","scope","agents","source","sourceUrl","sourceType","status"}]
                      global entries: source = "<author>/<repo>" (GitHub casing), status "tracked";
                      the repo's own rules install as source=null / status="untracked"  ← never remove these
remove <name> -g -y → removes ONE skill by its folder name; leaves untracked skills and agent links clean
update -g           → updates every global skill to latest
```

**Diff key:** lowercase `<author>/<repo>` taken from the list entry (before `@`) vs. `source` of tracked global skills.

**Implemented.** Both scripts now: read installed state from `npx skills list -g --json`, add only missing
entries, remove tracked skills whose repo left the list, then run `npx skills update -g` and print the
reminder. New flag `--no-update`. Diff keyed on lowercase `<author>/<repo>`; `@skill` suffixes are grouped
under their repo so they never re-add an installed repo.

**Verified live (bash).** Idempotent re-run → `added=0 removed=0 up-to-date=7`, count unchanged at 18.
Stale-removal test with a 2-entry list → `removed=12`, and all four `hector-*` (source=null) survived.
Restore run → back to 18. Full run with update → `Updated 1 skill(s)`, exit 0. Edge cases: `--help`,
bad arg → exit 1, empty list → NOTE + exit 0, malformed entry → WARN counted, CDPATH-safe from `/tmp`.

**Verified (Windows).** cmd.exe cannot run here, so the `.bat` was validated structurally instead: pure CRLF
(`.gitattributes` `eol=crlf`), and the embedded Node diff program extracted from the batch echoes and run
under Linux node — `node --check` passes and it produces a plan identical to bash (7 skip / 0 add / 0 del).
**Still needs one real Windows run before trusting it.**

**Two bugs found and fixed while testing.**
1. Dry-run printed each action twice (own label + `run_skills` echo) — labels removed, `run_skills` prints.
2. The `.bat` treated the list's first comment line as an entry: `for /f` default `eol=;` lets `#` lines
   through. Fixed in the shared JS (`raw.split("#")[0]`) so both scripts filter comments identically. Note T5's row is absent from this branch's Summary because that task lives on `fix/ai-cdpath-script-dir-resolution` (unmerged).


---

## Task T5: Linux `.sh` scripts break when CDPATH is set

- **Status**: <span style="background-color:#22863a;color:#fff;padding:2px 8px;border-radius:12px;font-size:12px;">done</span>
- **Type**: <span style="background-color:#9e6a03;color:#fff;padding:2px 8px;border-radius:12px;font-size:12px;">fix</span>
- **Created**: 17-12-2026 16:28:22
- **Last Updated**: 17-12-2026 17:02:14
- **Time Spent**: 0h 5m
- **Branch**: [`fix/ai-cdpath-script-dir-resolution`](https://github.com/HectorBravo/ai_rules/tree/fix/ai-cdpath-script-dir-resolution) — merged into `main` (merge [51dc506](https://github.com/HectorBravo/ai_rules/commit/51dc506)) and deleted locally + on the remote
- **Commit(s)**: [f13c2f8](https://github.com/HectorBravo/ai_rules/commit/f13c2f8) (log before push), [5108713](https://github.com/HectorBravo/ai_rules/commit/5108713) (code)
- **Blockers**: none
- **Findings & Notes**:
  - Reported symptom (Linux): `install-vendor-skills.sh: line 23: cd: $'/home/<user>/repos/<repo>/scripts\n/home/<user>/repos/<repo>/scripts/..': No such file or directory` then `ERROR: no template at /vendor-skills.txt`.
  - Root cause: the user's shell exports `CDPATH=.:/home/<user>/repos:...`. The idiom `SCRIPT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)` is **not CDPATH-safe**: when the relative dir (`scripts`) matches both a `CDPATH` entry and itself, bash prints the resolved directory **twice**, so `SCRIPT_DIR` captures `"/…/scripts\n/…/scripts"` (two lines). Line 23 then receives that embedded newline as one argument → `cd` fails → `REPO=""` → `TEMPLATE=/vendor-skills.txt`, `LIST=/vendor-skills.local.txt`.
  - Same broken idiom in all three scripts: `install.sh:16-17`, `backup.sh:17-18`, `install-vendor-skills.sh:22-23`. `.bat` twins are immune (`%~dp0` has no path-search concept).
  - Fix: prefix the `cd` inside command substitution with an inline empty assignment — `$(CDPATH= cd -- … && pwd)` — so path search is disabled for that one builtin call without touching the caller's environment. Proven on-host against relative, `./`, absolute and cross-directory invocations.
  - Push auth on this host: HTTPS has no credentials (`~/.netrc` absent, `~/.git-credentials` empty) → `could not read Username for 'https://github.com'`. **SSH works** — pushed with the explicit SSH URL instead of changing the repo's remote: `git push -u git@github.com:<user>/<repo>.git <branch>`. Note this leaves the branch tracking that SSH URL (harmless; both remotes are the same repo).

### User Confirmations

**Pending (awaiting user response):**

None yet.

**Confirmed (user provided):**

- (17-12-2026 16:45:00) "Make it in a ponytail approach" → minimal design, no extra machinery.
- (17-12-2026 16:46:00) Skills no longer listed → "Remove them automatically with `npx skills remove <skill> -g -y` — true sync".

### Subtasks / Plan

- [x] Subtask 1 — Verify CLI capabilities (`list -g --json`, `remove <name> -g -y`, `update -g`).
- [x] Subtask 2 — Rewrite `scripts/install-vendor-skills.sh` as a sync (diff → add missing → remove stale → update).
- [x] Subtask 3 — Port the same behaviour to `scripts/install-vendor-skills.bat`.
- [x] Subtask 4 — Update `vendor-skills.txt`, `README.md`, `scripts/README.md` wording.
- [x] Subtask 5 — Live-test: idempotent re-run, add-new, remove-stale, dry-run.
- [x] Subtask 6 — Commit log + code, push AI branch with `-u`.
- [x] Subtask 7 — After merge: final log on main + fast-forward the AI branch.

### Full Context Notes for AI Agents

**CLI facts (verified, skills CLI via `npx --yes skills@latest`):**
```
list -g --json      → [{"name","path","scope","agents","source","sourceUrl","sourceType","status"}]
                      global entries: source = "<author>/<repo>" (GitHub casing), status "tracked";
                      the repo's own rules install as source=null / status="untracked"  ← never remove these
remove <name> -g -y → removes ONE skill by its folder name; leaves untracked skills and agent links clean
update -g           → updates every global skill to latest
```

**Diff key:** lowercase `<author>/<repo>` taken from the list entry (before `@`) vs. `source` of tracked global skills.

**Implemented.** Both scripts now: read installed state from `npx skills list -g --json`, add only missing
entries, remove tracked skills whose repo left the list, then run `npx skills update -g` and print the
reminder. New flag `--no-update`. Diff keyed on lowercase `<author>/<repo>`; `@skill` suffixes are grouped
under their repo so they never re-add an installed repo.

**Verified live (bash).** Idempotent re-run → `added=0 removed=0 up-to-date=7`, count unchanged at 18.
Stale-removal test with a 2-entry list → `removed=12`, and all four `hector-*` (source=null) survived.
Restore run → back to 18. Full run with update → `Updated 1 skill(s)`, exit 0. Edge cases: `--help`,
bad arg → exit 1, empty list → NOTE + exit 0, malformed entry → WARN counted, CDPATH-safe from `/tmp`.

**Verified (Windows).** cmd.exe cannot run here, so the `.bat` was validated structurally instead: pure CRLF
(`.gitattributes` `eol=crlf`), and the embedded Node diff program extracted from the batch echoes and run
under Linux node — `node --check` passes and it produces a plan identical to bash (7 skip / 0 add / 0 del).
**Still needs one real Windows run before trusting it.**

**Two bugs found and fixed while testing.**
1. Dry-run printed each action twice (own label + `run_skills` echo) — labels removed, `run_skills` prints.
2. The `.bat` treated the list's first comment line as an entry: `for /f` default `eol=;` lets `#` lines
   through. Fixed in the shared JS (`raw.split("#")[0]`) so both scripts filter comments identically.

---

### User Confirmations

**Pending (awaiting user response):**

None yet.

**Confirmed (user provided):**

None yet.

### Subtasks / Plan

- [x] Subtask 1 — Reproduce + prove root cause (`CDPATH` duplicate `cd` output).
- [x] Subtask 2 — Fix `install-vendor-skills.sh` (`CDPATH= cd`).
- [x] Subtask 3 — Fix `install.sh` + `backup.sh` (same idiom).
- [x] Subtask 4 — Live-verify: dry-run + real run from repo root and from another cwd.
- [x] Subtask 5 — Commit log, push code to AI branch with `-u`.

### Full Context Notes for AI Agents

**Failing code (all three scripts, top of file):**
```bash
SCRIPT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)   # BROKEN under CDPATH
REPO=$(cd -- "$SCRIPT_DIR/.." && pwd)                             # dies: arg has \n inside
```
**Fixed:**
```bash
SCRIPT_DIR=$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
REPO=$(CDPATH= cd -- "$SCRIPT_DIR/.." && pwd)
```

**Proof (host bash 5.2.21, `CDPATH=.:/home/<user>/repos:...`):**
- `SD=$(cd -- "scripts" ; pwd)` → `[…/scripts\n…/scripts]` (two lines).
- `SD=$(CDPATH= cd -- "scripts" && pwd)` → one line. Suppressing stderr also works but hides real errors; the inline `CDPATH=` is preferred.

**Environment quirk.** The user keeps a persistent `CDPATH` (includes `.` and repo parents) — any future script in this repo that resolves paths with `cd` must be written CDPATH-safe the same way.

**Current state.** Done and merged. Fix applied to all three scripts; verified live under the real `CDPATH` — dry-run and a full
real install (`added=7 warnings=0 failures=0`) from repo root, from `/tmp` via absolute path, and from inside
`scripts/`; `install.sh --dry-run` / `backup.sh --dry-run` both exit 0 with correct `repo :` line. Merged into
`main` (merge [51dc506](https://github.com/HectorBravo/ai_rules/commit/51dc506)); branch deleted locally and on the remote.

---

## Completed Tasks

| Created | Task | Type | Subtasks | Time Spent |
|---------|------|------|----------|------------|
| 17-12-2026 17:29:08 | [T7: `install-vendor-skills.bat` dead after the sync rewrite](#task-t7-install-vendor-skillsbat-dead-after-the-sync-rewrite) | <span style="background-color:#9e6a03;color:#fff;padding:2px 8px;border-radius:12px;font-size:12px;">fix</span> | 5/5 | 0h 31m |
| 17-12-2026 16:46:57 | [T6: Vendor-skills installer should sync, not re-install](#task-t6-vendor-skills-installer-should-sync-not-re-install) | <span style="background-color:#22863a;color:#fff;padding:2px 8px;border-radius:12px;font-size:12px;">feat</span> | 7/7 | 0h 25m |
| 17-12-2026 16:28:22 | [T5: Linux `.sh` scripts break when CDPATH is set](#task-t5-linux-sh-scripts-break-when-cdpath-is-set) | <span style="background-color:#9e6a03;color:#fff;padding:2px 8px;border-radius:12px;font-size:12px;">fix</span> | 5/5 | 0h 5m |
| 17-12-2026 12:08:06 | [T4: `install-vendor-skills.bat` rejects every entry](#task-t4-install-vendor-skillsbat-rejects-every-entry) | <span style="background-color:#9e6a03;color:#fff;padding:2px 8px;border-radius:12px;font-size:12px;">fix</span> | 6/6 | 1h 5m |
| 15-12-2026 10:06:29 | [T3: Per-user vendored skills installer](#task-t3-per-user-vendored-skills-installer) | <span style="background-color:#22863a;color:#fff;padding:2px 8px;border-radius:12px;font-size:12px;">feat</span> | 7/7 | 2h 0m |
| 12-12-2026 20:16:24 | [T2: .bat creates `*.mdph` junk folders](#task-t2-bat-creates-mdph-junk-folders) | <span style="background-color:#9e6a03;color:#fff;padding:2px 8px;border-radius:12px;font-size:12px;">fix</span> | 5/5 | 0h 25m |
| 11-12-2026 12:56:00 | [T1: install/backup scripts + rules_manager skill](#task-t1-installbackup-scripts--rules_manager-skill) | <span style="background-color:#22863a;color:#fff;padding:2px 8px;border-radius:12px;font-size:12px;">feat</span> | 10/11 | 3h 20m |

---

## Task T2: .bat creates `*.mdph` junk folders

- **Status**: <span style="background-color:#22863a;color:#fff;padding:2px 8px;border-radius:12px;font-size:12px;">done</span>
- **Type**: <span style="background-color:#9e6a03;color:#fff;padding:2px 8px;border-radius:12px;font-size:12px;">fix</span>
- **Created**: 12-12-2026 20:16:24
- **Last Updated**: 12-12-2026 20:25:00
- **Time Spent**: 0h 25m
- **Branch**: `fix/ai-bat-mdph-folder` — merged into `main` (merge `48cb5b3`) and deleted after the merge, locally and on the remote
- **Commit(s)**: [27cfc45](https://github.com/HectorBravo/ai_rules/commit/27cfc45) (log before push), [0a7b6d5](https://github.com/HectorBravo/ai_rules/commit/0a7b6d5) (code), merge [48cb5b3](https://github.com/HectorBravo/ai_rules/commit/48cb5b3) on `main`
- **Blockers**: none
- **Findings & Notes**:
  - `install.bat`/`backup.bat` created an empty folder named `<installed-rule>.mdph` (e.g. `C:\Users\<user>\.agents\rules\hector-os_host.mdph`) next to every installed rule — a real Windows-run defect, the class of problem [T1 subtask 11](#task-t1-installbackup-scripts--rules_manager-skill) was meant to catch.
  - Root cause: `for %%d in ("%~2") do set "DSTDIR=%%~dph"` — batch modifiers are `~<modifiers><var>` (var letter LAST). The loop var is literally `d`, so cmd read `%%~dph` as modifiers `d`+`p` on a non-existent var `h`, emitting the raw path plus literal `ph`. Proven on-host: `%%~dph` → `...\hector-os_host.mdph`; `%%~dpd` → `...\rules\`.
  - Fix: `%%~dph` → `%%~dpd` in both `.bat` files. Verified live — fixed install leaves only the three correct `.md` files, no `.mdph`.

### User Confirmations

**Pending (awaiting user response):**

None yet.

**Confirmed (user provided):**

- (12-12-2026 20:16:24) Do the usual ceremony and merge to main, delete the AI branch → proceeding.

### Subtasks / Plan

- [x] Subtask 1 — Reproduce + prove root cause (`%%~dph` appends literal `ph`).
- [x] Subtask 2 — Fix both `.bat` files (`%%~dph` → `%%~dpd`).
- [x] Subtask 3 — Delete the empty `*.mdph` folders a prior run left in `~/.agents/rules`.
- [x] Subtask 4 — Commit log, create AI branch, push code.
- [x] Subtask 5 — After merge: final log on main, fast-forward + re-push AI branch, delete it.

### Full Context Notes for AI Agents

**Bug.** `scripts/install.bat:147` and `scripts/backup.bat:138`, inside `:copy_file`:
```bat
for %%d in ("%~2") do set "DSTDIR=%%~dph"   rem BROKEN → appends literal "ph"
for %%d in ("%~2") do set "DSTDIR=%%~dpd"   rem FIXED  → parent dir, trailing backslash
```
`%~2` is the destination FILE path (`%RULES_DST%\%PREFIX%-<name>.md`). Correct modifier on loop var `d`
is drive+path = `%%~dpd`. The old `%%~dph` is not a valid modifier combo, so cmd returns the operand
unchanged with the two trailing letters appended; the following `mkdir "!DSTDIR!"` then creates the junk.

**Verified on Windows 10.0.26300.** Fixed live run output: rules dir holds only
`hector-core.md`, `hector-git_usage.md`, `hector-os_host.md`. No `.mdph`. Cleanup of the three empty
junk folders was done with a name filter (`-like '*.mdph'`) + per-folder emptiness check (all 0 items).

**Note.** The bash pair (`install.sh`/`backup.sh`) is unaffected — it derives the dir with `${f%/*}`, no
equivalent bug. `scripts/README.md` needs no change (behaviour unchanged, only the junk side effect gone).

---

## Task T1: install/backup scripts + rules_manager skill

- **Status**: <span style="background-color:#22863a;color:#fff;padding:2px 8px;border-radius:12px;font-size:12px;">done</span>
- **Type**: <span style="background-color:#22863a;color:#fff;padding:2px 8px;border-radius:12px;font-size:12px;">feat</span>
- **Created**: 11-12-2026 12:56:00
- **Last Updated**: 11-12-2026 18:08:00
- **Time Spent**: 3h 20m
- **Branch**: `feat/ai-rules-sync-scripts` — merged into `main` (merge `191ecf8`) and deleted after the merge, locally and on the remote
- **Commit(s)**: [e3fc20f](https://github.com/HectorBravo/ai_rules/commit/e3fc20f5e804fc63b92c0c4c4567625d49c1d868) (log), [dd3959f](https://github.com/HectorBravo/ai_rules/commit/dd3959f03a4445e4fee9f6c46011a300a536ecbb) (code), merge [191ecf8](https://github.com/HectorBravo/ai_rules/commit/191ecf8bf6578b989278490cb1d608727381e1ad) on `main`; content alignment [a9bc991](https://github.com/HectorBravo/ai_rules/commit/a9bc991a33c7ccfcd2c8e276123604d2db1e5359); root [0793c40](https://github.com/HectorBravo/ai_rules/commit/0793c40e7d37050c643c4e36ff9840343ac09b63) `ai_rules repo init`
- **Blockers**: none
- **Findings & Notes**:
  - Delivered by this task: `rulesync.cfg`, `scripts/install.sh`, `scripts/backup.sh`, `scripts/install.bat`, `scripts/backup.bat`, `scripts/README.md`, `skills/rules_manager/SKILL.md`, `README.md`, `.gitattributes`, `.gitignore`, `vendored/.gitkeep`.
  - The repo's own content — `rules/*.md` and `skills/{cline_session_transfer,project_indexer,zenner_extract}` — is committed by the user; this task's tooling and docs are AI-authored. Both are now tracked on `main`.
  - Rule/skill **frontmatter** (`name:`) must match the installed name, i.e. `<prefix>-<file or folder name>`: `hector-os_host`, `hector-zenner_extract`, `hector-cline_session_transfer`. Aligned in `a9bc991`; the sync scripts never rewrite content, so this stays a manual authoring duty.
  - Two one-way tools per OS. `install`: repo `rules/`+`skills/` → `~/.agents/rules`+`~/.agents/skills`. `backup`: the reverse. The prefix goes on the rule **file name** and on the skill **folder name**, and is stripped again on the way back; file/folder **content is never rewritten**.
  - **Copy/overwrite only — nothing is ever deleted.** A rename or deletion on one side leaves the other side's copy in place, reported as an `ORPHAN` warning; the user removes it by hand.
  - Flag surface is exactly `--dry-run` and `-h`/`--help` in all four scripts. `prefix=`, `exclude=`, `exclude_dir=`, `cline_link=` come from `rulesync.cfg`; the folders (`rules/`, `skills/`, `~/.agents`) are hardcoded; the repo is the folder holding the script. Unknown arguments exit `1`.
  - `scripts/*` and `README.md` are written to be reused **byte-identical** by any rules repo of this scheme — the only per-repo difference is `rulesync.cfg` (`prefix=`). Docs and the skill are prefix-agnostic so they travel unchanged.
  - **Cline does not read `~/.agents/rules`** (confirmed for 3.0.76). When Cline is detected, `install` points `~/.cline/rules` at `~/.agents/rules`: creates it, keeps it if already correct, re-points it (printing the previous target), or — if it is a real folder — renames it to `~/.cline/rules_old`, links, and prints where the old rules went. Refuses only when `rules_old` already exists. Windows uses `mklink /J` (junction — no admin, unlike `/D`). `backup` never touches the link.
  - Machine state, never tracked: `~/.agents/ai_rules/sources/<prefix>.cfg` (records the repo path so `backup` and the skill run with no arguments) and `~/.agents/ai_rules/manifest/<prefix>.txt` (owned item list, informational — nothing prunes from it).
  - `~/.agents/skills/` is a live load path; `~/.agents/.skill-lock.json` tracks only GitHub-installed skills, so installed copies stay untracked there and the scripts never write the lock file.
  - `.bat` pair is **code-reviewed only — never executed**: no Windows host in this environment. `robocopy /E` copies, `/L` backs `--dry-run`, `ERRORLEVEL >= 8` is failure. Never describe the batch files as Windows-tested.

### User Confirmations

**Pending (awaiting user response):**

- [ ] (11-12-2026 13:16:00) Is this repo checked out on both Windows and Linux? If so, Rule 6 wants the local `core.filemode` unset so each machine's global governs — that mutates an existing clone, so it was not done without a yes. (Local value is currently `true`.)
- [ ] (11-12-2026 13:16:00) Remove the legacy duplicate sources left by the previous install location (pre-prefix rule files, prefixed skill folders and a `rules2` symlink) now that `~/.agents` + `~/.cline/rules` are authoritative?
- [ ] (11-12-2026 15:33:00) A per-item `backup --item <name>` was dropped along with the other flags (a full backup is one cheap pass and one file can be copied by hand). Want it back?

**Confirmed (user provided):**

- (11-12-2026 13:05:00) Sync semantics → no mirroring: one install and one backup, copy/overwrite only, never delete, orphans reported as warnings only.
- (11-12-2026 13:11:00) Rename `rules/general.md` → `rules/core.md` before the work (file, frontmatter `name: hector-core`, H1).
- (11-12-2026 13:11:00) Skill name → `rules_manager`.
- (11-12-2026 13:13:00) README must document installing a **single** rule/skill by plain copy into `~/.agents` — no console snippets, and kept prefix-free on purpose (the tracking note lives in `scripts/README.md`).
- (11-12-2026 15:04:00) Simplify: `~/.cline/rules` as a real folder → rename to `rules_old` + link + notify; scripts keep only `--dry-run` (+ help); prefix read from `rulesync.cfg`.
- (11-12-2026 16:00:00) `rulesync.cfg` keeps only `prefix`, `exclude`, `exclude_dir`, `cline_link` — the `.agents`/`rules`/`skills` folders are hardcoded; configuration changes happen by editing the file, not by command line or environment.
- (11-12-2026 17:44:00) Add the `os_host` frontmatter and align the two skill `name:` fields with their folder names → done in [a9bc991](https://github.com/HectorBravo/ai_rules/commit/a9bc991a33c7ccfcd2c8e276123604d2db1e5359), authored by AI_bot.
- (11-12-2026 17:50:00) Keep that content change in history as the AI's own commit rather than the user's → the user's `update rules and skills` commit was dropped and recommitted as `a9bc991`; `main` was force-pushed.

### Subtasks / Plan

- [x] Subtask 1 — Recon: agent load paths (`~/.agents/rules` not read by Cline, `~/.agents/skills` read), the previous install location's layout, rule frontmatter convention.
- [x] Subtask 2 — Design agreed with the user: per-repo prefix, machine registry, copy-only semantics, flag set, hardcoded layout.
- [x] Subtask 3 — `rulesync.cfg` (prefix + backup exclusions + cline link path).
- [x] Subtask 4 — `scripts/install.sh` + `scripts/backup.sh` (`chmod +x`, `bash -n` clean, verified live).
- [x] Subtask 5 — `scripts/install.bat` + `scripts/backup.bat` (`robocopy /E`, `/L` for dry-run, `/XF`/`/XD`, `ERRORLEVEL >= 8` = failure, `mklink /J`, no admin). **Code-reviewed only.**
- [x] Subtask 6 — Cline rules link in both installers: absent / up-to-date / re-point / real folder → `_old` + notify / refuse when `_old` exists / not detected.
- [x] Subtask 7 — `skills/rules_manager/SKILL.md` (derives its prefix from its own installed folder name, reads the registry for the repo path, always shows `--dry-run` first).
- [x] Subtask 8 — `README.md` (7 sections) + `scripts/README.md` (flags, exclusions, guards, machine state, requirements).
- [x] Subtask 9 — Live verification on Linux: both directions byte-identical round-trips, every link branch, prefix isolation, double-prefix guard, dry-run purity, flag rejection, scratch-`HOME` install into the hardcoded layout.
- [x] Subtask 10 — Push the AI branch and merge it into `main` (history rewritten: root `0793c40` with this work merged on top); the branch was deleted once merged.
- [ ] Subtask 11 — Execute the `.bat` pair on a real Windows host and reconcile any `robocopy` differences (empty directories are copied by `/E` but skipped by the bash version).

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
inside the repo. Content is tracked, so restore a test edit with `git checkout -- <path>` (or a scratch
copy). Run state-mutating steps as **one sequential command string**: `run_commands` array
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
`0793c40 ai_rules repo init` → `e3fc20f` (this log) → `dd3959f` (code) → merge `191ecf8` on `main`;
`feat/ai-rules-sync-scripts` was then deleted (local and remote). The user then committed their own
content: `d31713a add own rules` (`rules/*.md`) and `56e3e6e add own skills` (three skills), followed
by AI_bot log commits. `a9bc991` carries the frontmatter/`name:` alignment. The pre-rewrite history
is gone — its local backup branch was deleted, so every hash in this file resolves on `main`.

**State.** `main` is the only branch on the remote and carries everything: the sync tooling plus the
user's rules and skills. Linux verification green (9 files installed, both round-trips byte-identical,
every link branch, dry-run pure, guards firing) and the live install is current — Cline reaches the
rules through `~/.cline/rules -> ~/.agents/rules`. Open: subtask 11 (real Windows run) and the
pending confirmations above.
| Created | Task | Type | Subtasks | Time Spent |
|---------|------|------|----------|------------|
| 11-12-2026 12:56:00 | [T1: install/backup scripts + rules_manager skill](#task-t1-installbackup-scripts--rules_manager-skill) | <span style="background-color:#22863a;color:#fff;padding:2px 8px;border-radius:12px;font-size:12px;">feat</span> | 10/11 | 3h 20m |
