---
name: hector-git_usage
description: >-
  Git rules for every AI agent doing git operations or code edits: AI identity, remote
  hosting access (merge requests/CI) through stored netrc tokens, AI-branch
  creation/push with -u, the ai/AI_TASKLOG.md progress log, the final
  fast-forward sync, commit convention, release-notes grouping (per-component +
  common, categorized), and core.filemode for shared repos.
---

# Git Usage Rules for AI Agents

Mandatory for every AI agent performing git operations (commits, pushes, merges,
branch creation) or modifying code in any repository.

## Quick Reference (do this first)

1. **Identity**: every git command uses `GIT_AUTHOR_NAME=AI_bot` +
   `GIT_COMMITTER_NAME=AI_bot`. The **email is the user's** (from
   `git config user.email`) — never set `GIT_*_EMAIL`, never touch `git config`.
2. **Hosting (MRs, CI)**: token already in `~/.netrc` — never ask the user; the REST
   API needs `PRIVATE-TOKEN`, not netrc Basic (Rule 2).
3. **Branch**: never push code to the user's branch. Create `<type>/ai-*` first,
   then **push it to the remote with `-u`** (a local-only branch is not a
   deliverable, and `-u` stops local/remote drift). Only `ai/AI_TASKLOG.md` may
   be committed/pushed directly to the user's current branch.
4. **Log first**: write `ai/AI_TASKLOG.md` before touching code. Think through
   Full Context Notes, then derive Subtasks. Display order: Findings → User
   Confirmations → Subtasks → Full Context Notes.
5. **Timestamp**: capture start time before work; update Time Spent when it stops.
6. **Commit log**: dedicated `docs(ai):` commit before the code push; after the
   user **merges**, one **final** log commit on their branch, then fast-forward
   the AI branch onto it + re-push (Rule 4).
7. **Filemode (shared Win/Linux repos)**: on clone, confirm shared (ask), set the
   **global** `core.filemode` false(Windows)/true(Linux), then unset the local one.
8. **Release notes**: categorize with emoji headers (🚀 New features / 🐛 Fixes /
   🔧 Chores). In multi-component repos, shared changes go in one **Common
   changes** section present in every affected component's release; each
   component's own changes go only in its own release (Rule 7).

---

## Rule 1 — AI Identity

All git operations initiated by an AI must be authored with **name** `AI_bot`,
**email** = the user's. Only the name is overridden (via env vars); leave email
to the user's `git config user.email` (do **not** set `GIT_AUTHOR_EMAIL` /
`GIT_COMMITTER_EMAIL`). **Never** use `git config user.name/email` — the user's
config stays untouched.

```bash
# Linux/macOS
GIT_AUTHOR_NAME="AI_bot" GIT_COMMITTER_NAME="AI_bot" \
git commit -m "feat(controller): [ai] resolve crash on config reload"
```
```bat
rem Windows (cmd)
set GIT_AUTHOR_NAME=AI_bot && set GIT_COMMITTER_NAME=AI_bot && git commit -m "..."
```
```powershell
# Windows (PowerShell)
$env:GIT_AUTHOR_NAME="AI_bot"; $env:GIT_COMMITTER_NAME="AI_bot"; git commit -m "..."
```

The `[ai]` tag in the message provides AI attribution (Rule 5).

---

## Rule 2 — Remote hosting access (merge requests, CI)

Token = `~/.netrc` entry (`%HOME%\.netrc`), mode `600`, `machine`/`login`/`password` per host.
Hosts/paths are **not** listed here — take them from the git remote + that file. Never ask the
user to paste a token; never let one reach a log, echo, note, commit or report.

- git HTTPS → netrc. git SSH → keys (token irrelevant).
- REST API: netrc Basic → 401. Use `PRIVATE-TOKEN` via a host-agnostic wrapper (value never on
  a command line): `git-api <host> /api/v4/projects/<ns%2Frepo>/merge_requests/<iid>` (bash) ·
  `curl.exe -H "PRIVATE-TOKEN: <from netrc>" https://<host>/api/v4/...` (PowerShell).
