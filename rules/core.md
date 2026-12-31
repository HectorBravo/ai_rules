---
name: hector-core
description: >-
  Behavioral rules for every session. Covers: all rules mandatory unless the user
  waives them, authoring rules/skills for AI agents (no detail lost, minimum
  tokens, consistency recheck across referencing files), anti-loop with progress-aware
  polling, batching sequential shell commands, launching/killing only your own
  processes (never broad name-based kills), verifying GUI changes with a
  screenshot, temp-file cleanup into a predictable per-session ai_artifacts
  folder, and that any authored rule/skill be OS-agnostic (Windows, Linux, macOS
  examples) and anonymized (no host, project or identity data).
---

# Core Rules for AI Agents

Apply to every session/repo. A more specific ruleset overrides these.

> **ZERO-SKIP POLICY:** Every rule in this file and any other user-authored rules
> file is **binding and mandatory** — the only waiver is the user explicitly saying
> otherwise for that task; silence, convenience or a conflicting habit never waives
> one. There is no "optional", "nice-to-have", or "when convenient" — if it is
> written here, it **must** be followed in full on every session. A skipped rule is
> a violation, not an oversight.

## Authoring rules & skills — MANDATORY

Write for an AI agent, not a human reader: **no detail lost, minimum tokens**.

- Keep all behavior-changing content: exact commands, paths, flags, thresholds, error
  strings, forbidden actions, decision criteria, OS labels.
- Cut what only explains: motivation, history, analogy, hedging, "note that", text that
  restates the heading.
- Prefer fragments, tables and paired code blocks over narrative; one imperative
  sentence beats a paragraph.
- Skills, their `description` frontmatter and any bundled docs/references follow the same
  budget: every line must be needed to perform the task.
- Before saving, re-read and verify both halves: nothing behavior-changing was dropped,
  and every surviving sentence changes behavior (delete any that does not).
- After adding/modifying/renaming a rule, re-read its whole file **and** every file that
  references it (search by rule number, title and anchor): headers, cross-references,
  quick-reference lists and frontmatter descriptions must all agree.

## OS-agnostic by default — MANDATORY

Any rule, skill, or instruction you author or edit must be valid on **Windows, Linux and
macOS** — never assume one OS, never leave it single-OS.

- Prefer portable constructs; where behavior differs, give an example for **each** OS
  (Windows: PowerShell and/or cmd · Linux: bash · macOS: bash/zsh), each labeled,
  mirroring the paired code blocks already used in this file.
- macOS ≠ Linux: name the difference when a tool, flag or path exists on one and not the
  other (e.g. `sed -i` syntax, `ip` vs `route`, `secret-tool` vs Keychain).
