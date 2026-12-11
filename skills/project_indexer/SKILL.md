---
name: hector-project_indexer
description: Scans a codebase and generates/refreshes an AI project map at
  ai/PROJECT_DESCRIPTION.md plus the root AGENTS.md that enforces it and every
  docs/*.md as mandatory reading. Use for "index the project", "scan the
  codebase", "generate/create a project description", "create AGENTS.md",
  "refresh/update the project description". MUST also run at the end of any
  task that adds/modifies/deletes source, build, config, packaging or
  dependency files.
---

# Skill: Project Indexer (AI Project Map + AGENTS.md Enforcement)

## Purpose

Give any AI agent (Cline, Aider, Claude, etc.) a fast, accurate, always-current mental model of
the codebase, cutting wasted tool calls. Two artifacts:

1. **`ai/PROJECT_DESCRIPTION.md`** — agent-optimized map: what the project does, stack, directory
   layout, entry points, build/run/test commands, architecture, config, dependencies, conventions.
2. **`AGENTS.md`** (repo root) — the enforcement contract. AI agents auto-load it, so the
   *mandatory reading* and *must-keep-fresh* rules live there and persist across sessions.

Why: most agents have no built-in "keep a project doc in sync" hook; this skill plus the
`AGENTS.md` contract close that gap.

---

## Triggers

### Trigger 1 — Manual scan / (re)index
Fire when the user asks to **index**, **scan**, **map**, **initialize the
project doc**, **create AGENTS.md**, or **refresh/update the project
description**. Then run the full workflow below (Steps 0–4).

### Trigger 2 — Auto-refresh after code changes (NON-NEGOTIABLE)
**Before concluding ANY task that adds, modifies, or deletes** a file affecting the project's
shape — source, build files (`Makefile`, `CMakeLists.txt`, `meson.build`, `*.yml` CI,
`Dockerfile`), packaging (`debian/`, `*.service`), dependency manifests (`requirements.txt`,
`go.mod`, `package.json`, vendored dirs) or `docs/*.md` — re-run the **refresh** portion
(Steps 2–4). Never end a turn with a code change and a stale description.

> "Code change" broadly: if it could alter what Overview, Directory Map, Entry Points,
> Build/Run/Test, Dependencies or Conventions say, it counts.

---

## Invariants (the contract)

These must always hold after the skill runs. Verify them in Step 4:

- **I1.** `ai/PROJECT_DESCRIPTION.md` exists and follows the schema in
  **Template A**.
- **I2.** Root `AGENTS.md` exists and contains the **Mandatory Pre-flight
  Reading** block (Template B) that names `ai/PROJECT_DESCRIPTION.md`.
- **I3.** Every `*.md` file found in `docs/` is listed in the **Required
  Reading List** inside `AGENTS.md`.
- **I4.** `ai/PROJECT_DESCRIPTION.md` carries a machine-parseable freshness
  block (`PROJECT_INDEXER:BEGIN/END`) with `last_indexed` + `git_head`.
- **I5.** The `git_head` recorded in that block matches the current
  `git rev-parse HEAD` (or the working tree is clean relative to it). If it
  does not match, the doc is **STALE** — regenerate before doing other work.

## Workflow

### Step 0 — Locate the project root & check staleness
1. Determine the project root (the directory containing `AGENTS.md` if present,
   else the git top-level: `git rev-parse --show-toplevel`).
2. If `ai/PROJECT_DESCRIPTION.md` exists, read its `PROJECT_INDEXER` block and
   compare `git_head` to `git rev-parse HEAD`. Also run `git status --short`.
3. If **STALE** (head mismatch or dirty tree touching tracked shape files),
   log it and proceed to a full refresh. If fresh and the user only asked to
   "verify", you may stop after reporting freshness.

### Step 1 — Discover (evidence, not assumptions)
Gather facts with non-interactive commands. Do not invent. Suggested probes:

```bash
# language / file census
git ls-files | sed -n 's/.*\.//p' | sort | uniq -c | sort -rn | head
# build systems present
ls -1 Makefile CMakeLists.txt meson.build build.gradle package.json go.mod \
     pyproject.toml setup.py .microCI.yml .gitlab-ci.yml Dockerfile 2>/dev/null
# entry points
grep -rEl 'int main\(|def main\(|fn main\(' src test 2>/dev/null | head
# docs
ls -1 docs/*.md 2>/dev/null
# deps (vendored / manifests)
ls -1 external 2>/dev/null; ls -1 requirements.txt go.mod package.json 2>/dev/null
# version / identity
grep -rEi 'version' debian/DEBIAN/control .env 2>/dev/null | head
```

Read the highest-signal files: the primary `README`/`docs/*.md`, the main
entry point, the build entry (`Makefile`/CI yml), and one representative core
header/source. Extract: purpose, stack, ports/APIs, lifecycle, config
properties, and any "GENERATED CODE — DON'T EDIT" warnings.

### Step 2 — Synthesize `ai/PROJECT_DESCRIPTION.md`
Create the `ai/` directory if needed, then write the file using **Template A**.
Rules:
- Fill every section; if a section genuinely does not apply, write
  `_Not applicable — <why>_` rather than deleting the heading (keeps the
  schema stable for other agents).
- Prefer **exact commands** over prose for Build/Run/Test.
- Keep it dense and skimmable: bullets, tables, a directory tree. Target
  ~150–400 lines. No marketing fluff.
- Always (re)write the `PROJECT_INDEXER` freshness block with the current
  timestamp and `git rev-parse HEAD`.

### Step 3 — Enforce via root `AGENTS.md`
- If `AGENTS.md` is missing, create it from **Template B**.
- If it exists, **preserve the user's content** and only ensure the
  `PROJECT_INDEXER` managed block (between the `BEGIN/END` markers) is present
  and up to date. Never rewrite sections the user added manually.
- Regenerate the **Required Reading List** from a fresh `ls docs/*.md` so new
  docs are picked up automatically.

### Step 4 — Verify & report
Run the checklist below. Then tell the user, explicitly:
- `ai/PROJECT_DESCRIPTION.md` created/refreshed (with the new `git_head`).
- `AGENTS.md` created/updated; list the required-reading entries.
- Any STALE sections you detected and how you resolved them.

## Template A — `ai/PROJECT_DESCRIPTION.md`

````markdown
# Project Description & Architecture
<!-- PROJECT_INDEXER:BEGIN (managed block — do not edit by hand) -->
last_indexed: <ISO-8601 UTC, e.g. 2026-09-30T15:50:00Z>
git_head: <full 40-char SHA from `git rev-parse HEAD`, or "not-a-git-repo">
<!-- PROJECT_INDEXER:END -->

## 1. Overview
<2–4 sentences: what this project is, the problem it solves, and who runs it.>

## 2. Tech Stack
- **Primary language(s):** <e.g. C++20>
- **Framework / runtime:** <e.g. SCA Core Framework 4.1 (CF v0.21.3)>
- **Build system:** <Makefile / CMake / microCI / ...>
- **CI:** <GitLab CI / GitHub Actions / ...>
- **Packaging / deployment:** <debian, systemd, docker, ...>
- **Testing framework:** <doctest / gtest / pytest / ...>

## 3. Directory Map
```
<repo-root>/
├── src/        # <what lives here>
├── include/    # <public/internal headers>
├── test/       # <unit/integration tests>
├── external/   # <vendored deps — do not edit>
├── docs/       # <human docs; listed in AGENTS.md>
├── debian/     # <packaging>
└── bin/        # <ops/launcher scripts>
```

## 4. Entry Points & Key Components
- **Executable entry:** `<path>` — <what it does>
- **Core class(es):** `<Type>` in `<path>` — <responsibility>
- **Ops scripts:** `<bin/...>` — <purpose>
- **Service unit:** `<systemd/...>` — <how it is supervised>

## 5. Build, Run & Test
- **Build:** `<exact command>`
- **Run:** `<exact command>`
- **Test:** `<exact command>`
- **Format/lint:** `<exact command>`
- **Notes:** <e.g. "build runs inside Docker via microCI; needs network to artifactory">

## 6. Architecture & Data Flow
<How the system works end to end: lifecycle, ports/APIs, threads, message
flow. Reference the main diagram if one exists in docs/.>

## 7. Configuration & Properties
| Key | Default | Meaning |
|-----|---------|---------|
| <PROP> | <val> | <what it controls> |

- **Env vars / files:** <.env, config files, systemd overrides>

## 8. External Dependencies
- **Vendored:** <list, e.g. CF, fmt, nlohmann/json, tinyxml2, doctest>
- **System / OS:** <e.g. libmfx1, intel-media-drivers, VA-API>
- **Manifests:** <requirements.txt / go.mod / ...>

## 9. Conventions & Gotchas
- <e.g. "Files marked 'GENERATED CODE — DON'T EDIT!' are produced by
  nanosca; edit the .nanosca model or *_class.* sources instead.">
- <naming, error-handling, logging style, threading rules>

## 10. Documentation Index
<!-- Keep in sync with the Required Reading List in AGENTS.md -->
- [README](../docs/README.md) — <one-line summary>
- [GRUB](../docs/GRUB.md) — <one-line summary>

## 11. Change Log (last few refreshes)
- <date> — <what changed in the project that this refresh reflects>
````

## Template B — root `AGENTS.md`

Create the file if absent. If it already exists, do **not** clobber user
content — only create/refresh the managed block delimited by the
`PROJECT_INDEXER` markers.

```markdown
# AGENTS.md — Rules for AI Agents

<!-- PROJECT_INDEXER:BEGIN (managed block — do not edit by hand) -->
## Mandatory Pre-flight Reading

> [!IMPORTANT]
> Before writing, refactoring, or reviewing ANY code in this repository, you
> MUST read and follow the project map. It is the source of truth for stack,
> layout, entry points, build/run/test commands, and conventions.

**Required reading (in order):**
1. `ai/PROJECT_DESCRIPTION.md` — project map (stack, layout, build, conventions)
2. Every `*.md` file under `docs/`:
   - `docs/README.md`
   - `docs/GRUB.md`

## Documentation Freshness Rule

> [!CAUTION]
> `ai/PROJECT_DESCRIPTION.md` must stay in sync with the code.
> - **At task start:** if its `git_head` (see the `PROJECT_INDEXER` block)
>   differs from `git rev-parse HEAD`, the doc is STALE — regenerate it first
>   using the `project-indexer` skill before doing other work.
> - **At task end:** any task that adds/modifies/deletes source, build,
>   config, packaging, or dependency files MUST end by refreshing
>   `ai/PROJECT_DESCRIPTION.md` (re-run the `project-indexer` workflow,
>   Steps 2–4) and updating its `last_indexed` + `git_head`.
>
> Do not conclude a code-changing task while the project map is stale.
<!-- PROJECT_INDEXER:END -->

<!-- User-managed content below this line. The project-indexer skill never edits it. -->
```

## Detection heuristics (so the map is accurate, not guessed)

- **Generated code:** if a file header says "GENERATED CODE — DON'T EDIT",
  find the generator (e.g. `nanosca`, a `.nanosca` model, a codegen step in
  CI) and record it under *Conventions & Gotchas* plus *Build*.
- **Build truth:** trust the CI file (`.microCI.yml` / `.gitlab-ci.yml`) and
  the top `Makefile`/`CMakeLists.txt` over README claims.
- **Deps:** distinguish *vendored* (checked in under `external/`) from *system*
  (apt/brew, e.g. `libmfx1`, `intel-media-drivers`) from *manifest* (declared
  in a package file). List all three.
- **Entry point:** the file defining `main`/`main()`; for services, also the
  supervisor unit (`*.service`) and launcher scripts (`bin/*.sh`).

---

## Verification checklist (Step 4)

- [ ] `ai/PROJECT_DESCRIPTION.md` exists and every Template A heading is present.
- [ ] Freshness block present with a real `last_indexed` and a 40-char `git_head`.
- [ ] Build/Run/Test sections contain runnable commands (not "see docs").
- [ ] Root `AGENTS.md` exists with the `Mandatory Pre-flight Reading` block.
- [ ] `AGENTS.md` Required Reading List lists `ai/PROJECT_DESCRIPTION.md` and
      **all** current `docs/*.md` files.
- [ ] `AGENTS.md` contains the `Documentation Freshness Rule`.
- [ ] Re-running the skill is idempotent (managed block refreshed, user content
      untouched, no duplicate sections).
- [ ] You told the user what changed and the new `git_head`.

---

## Safety & idempotency rules

- Never delete or rewrite user-authored sections of `AGENTS.md`; only manage
  content between the `PROJECT_INDEXER:BEGIN/END` markers.
- Overwriting `ai/PROJECT_DESCRIPTION.md` is expected (it is a generated
  artifact). The `Change Log` section is the only place to keep history.
- If the repo is not a git repo, set `git_head: not-a-git-repo` and rely on
  `last_indexed` + file-mtime heuristics for staleness.
- If a section truly does not apply, keep the heading and write
  `_Not applicable — <why>_` so the schema stays stable for other agents.
- Keep `AGENTS.md` short (it is always in context). Put the depth in
  `ai/PROJECT_DESCRIPTION.md`, and link to it.