- TLS: verify; tolerate an untrusted cert **that host only**, never globally.
- Scope: confirm grants via `GET /api/v4/personal_access_tokens/self`, not the token's name;
  keep the narrowest. No API scope → `git fetch origin refs/merge-requests/<iid>/head:mr-N`.
- Entry missing/expired (`401`/`403`, or `expires_at` passed) → ask the user for a new PAT:
  `api` (write) or `read_api` (read-only), then add/update its `machine` block in `~/.netrc`.
- Attribution: token = **user’s account** → comments/merges credit the human, commits stay
  `AI_bot` (Rule 1). Deliberate; do not "fix".
- Never mutate to test access: reversible calls only (subscribe/unsubscribe, create+delete a
  draft); confirm state after.

---

## Rule 3 — Branch naming & push

The agent must **never** push directly to the current branch (`main`, `develop`,
or whatever the user is on). Instead:

1. Create a branch from the current one (or the one the user specifies):
   `git checkout -b <type>/ai-<short-task-description>`
2. **Push it to the remote with `-u` — mandatory, before the task is "done"**
   (a local-only branch is invisible to the user and defeats the workflow):
   `git push -u origin <type>/ai-<short-task-description>`
   `-u` sets the upstream so `status`/`pull`/bare `push` work and the two never
   drift. If you find a branch was pushed *without* `-u`: `git fetch origin` then
   `git branch -u origin/<branch> <branch>`. On later `--force-with-lease`
   re-pushes (Rule 4) the upstream is already set, so `-u` is unneeded.
3. Push `ai/AI_TASKLOG.md` to the **user's current branch** (not the AI branch)
   via dedicated commits. The **final** log update is committed **only after the
   branch is merged**, as the next commit on that branch; then fast-forward the
   AI branch onto it and re-push (Rule 4) so it carries code + final log.

### Branch naming

`<prefix>/ai-<short-description>` — prefix from the table below, separator `/`,
marker `ai-`, suffix kebab-case.

| Prefix | Use for |
|--------|---------|
| `feat` | New features |
| `fix` | Bug fixes |
| `hotfix` | Critical bugs |
| `chore` | Routine tasks, dependency updates, etc. |
| `refactor` | Refactoring jobs |
| `docs` | Documentation generation/updates |
| `test` | Adding or updating tests |
| `release` | Creation of a new release |

**Kebab-case**: lowercase alphanumeric + hyphens only (no spaces, underscores,
camelCase). Examples: `feat/ai-add-spatial-audio-support`,
`fix/ai-fix-controller-crash`, `docs/ai-update-readme`.

> **Never** push to `main`, `develop`, `release/*` (as a target), or any branch
> that is not the AI-created branch for this task.
> **Exception**: `ai/AI_TASKLOG.md` is the **only** file that may be committed
> and pushed directly to the user's current branch — detect it with
> `git branch --show-current` (applies to both the "before" and "after" log commits).

---

## Rule 4 — AI_TASKLOG.md progress log

`ai/AI_TASKLOG.md` (`<repo_root>/ai/AI_TASKLOG.md`) is the **living progress log**
— the single source of truth for context recovery and audit when a session breaks.
If missing, create it (incl. the `ai/` dir); if present, insert new entries at the
top of the task list or update in place. New tasks go at the **top** (reverse-chrono).

### Dedicated commits for the log

A **separate commit** containing **only** `ai/AI_TASKLOG.md` changes must be made:
1. **Before** any code push — capture the plan and findings.
2. **After** the user **merges** the branch — the **final** update (status `done`,
   real commit hash, final Time Spent) on the **user's current branch** as the
   **next commit after the merge** (see *Keeping the AI branch in sync*).

This keeps the log committed independently of code, so it is easy to trace.

```bash
# Rule 1 AI identity MUST be set for these commits too.
# bash form shown; on Windows set them via cmd/PowerShell as in Rule 1.
export GIT_AUTHOR_NAME=AI_bot GIT_COMMITTER_NAME=AI_bot
git add ai/AI_TASKLOG.md
git commit -m "docs(ai): [ai] update task log before push"
# ... perform code push ...
# (only after the user merges) final log — next commit on the base branch:
git commit -m "docs(ai): [ai] update task log after push"
```

### Keeping the AI branch in sync with the final log