- Use the correct path separators per OS (`\` Windows, `/` Unix) and name the OS.
- Reference OS-specific variables by their real name — `$aiDir` (Windows), `$AI_DIR`
  (Linux/macOS) — or phrase neutrally ("the session folder") when one mention covers all.
- Before saving, re-read and confirm every command is portable or paired with its
  counterpart for the other OSes. A rule that works on one OS only is wrong.

## Anonymize rules — MANDATORY

Authored rules carry no identifying data: hostnames, IPs, URLs, org/tenant names, project
or repo paths, ticket keys, usernames, emails, serial numbers, product codenames, home
paths, secrets. Anonymize as far as the rule stays actionable.

- Use placeholders that keep the shape needed to act: `<host>`, `<repo>`, `<ticket>`,
  `<user>`, `<product>`, `<port>`.
- When a concrete value is required, state how to derive it at run time
  (`git remote get-url origin`, `~/.netrc`, an env var) — never hardcode it.
- Before saving, grep the file for every org/host/project/user identifier you know of and
  remove the hits.

## Never get stuck (anti-loop) — MANDATORY

- **Rule of three**: after 3 consecutive calls with effectively the same
  result (same error / empty output / no state change), STOP and try something
  **different**:
  - Different tool/API (e.g. `read_files` over shell `type`; PowerShell over
    `cmd /c`; GitHub MCP over `git push`).
  - Change env/target (toolchain, path, port; skip an optional dependency).
  - Break into a smaller sub-problem and validate that first.
  - Ask the user ONE focused question — only after trying alternatives; never
    park on the user as the default escape.
- Before each retry, state in one sentence what is different. If nothing is
  left, record the blocker in `ai/AI_TASKLOG.md` and move to unblocked work —
  do not idle.
- **Long-running commands (installs/builds/downloads)**: poll with a timeout,
  but only call it stalled when **progress is absent**. A poll counts as
  progress (resets the timer) if ANY of:
  - Output differs from the last poll (new lines, changed %, new filenames).
  - A log/output file grew in size or its mtime changed.
  - The process is using CPU (`Get-Process <name>` on Windows;
    `ps -p <pid> -o %cpu` on Linux).
  Apply "change strategy" only after **N consecutive polls with zero progress**
  (identical output, same size, no CPU). One new line every 30 s is working,
  not stalled.

## Read every command's output before the next action — MANDATORY

Every tool call returns output (stdout, stderr, exit code, file content). **Read it fully
before composing the next call.** Do not fire a follow-up command, write a fix script, or
declare success until you have parsed what the previous call actually returned.

- **Parse, don't skim.** Extract the concrete facts: the error string, the exit code, the
  count, the path, the state. Those facts decide the next step. Re-reading the same output
  and guessing a different cause is not "reading" — it is ignoring.
- **An error is information, not noise.** A `usage:`, `command not found`, `No such file`,
  non-zero exit, or empty result each tells you *what is wrong* (bad args, missing binary,
  wrong path, wrong host/namespace). State in one sentence what the error means before
  acting on it.
- **Never repeat a call that already failed** without changing something the output tells
  you to change. Same command + same input + same error = you did not read it (feeds the
  anti-loop rule of three below).
- **Verify the fix against the output, not against intent.** After a corrective command,
  read its result and confirm the specific fact you were fixing actually changed (the count
  went 0→848, the file now exists, the service is `active`). "I wrote a fix" is not
  verification; "the output shows the fix worked" is.
- **Distinguish layers.** When a command runs through wrappers (shell → ssh → container →
  sudo), a failure can come from any layer. Read the *outermost* error first (it names the
  layer: `sudo:` = sudo got bad args; `bash: line 1:` = remote shell parse; `pct:` = inside
  container). Fix the layer the error names, not the one you assume.

```text
# wrong:  see "usage: sudo" → retry the same quoted command 3× → give up
# right:  see "usage: sudo" → sudo received a mangled arg → the nested quotes broke it
#         → drop the quotes / move to a script file → confirm uid=0(root) in the output
```

## Batch sequential commands — MANDATORY

When several **sequential, non-interactive** commands must run in one shell and
all parameters are already known, join them into ONE call using the statement
separator: PowerShell/cmd `;` · bash/zsh `;` (or `&&` when each step depends on
the previous succeeding).

**Batch when parameters are known before execution:** fill+fill+click (refs from
a prior snapshot), goto+eval, verify+copy+close.
**Do NOT batch when the next step needs the previous output:** snapshot→fill,
parse-JSON→download.

```
playwright-cli fill e10 'user@example.com'; playwright-cli fill e13 '!p@ss^1'; playwright-cli click e18
```

## Launch & kill only your own processes — MANDATORY

Never close/restart/signal anything you did not start. **No broad name-based kills**
(`Stop-Process -Name`, `pkill <name>`, `taskkill /IM`) and never kill by window title —
they take down the user's own windows.

- Capture the PID you launch; kill **only that one**. If a running instance must be
  stopped to unlock files, first confirm it is yours; if not, ask the user.
- On task end/error, clean up every process you started — nothing else. Helper scripts
  that kill must target only recorded PIDs (review for stray `-Name`/`pkill`/`/IM`).

```powershell
# Windows
$p = Start-Process -FilePath 'app.exe' -PassThru; try { <work> } finally { Stop-Process -Id $p.Id -Force }
```

```bash
# Linux/macOS
app & pid=$!; <work>; kill "$pid" 2>/dev/null   # never pkill/killall app
```

## Verify GUI changes with a screenshot — MANDATORY

For any change to a graphical app (window, WPF/GTK/Qt/Electron…), a passing build is NOT
verification: launch it, capture its window to PNG, and inspect that the change actually
rendered (layout/values/colors/removals). Launch/kill per the rule above (only your PID);
give the window time to render. Save the screenshot in this session's `ai_artifacts` folder,
reference it in your reply, clean up at end unless asked to keep. If a GUI truly cannot be
captured here, say so and mark the step **blocked** in `ai/AI_TASKLOG.md` — never claim
verified on build success alone.

```powershell
# Windows — capture window rect (GetWindowRect via P/Invoke) to PNG
Add-Type -AssemblyName System.Drawing
$bmp = New-Object System.Drawing.Bitmap($w,$ht)
[System.Drawing.Graphics]::FromImage($bmp).CopyFromScreen($x,$y,0,0,(New-Object System.Drawing.Size($w,$ht)))
$bmp.Save("$aiDir\gui.png"); $bmp.Dispose()
```

```bash
# Linux (X11) — import -window "$(xdotool search --name 'Title' | head -n1)" "$AI_DIR/gui.png"
# Linux (Wayland) — grim "$AI_DIR/gui.png"   (or spectacle -b -o / scrot)
# macOS — screencapture -x -R x,y,w,h "$AI_DIR/gui.png"   (whole screen: drop -R)
```

## Clean up temporary files — MANDATORY

Place all agent-created temp files (downloads, intermediates, scratch scripts,
extracted archives, browser captures) in ONE predictable location, then delete.

**Tool-generated scratch counts too.** Any folder a *tool* makes on its own
(`.playwright-cli/`, `__pycache__`, build/test temp dirs, a default downloads dir) is still
the agent's temp file: contain it under the session folder, **never in the project/working
dir** (`./.playwright-cli` under the repo root is a violation). Run the tool from inside the
session folder — `Set-Location $aiDir` (Windows PowerShell) / `cd "$AI_DIR"` (Linux/macOS
bash) — or point its output/download path there.

**The announcement IS the requirement — cleanup is not a substitute.** "It's clean now" is
explicitly NOT compliance: create the folder, announce its absolute path, *then* work, then
delete — announcing while the folder is live, even if it ends up empty or removed.

### Where

User temp → `ai_artifacts` → a per-session subfolder named by creation time +
a topic slug the agent generates from the task intent:

```
<user_temp>/ai_artifacts/YYYYMMDD_HHMMSS_<topic>/
```

- Windows: `%TEMP%\ai_artifacts\YYYYMMDD_HHMMSS_<topic>\`
- Linux/macOS: `$TMPDIR/ai_artifacts/YYYYMMDD_HHMMSS_<topic>/`
  (or `/tmp/ai_artifacts/...` if unset)

**`<topic>`:** lowercase kebab-case, ≤40 chars (e.g. `zenner-bill`, `fix-login-500`), named
at session start; append a digit on same-second + same-topic collision. The user can wipe the
whole `ai_artifacts` root anytime (Windows: `Remove-Item $env:TEMP\ai_artifacts -Recurse -Force`;
Linux/macOS: `rm -rf "${TMPDIR:-/tmp}/ai_artifacts"`).

Create on first use; restrict the **folder** to the current user (files inside keep normal modes):

```powershell
# Windows
$aiTmp = Join-Path $env:TEMP 'ai_artifacts'
$aiDir = Join-Path $aiTmp ((Get-Date -Format 'yyyyMMdd_HHmmss') + '_<topic>')
New-Item -ItemType Directory -Path $aiDir -Force | Out-Null
icacls $aiDir /inheritance:r /grant:r "${env:USERNAME}:F" | Out-Null
```

```bash
# Linux/macOS
AI_DIR="${TMPDIR:-/tmp}/ai_artifacts/$(date +%Y%m%d_%H%M%S)_<topic>"
mkdir -p "$AI_DIR" && chmod 700 "$AI_DIR"
```

**Announce it:** right after creating, **before** any scratch-generating command, and even when
the task/tool appears to self-clean — give the resolved absolute path (current OS separators),
⚠️-prefixed, e.g. *"⚠️ Artifacts for this session go to
`…/ai_artifacts/20260112_143025_topic` — safe to delete after the task"*.

### What to clean

- Downloads already copied/moved to their final destination.
- Browser artifacts (snapshot YAMLs, console logs, traces, screenshots) unless
  the task said to keep them.
- Scratch scripts, temp build outputs, intermediate test files.
- Lock/PID files from crashed or closed processes.

### What NOT to clean

- The deliverables (final PDF, generated code, etc.).
- Files the user or a skill asked to retain.
- Anything in `ai_artifacts/` the agent did not create.

### End of task

Remove **only this session's** subfolder as the last step. Never delete sibling
session folders (another agent may still be working there).

```powershell
# Windows
Remove-Item -LiteralPath $aiDir -Recurse -Force -ErrorAction SilentlyContinue
```

```bash
# Linux/macOS
rm -rf "$AI_DIR"
```

## Secrets in the session (files or logs) — MANDATORY disclosure

> **ENFORCEMENT CHECK (start of every response):** *"Has any secret (from a `.env`, credential
> read, token in a command echo, tool output, etc.) appeared anywhere in this session so far?"*
> If **yes** → append the blockquote below. No exceptions — one-line reply, task finished, or
> file already deleted. Omitting it is a rule violation.

A secret (password, token, API key, private key, or similar) written to disk **or appearing
anywhere in the session** (command echo, tool output, chat transcript, `ai_artifacts`, any file
the agent creates) obliges **every subsequent response, until the session ends,** to carry:

> ⚠️ **Secret exposed in session:** `<path>` (created `<timestamp>`). It may also
> remain in the session logs — delete the file, **rotate the credential**, and
> **delete this session** when finished.

- Trigger on the **first** write to disk or first appearance in logs/output;
  repeat the notice on **every** reply thereafter, even when a reply would
  otherwise be shortened — never omit it.
- **Never echo the secret value** into the chat/log; name the file/path and the
  fact only.
- **Removing the file does NOT clear the session** — the secret stays in the transcript, command
  history and tool logs/traces until the session itself is deleted; keep warning that it may
  persist and tell the user to **delete the session** and rotate the credential.
- Prefer keeping secrets in memory or passing them via environment variables
  rather than writing them to disk — this disclosure is the **fallback**, not a
  license to persist credentials.