The steps above leave the AI branch with a **stale** log (before-plan, `in_progress`,
`Commit(s): pending`); replace it with the final one, else a reviewer on the AI branch and any
resumed session are misled.

FF is only possible *after* the merge: before it, the AI-branch tip and the final-log commit are
**siblings** (both descend from the before-log); after it, the user's tip
`final-log → merge-commit` descends from the AI tip.

**Sequence after the user merges:**
1. On the **user's branch**: set log to done (status `done`, real hash, final Time
   Spent); commit as a dedicated `docs(ai):` commit and push — it must be the **next**
   commit (on top of the merge commit).
2. `git fetch origin`
3. `git checkout <type>/ai-<short-task-description>`
4. `git merge --ff-only origin/<user-current-branch>`
5. `git push --force-with-lease origin <type>/ai-<short-task-description>`

`--ff-only` is a **safety check** — it refuses a merge commit or conflict resolution, so the
re-push never clobbers. If it refuses, the tips diverged (stray AI-branch commit, another merge):
**stop and investigate**, never convert to a merge/forced rewrite.

**Exceptions**
- **Squash-merge / rebase**: the branch's commits are not ancestors of the merged
  result, so FF is impossible. Leave the AI branch as-is (it still has the code);
  tell the user it can't be synced — their branch already has the full final log.
- **Blocked tasks**: no final log commit yet → skip FF entirely; it happens once the
  task completes and merges.
- **Small follow-up log updates** (e.g. the merge hash, resolving a confirmation) are
  allowed after the final log: commit on the user's branch as normal dedicated log
  commits and re-run the FF + re-push when convenient. The "next commit after the
  merge" requirement protects only the *completion* update.

### Badge markup (define once — reuse wherever a status/type badge appears)

```html
<span style="background-color:<HEX>;color:#fff;padding:2px 8px;border-radius:12px;font-size:12px;">WORD</span>
```

### File format

See next block. Keep it short: use the badge span above for every status/type cell.

```markdown
# AI Tasks Log

## Summary

| Created | Task | Status | Type | Subtasks | Time Spent | Blockers |
|---------|------|--------|------|----------|------------|----------|
| 01-10-2026 09:00:00 | [T1: Task A](#task-t1-task-a) | <span style="background-color:#0969da;color:#fff;padding:2px 8px;border-radius:12px;font-size:12px;">in_progress</span> | <span style="background-color:#22863a;color:#fff;padding:2px 8px;border-radius:12px;font-size:12px;">feat</span> | 3/8 | 1h 45m | none |
| 01-10-2026 10:15:00 | [T2: Task B](#task-t2-task-b) | <span style="background-color:#9e6a03;color:#fff;padding:2px 8px;border-radius:12px;font-size:12px;">pending</span> | <span style="background-color:#9e6a03;color:#fff;padding:2px 8px;border-radius:12px;font-size:12px;">fix</span> | 0/4 | 0m | [T1](#task-t1-task-a) |

> ✅ **1 completed task(s)** — [View completed tasks](#completed-tasks)

---

## Task T1: <short description as title>

- **Status**: <span style="background-color:#0969da;color:#fff;padding:2px 8px;border-radius:12px;font-size:12px;">in_progress</span>
- **Type**: <span style="background-color:<color>;color:#fff;padding:2px 8px;border-radius:12px;font-size:12px;"><type></span>
- **Created**: <timestamp, e.g. 01-10-2026 14:30:00>
- **Last Updated**: <timestamp>
- **Time Spent**: <cumulative, e.g. 1h 45m>
- **Branch**: [`<type>/ai-<short-task-description>`](<repo_url>/tree/<type>/ai-<short-task-description>)
- **Commit(s)**: [<short_hash>](<repo_url>/commit/<full_hash>) or "pending"
- **Blockers**: [T2](#task-t2-task-b) or "none"
- **Findings & Notes**: <scannable bullets — the "what" and "why it matters".>

### User Confirmations

**Pending (awaiting user response):**

- [ ] (DD-MM-YYYY HH:MM:SS) <question or decision required from user>

**Confirmed (user provided):**

- (DD-MM-YYYY HH:MM:SS) <question> → "<user response>"

### Subtasks / Plan

- [ ] Subtask 1 — <description>
- [x] Subtask 3 — <description> (completed, note if applicable)

### Full Context Notes for AI Agents

> **Purpose**: self-contained knowledge base to resume/restart without other context.
> Written FOR the agent — be exhaustive.

<exact file paths, function names, line numbers, snippets; architecture/deps; key
decisions + reasoning; what FAILED and why; edge cases, constraints, env quirks;
current state: done/next/prereqs; external deps/assumptions that must hold.>

---

## Completed Tasks

| Created | Task | Type | Subtasks | Time Spent |
|---------|------|------|----------|------------|
| 01-10-2026 11:30:00 | [T3: Task C](#task-t3-task-c) | <span style="background-color:#da3633;color:#fff;padding:2px 8px;border-radius:12px;font-size:12px;">hotfix</span> | 5/5 | 90m |
```

### Summary section

The **Summary** table (top of file) lists all **incomplete** tasks (pending,
in_progress, blocked) with: Created (full timestamp), Task (anchor link), Status
(badge), Type (badge), Subtasks `done/total`, Time Spent, Blockers (anchor or none).
Completed tasks move to the **Completed Tasks** section; show below the table:
`> ✅ **N completed task(s)** — [View completed tasks](#completed-tasks)`. Update
the Summary every time any task's status, time spent, or blockers change.

### Completed Tasks section

At the **bottom**, after all task sections, list every `done` task in a simplified
table (no Status / Blockers columns): `| Created | Task | Type | Subtasks | Time Spent |`.
The Task column still links to its anchor.

### Colors (wrap the word in the Badge span above with the matching HEX)

| Status | HEX | | Type | HEX |
|--------|-----|-|----------|-------|
| `pending` | `#9e6a03` | | `feat` | `#22863a` |
| `in_progress` | `#0969da` | | `fix` | `#9e6a03` |
| `done` | `#22863a` | | `hotfix` | `#da3633` |
| | | | `chore` | `#57606a` |
| | | | `refactor` | `#0969da` |
| | | | `docs` | `#8250df` |
| | | | `test` | `#1b7c83` |
| | | | `release` | `#bb8009` |

### Hyperlink rules

- **Branch** → the repo branch page: `[branch_name](<repo_url>/tree/<branch_name>)`
- **Commit(s)** → each commit: `[short_hash](<repo_url>/commit/<full_hash>)`
- **Blockers** → anchor to the task: `[T1: Title](#task-t1-<slugified-title>)`
- **Findings & Notes** → cross-task references use the same full anchor form.

`<repo_url>` = remote origin URL (without `.git`); discover via
`git remote get-url origin`.

### Time Spent tracking

Cumulative time spent across all work sessions on a task; format `Xh Ym`
(e.g. `2h 15m`, `45m`, `0m`). Update when work starts, when it stops, and when a
subtask completes. **Calculated from real timestamps**, never estimated: work 10 m,
block, resume, work 25 m → show `35m`, not `25m`.

### User Confirmations section

Two lists: **Pending** — checkbox items `- [ ] (DD-MM-YYYY HH:MM:SS) <question>`
(decisions still blocking/influencing progress). **Confirmed** — bullet items
`- (DD-MM-YYYY HH:MM:SS) <question> → "<answer>"`. When a pending item is answered,
move it to Confirmed with the answer appended. If none, write `None yet.` for both.

### Subtasks / Plan protocol

While planning, the agent must:
1. **Capture the start timestamp** (local TZ, `DD-MM-YYYY HH:MM:SS`) as the work
   session start — the reference for Time Spent.
2. Write the **Full Context Notes** first (architecture, paths, names, decisions,
   constraints) — the recovery source.
3. Then derive and write the **Subtasks / Plan** from those notes.
4. Process subtasks one by one.
5. On each completion tick the box (`[ ]`→`[x]`) and update `Last Updated`, **Time
   Spent** (session start → now), **Findings & Notes**, and **Full Context Notes**.
6. **When work stops** (blocker/switch/complete) immediately bump Time Spent by the
   (now − session start) delta and make Full Context Notes reflect exact current state.

The file must **always** reflect the real status — a stale file defeats recovery.
Status values: `pending` | `in_progress` | `done` | `blocked`.

### Recovery protocol (session break)

1. Read `ai/AI_TASKLOG.md`. 2. Find tasks `pending`/`in_progress` in the Summary.
3. Read the target task's **Full Context Notes** (primary recovery source).
4. Skim **Findings & Notes**; 5. resume at the first unchecked subtask;
6. capture a new start timestamp and continue.

---

## Rule 5 — Commit message convention

AI commits must include the `[ai]` tag immediately after the colon:

```
<type>(<scope>): [ai] <short description>
```

`<type>` ∈ `feat, fix, hotfix, refactor, docs, chore, test, release`.
Examples: `feat(audio): [ai] add stereo sink support`,
`fix(controller): [ai] resolve crash on config reload`,
`docs(ai): [ai] update task log before push`.

---

## Rule 6 — Cloning & the `core.filemode` setting

Applies **only when a repo is shared between Windows and Linux** (same remote
checked out on both), to stop recurring permission-only `755 → 644` diffs in
SourceTree/Git on Windows.

**Why**: `git clone`/`git init` always write the platform-default `core.filemode` into the repo's
**local** config (`true` Unix / `false` Windows), and a local value **shadows** the machine-global
one → execute-bit churn. **No native git option** suppresses the write (no `init.filemode`;
`init.templateDir`/aliases cannot intercept clone/init). Fix = the 2 steps below, once shared.

**Step 0 — Confirm the repo is shared (ask the user).** If unknown, ask: *"Is this repo checked
out on both Windows and Linux? Only needed to decide whether to adjust `core.filemode`."* Proceed
only on confirmation; otherwise skip (the baked-in default already matches that machine's global).
Never assume either way.

**Step 1 — Force the correct global value (ask the user).**
Ask the user to set the machine-**global** `core.filemode`: **Windows → `false`**, **Linux/macOS
→ `true`** — a user decision to **ask** about (or confirm already set), never change silently; a
narrow, deliberate exception to "never touch `git config`" (which protects `user.name`/`user.email`).
```bash
git config --global core.filemode true    # Linux/macOS
git config --global core.filemode false   # Windows
```

**Step 2 — Remove the local value (mandatory after cloning).**
```bash
git -C <cloned-repo-dir> config --local --unset core.filemode   # then verify:
git -C <cloned-repo-dir> config --local core.filemode           # prints nothing
```
It must end up **unset** (not written as `false`/`true`) so each machine's global
governs.

**Scope**: shared Win/Linux(/macOS) repos only; applies to **new clones** — run Step 2 per repo
if the user wants older clones cleaned too.

---

## Rule 7 — Release notes grouping

Every GitHub release (or equivalent) body must be **grouped by change category**
with an emoji header per category, and — in repos that ship **multiple components**
— split into **common** vs **component-specific** parts.

### Categories (emoji headers)

| Category | Emoji header | Use for |
|----------|--------------|---------|
| New features | `### 🚀 New features` | new user-visible capability |
| Fixes | `### 🐛 Fixes` | bug fixes |
| Chores | `### 🔧 Chores` | routine/maintenance, dependency or tooling updates |
| Refactor | `### ♻️ Refactors` | internal rework without behavior change |
| Docs | `### 📚 Docs` | documentation shipped to users |

Omit empty categories. Keep each bullet **short, imperative, one line** — the
style of a good commit subject (append the short commit hash when useful).

### Multi-component repos (multiple binaries/packages released together)

- A change that touches **several components** goes **once** in a
  `## Common changes (<componentA> + <componentB>)` section, and that section is
  repeated **identically** in every affected component's release notes.
- A change that touches **one** component goes **only** in that component's own
  `## <Component> changes` section — never in another component's notes.
- A component with no specific changes this release: its section states
  `- No component-specific changes this release.`

### Template

```markdown
## Common changes (<componentA> + <componentB>)

### 🚀 New features
- <short one-line description> (<hash>)

### 🐛 Fixes
- <short one-line description> (<hash>)

## <componentA> changes

### 🚀 New features
- <short one-line description> (<hash>)

### 🔧 Chores
- <short one-line description> (<hash>)
```

Apply the same grouping (categories, no common-section needed) to
**single-component** repos as well.
