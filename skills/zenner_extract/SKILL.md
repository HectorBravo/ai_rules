---
name: hector-zenner_extract
description: >-
  Download the most recent Zenner (myzenner.ae) cooling Statement PDF into the
  local bills folder, named YYYYMMDD.pdf. Driven by playwright-cli so it adapts
  when the site changes; login comes from a local .env in THIS skill folder. On
  endpoint/page changes, self-heal: discover the new way, fetch the PDF, then
  rewrite this file (move old steps into History). Use to get/download the
  latest Zenner statement or bill PDF. It only gets the PDF; reading the amount
  due and due date is a separate skill.
version: 5.6.0
---

# Zenner Extract - download the latest Statement PDF

INSTRUCTIONS skill: a scheduled AI agent follows the steps below with its browser tool. No scripts
to break — when the site changes, the agent re-finds the way and updates this file (Self-heal).

## Goal
Download the newest Zenner cooling Statement as a PDF into the folder given by
the `ZENNER_PDF_DIR` env var (read from `.env`), named `YYYYMMDD.pdf` using the
invoice date. Verify the file is a real PDF. Then report the invoice number +
saved path. Reading the amount due / due date is OUT of scope (different skill).

## Config & credentials (local .env in this folder)

- Read this skill's `.env` DIRECTLY from the folder containing `SKILL.md` — the path is fixed by
  the skill's own location; do NOT glob, list, or search the disk for `.env` or `*zenner*` files.
- Parse it into shell vars **literally**, only inside the command that needs the value (steps
  3/7) — never `cat`/print it and never `source` it (that would execute the values).
- Contents: `ZENNER_EMAIL`, `ZENNER_PASSWORD` (login); `ZENNER_PDF_DIR` — destination folder for
  the saved PDF (treat as a secret; real value only in `.env`, never here). If missing, ask.
- Only if that exact file is absent: copy `.env.example` (same folder) to `.env` and ask the user
  to fill it (never invent credentials).
- `.env` is git-ignored (this folder + repo root). Never echo the password: reference the var by
  name (steps 3/7), never paste a literal into a command, log, chat or this file. If a secret ever
  surfaces in tool output/logs, follow the general secret-disclosure rule (⚠️ blockquote for the
  rest of the session).

## Tool
Use the browser automation tool `playwright-cli` (interactive, so it can adapt
when the page changes). Any tool that can log in and keep a session works.

## Current known-good method (verified 2026-12-02, v5.6)

> **Principle:** minimize playwright round-trips (each ~2s); do the cheap local
> work first. **Invariants (hold on every exit path):** (a) always run
> `playwright-cli close` before reporting — never leak a browser; (b) apply the general
> anti-loop rule (3 same-result calls → switch strategy/tool, not merely report);
> (c) never let a bad download overwrite a good file — verify the scratch file BEFORE
> promoting it to the final name; (d) run **one instance at a time** — there is
> no cross-run lock, so the idempotency skip (step 5) is what stops a redundant
> scheduled re-run from re-downloading.

1. **Start timing.** Load secrets ONLY inside the command that uses them — each
   `run_commands` call is a fresh shell, so do NOT rely on a variable persisting to
   a later step. Record the start now (compute elapsed in step 8 from this value):
   ```
   PowerShell:  Get-Date -Format o
   bash:        date -u +%FT%TZ
   ```
   Never `cat`/print the `.env` file. Fixed path only: `<skill-folder>/.env`, where
   `<skill-folder>` is the directory containing this SKILL.md (do NOT glob/search the disk).
2. `playwright-cli open https://myzenner.ae/online/Account/Login`
   (Follow the general temp-file rule: work from inside the session
   `ai_artifacts` folder so playwright's `.playwright-cli\` scratch lands there.)
   If `open` fails immediately (no `Page URL`, and it's not DNS/TLS/5xx) a prior
   killed run may have left a stale browser: run `playwright-cli close`, retry
   `open` once; still failing → `close` and report stale-session (operational —
   do not self-heal).
3. **Login (fill-based; load creds in the SAME command).** `playwright-cli snapshot`
   first to read the fresh field refs. Then ONE shell call that parses `.env`
   **literally** into shell vars (never `source` it — that executes the values) and
   immediately fills + clicks. Vars are non-exported and process-scoped: the secret
   never appears in the transcript (the command shows only the var names) and never
   persists to a later step or child env.
   ```powershell
   # PowerShell
   $Email=$null; $Password=$null
   Get-Content '<skill-folder>\.env' | ForEach-Object { if ($_ -match '^(ZENNER_EMAIL|ZENNER_PASSWORD)=(.*)$') { if ($matches[1] -eq 'ZENNER_EMAIL') { $Email=$matches[2] } else { $Password=$matches[2] } } }
   playwright-cli fill <emailRef> $Email; playwright-cli fill <passRef> $Password; playwright-cli click <loginRef>
   ```
   ```bash
   # bash — literal read (no source/eval); vars NOT exported so children don't inherit
   while IFS= read -r l || [ -n "$l" ]; do l=${l%$'\r'}; case "$l" in ZENNER_EMAIL=*) Email=${l#*=};; ZENNER_PASSWORD=*) Password=${l#*=};; esac; done < '<skill-folder>/.env'
   playwright-cli fill <emailRef> "$Email"; playwright-cli fill <passRef> "$Password"; playwright-cli click <loginRef>
   ```
   `click` waits for navigation, so the page is settled before step 4. (The secret is
   in this command's process args — unavoidable when feeding a CLI as the same user —
   but NOT in the chat transcript.)
4. Confirm login + triage (no extra call — playwright-cli prints `Page URL:`):
   - URL starts with `https://myzenner.ae/online` and is **not** `/Account/Login`
     → logged in, continue. (Match by prefix, not exact — auth may land deeper.)
   - `snapshot`/`fill` failed to find the field → the FORM changed → re-snapshot,
     then Self-heal (structural only — see its guard).
   - Still on `/Account/Login` after the click → credentials wrong/expired:
     `playwright-cli close`, stop, report. Do not guess.
   - `open`/`goto` hit a DNS/TLS/5xx error → retry once, then `close` and report.
5. **Fetch the newest statement** (two simple playwright calls — no quoting traps).

   > **Why not one eval with `fetch()`?** The `run_commands` tool (PowerShell native
   > call) splits arguments on spaces/inner-double-quotes even inside single quotes.
   > The complex JS `eval '(async()=>{fetch("/online/...")})()'` fails with
   > "too many arguments". The `goto` + trivial-eval pattern avoids this entirely.

   5a. Navigate to the JSON endpoint (single-quoted URL, no spaces, no inner quotes):
   ```
   playwright-cli goto 'https://myzenner.ae/online/Statements/GetStatements?offset=0&pageSize=3'
   ```
   5b. Read the JSON body (no spaces, no inner quotes → always safe):
   ```
   playwright-cli eval 'document.body.innerText'
   ```
   ⚠️ **Do NOT batch 5a + 5b in the same `run_commands` call.** The SPA's
   JavaScript router redirects back to `/online` before the eval reads the page
   when both commands fire back-to-back. They must be **separate tool calls** so
   the page settles (the ~1 s inter-call latency is enough).
   The result is printed as `"…escaped JSON…"`. 5c. Parse it **locally** in a
   subsequent `run_commands` call (fast, no playwright overhead):
   ```powershell
   # PowerShell — paste the escaped JSON string (from the eval Result line) into $raw
   $json = $raw | ConvertFrom-Json
   $latest = $json.data.list | Sort-Object { $_.generationDate } -Descending | Select-Object -First 1
   # $latest.billSummaryId, $latest.reference, $latest.generationDate, $latest.grossAmount
   ```

   - **Detect auth failure:** if the eval output contains `<html` or `<!DOCTYPE`
     instead of `{` → auth expired → redo step 3 once; if persists → `close`, report.
   - **Detect empty:** if the list is empty → `close`, report, stop.
   - Otherwise: `billSummaryId` → download id (the list's `statementId` is null —
     never use it); `reference` → invoice number; `generationDate`/`publishedDate`
     → invoice DATE.
   - **Filename:** take `generationDate`; if null use `publishedDate`. Take its
     first 10 chars (`YYYY-MM-DD`), remove dashes → `YYYYMMDD`. If neither yields
     a valid ISO date, `close`, report, stop.
   - **Skip-if-present (idempotency):** if `<ZENNER_PDF_DIR>\<YYYYMMDD>.pdf`
     already exists and passes a pure inline check (magic bytes `%PDF` + size ≥ 5 KB)
     → `close`, report "already up to date" and stop; do not re-download.
6. **Download** (must be `goto` to trigger the browser file download):
   `playwright-cli goto 'https://myzenner.ae/online/Statements/DownloadStatement?statementId=<id>'`
   The tool prints `Downloaded file ... to "<path>"`. **Use that exact printed
   path** — after a retry Chromium may name it `credit-note (1).pdf`, so never
   hardcode the filename. (The server always base-names it `credit-note.pdf`.)
7. **Verify the scratch file FIRST, then promote** (never clobber a good file).
   Check magic bytes `%PDF` (25 50 44 46) + a ~5 KB size floor, and only move to
   the final name on success. Use the `$env:ZENNER_PDF_DIR` (PowerShell) /
   `$ZENNER_PDF_DIR` (bash) destination path — parsed literally from .env in this command (as in step 3;
    non-exported, never echoed) — with native path separators.
   `$src` (PowerShell) · `src` (bash) = the exact path printed in step 6.
   ```powershell
   # Windows PowerShell (PS5.1 shown; on PS7+ replace -Encoding Byte with -AsByteStream)
   $src = '<downloaded-path>'; $dst = '<ZENNER_PDF_DIR>\<YYYYMMDD>.pdf'
   if (-not (Test-Path -LiteralPath $src)) { 'FAIL: download did not occur' }
   else {
     $b = Get-Content -LiteralPath $src -TotalCount 4 -Encoding Byte
     $sz = (Get-Item -LiteralPath $src).Length
     if ($b.Count -eq 4 -and $b[0] -eq 0x25 -and $b[1] -eq 0x50 -and $b[2] -eq 0x44 -and $b[3] -eq 0x46 -and $sz -ge 5000) {
         $tmp = "$dst.$PID.tmp"; Copy-Item -LiteralPath $src -Destination $tmp -Force
         Move-Item -LiteralPath $tmp -Destination $dst -Force
         Remove-Item -LiteralPath $src -Force -ErrorAction SilentlyContinue   # tidy scratch
         'OK: valid PDF saved'
     } else { 'FAIL: downloaded payload is not a valid PDF (existing file left untouched)' }
   }
   ```
   ```bash
   # Linux/macOS
   src='<downloaded-path>'; dst='<ZENNER_PDF_DIR>/<YYYYMMDD>.pdf'
   if [ ! -f "$src" ]; then echo 'FAIL: download did not occur'
   elif [ "$(head -c 4 "$src")" = '%PDF' ] && [ "$(stat -c%s "$src" 2>/dev/null || stat -f%z "$src")" -ge 5000 ]; then
     tmp="$dst.tmp.$$"; cp "$src" "$tmp" && mv -f "$tmp" "$dst" && rm -f "$src" && echo 'OK: valid PDF saved'
   else echo 'FAIL: downloaded payload is not a valid PDF (existing file left untouched)'; fi
   ```
   Notes: `%PDF` = 0x25 0x50 0x44 0x46; do NOT `-join ''` the bytes (that yields
   `37806870`, a false negative). The size floor rejects an empty/truncated or
   HTML-saved-as-`.pdf` payload. Distinguish "download did not occur" (step 6
   failed — operational, do not self-heal) from "not a valid PDF" (possible
   structural change). On **either** FAIL: `playwright-cli close`, then report the
   class and stop (do not leave the browser open relying only on the global rule).
8. `playwright-cli close`, then report invoice number, period, amount, saved
   path, number of playwright calls used, and **elapsed time** — compare the start
   timestamp you recorded in step 1 against a fresh `Get-Date` / `date` NOW (each
   `run_commands` call is a new shell, so re-fetch the end time; don't reuse `$t0`).

> **Considered & deferred (do NOT add without live proof):** reusing a saved
> `app_auth` cookie (`state-save`/`state-load`) to skip login. It saves only ~4s
> but persists a session token on disk (secret-at-rest) and adds a stale-cookie
> branch that complicates the flow — net-negative until measured against a real
> run. Revisit only if login becomes a meaningful time slice.

## Fallback (if the JSON endpoint in step 5 returns HTML or fails)
Open `https://myzenner.ae/online/Statements`, `snapshot` the table (newest row
on top). From the **same snapshot**, record the newest row's **invoice date** and
**reference (invoice number)** — you need both later (the `YYYYMMDD.pdf` filename
and the step 8 report). ⚠️ The table shows the date in the site's **locale format
(DD/MM/YYYY, UAE)**; convert to `YYYYMMDD` carefully — when the day ≤ 12 the order
is ambiguous, so prefer the primary JSON path (step 5, which returns an ISO date)
and never guess. Then click that row's Download
button, run `playwright-cli requests`, and read the `statementId=` value from the
`DownloadStatement` request; use it in step 6. (Clicking the button opens a
`blob:` URL and does NOT save a file — navigating the DownloadStatement URL is
what saves it, so prefer step 6.)

## Self-heal (IMPORTANT)

> **Guard — do NOT rewrite this file on operational failures.** Only rewrite it
> when you have **proven a structural change** (a renamed/removed selector, a
> moved endpoint, a changed JSON shape) **and** used the new way to fetch a real
> PDF. Do **NOT** self-heal on: wrong/expired credentials (login re-renders with
> a validation error), `NOT_JSON` that is the login page, DNS/TLS/timeout, 5xx,
> rate-limit/CAPTCHA, or `EMPTY` (account state). For those: `playwright-cli
> close`, report the failure class, and leave this file unchanged.

This is a live site: logins, layout, fields or endpoints can change. If a step
fails for a **structural** reason (see guard):
1. Investigate with the browser tool - `snapshot` the failing page,
   `playwright-cli requests` + `console` to see what it really calls, and
   `eval` to read data. Find the new correct way to log in and to reach the PDF.
2. Get the PDF with the discovered method (same folder + `YYYYMMDD.pdf` naming
   + verify `%PDF`).
3. Then UPDATE THIS FILE (do it yourself, do not wait to be asked), keeping it
   short:
   - Rewrite the "Current known-good method" section with the new working steps
     and its date.
   - Move the method that just stopped working into **History** below, with one
     line on what changed and any hint that may help again later.
   - Only change the Credentials section if the login itself changed.
4. If you still cannot get a PDF, leave this file unchanged and report exactly
   which step failed and what you observed (status codes, new field names, etc.).

## History (worked before - keep as hints; newest first)
- **2026-12-02 (v5.6.0)** - Fixed step 5: the combined `eval '(async()=>{fetch("/online/...")})()'`
  approach **cannot work** via `run_commands` on Windows — PowerShell splits native-command
  arguments on inner double-quotes (even inside single-quoted strings), producing
  "too many arguments: expected 2, received 3". Replaced with reliable two-call pattern:
  `goto` to the JSON URL + `eval 'document.body.innerText'` + local PowerShell
  `ConvertFrom-Json`. **Must NOT batch 5a+5b** in same shell call — the SPA's JS
  router redirects before eval reads (verified live: batched fails, separate works).
  Adds ~2 s (one extra playwright call) but eliminates all quoting fragility.
  Clean run (idempotency hit): **~50 s** wall-clock (7 playwright + 3 shell calls).
- **2026-12-02 (v5.5.0)** - Cycle 7 (3 sessions): secops CONVERGED; exec caught a
  cross-platform bug in the step-3 bash `.env` parse (CRLF `CR` retained + final
  line with no trailing newline dropped → wrong password value); fixed with
  `l=${l%$'\r'}` and `read -r l || [ -n "$l" ]`. A proposed persistent run-log was
  declined as scope-creep (the skill already reports outcome). Skill treated as
  CONVERGED after this — further cycles yielded only cosmetic/no findings.
- **2026-12-02 (v5.4.0)** - Cycle 6 caught a regression the v5.3 secret-hygiene
  change introduced and fixed it: env vars set in step 1 don't survive to later
  `run_commands` calls (each is a fresh shell), bash `set -a; . .env` **executes**
  the values (unsafe), and exported vars persist/are inherited by children. Fix:
  parse `.env` **literally** (no `source`), **non-exported**, **in the same command**
  that uses it (step 3 login; step 7 finalize); step 1 now only records the start
  timestamp (step 8 re-fetches the end time, not `$t0`); Config wording aligned.
- **2026-12-02 (v5.3.0)** - Cycle 5 (3 sessions: exec/secops/sched): secret
  hygiene — load `.env` into shell env vars **quietly** (never via a file-read that
  echoes the password) and fill login by **variable reference** (`"$env:ZENNER_*"`)
  so the secret never reaches the transcript; added the mandatory disclosure
  instruction if a secret ever surfaces; **stale-browser recovery** after step 2
  (close+retry once); Fallback now warns the table date is **DD/MM/YYYY (UAE)** so
  the filename isn't built from an ambiguous date. Path remains the
  `<ZENNER_PDF_DIR>` value. Confirmed no `hector-host_rules.md` change is needed.
- **2026-12-02 (v5.2.0)** - Cycle 4 (6 reviewer sessions: exec/bash/secops/perf/
  correctness/sched; perf+bash+correct = converged): fixed Fallback not capturing
  invoice date+number (filename/report broke); validate the `pub` filename
  fallback as ISO; documented the single-quote blind spot; added a single-instance
  invariant and made the staging temp unique (`$PID` / `$$`) so concurrent or
  crashed runs can't collide on `$dst.tmp`.
- **2026-12-02 (v5.1.0)** - Third cycle confirmed convergence (one agent returned
  "no findings"); applied 3 tiny nits: removed the now-dead optional eval-login
  fast-path from step 3 (the password's `!` makes it unusable), fixed the
  `$src`(PS)/`src`(bash) naming, and added an explicit `close` on step 7's FAIL
  branches. No further material improvements found — treat as converged.
- **2026-12-02 (v5.0.0)** - Second-pass audit (3 more reviewers) caught regressions
  the v4 hardening introduced and fixed them: **login reverted to fill-based**
  (single-quoted password arg = data, not code; the inline double-quoted `eval`
  corrupted `!`/`&`/`$` and the real password contains `!`; `click` also awaits
  navigation, fixing the un-awaited `submit()` false "credentials wrong");
  **step-5 eval single-quoted-whole** (JS internals use double quotes) so bash
  history-expansion can't mangle the `!`/`&` in the body; **`publishedDate`
  wired in** as the filename fallback (field confirmed present in the live JSON);
  **idempotency uses a pure inline check** (magic bytes + size) instead of
  pointing at step 7 (which moves files); **step 7 uses the literal
  `<ZENNER_PDF_DIR>` placeholder** (not an unexported `$env:` var) + distinguishes
  "download did not occur" from "not a PDF" + removes the scratch file on success;
  login-success match relaxed to prefix-not-`/Account/Login`. Rejected as bloat:
  `--file`/`set +H` mechanism, a shared verify helper, `%%EOF` trailer check,
  exporting `.env` into shell env.
- **2026-12-02 (v4.0.0)** - Hardening pass from 3 independent reviews (converged):
  **atomicity** (verify scratch PDF — magic bytes + ~5 KB floor — BEFORE
  promoting to the final name, so a bad download never clobbers a good file);
  **cross-platform finalize** (PS5.1/PS7+ and Linux/macOS bash blocks, per the
  general parity rule — `-Encoding Byte` breaks on PS7+, use `-AsByteStream`);
  **always `close` on every exit path** (no leaked browsers); **login-failure
  triage** (selector/credentials/network); **status + HTML-as-JSON detection**
  and `EMPTY`/null fail-fast in the eval; **sort newest-first** (don't trust
  `list[0]`); **idempotency** (skip download if a valid dated PDF already
  exists); **exact printed download path** (handles `credit-note (1).pdf`);
  **elapsed-time report**; **self-heal guard** (never rewrite on
  credential/network failures). Cookie reuse deliberately deferred (see note).
- **2026-12-02 (v3.0.0)** - Optimized: replaced `snapshot`+`fill`/`click` login
  with a single `eval` form-submit; replaced `goto` JSON page with `eval`+`fetch()`;
  reduced from 7 to 5 playwright calls (~32s → ~18s). Old method (v2) used
  snapshot → fill → fill → click → goto JSON → eval innerText — still works,
  kept as fallback in step 3 and step 5.
- **2026-12-01 (v2.0.0)** - method worked. Durable facts that still help:
  - Login posts to `/online/Account/LogIn` with `Email`, `Password`, `ReturnUrl`,
    and a hidden `__RequestVerificationToken` scraped from the page (ASP.NET
    anti-forgery). Success sets cookie `app_auth`.
  - List: `GET /online/Statements/GetStatements?offset=0&pageSize=N` ->
    `data.list[]` (fields: `reference`, `billSummaryId`, `billFromDate`,
    `billToDate`, `generationDate`, `grossAmount`; `statementId` is null).
  - Download: `GET /online/Statements/DownloadStatement?statementId=<billSummaryId>`.
    The `statementId` QUERY PARAM is the `billSummaryId`, not the null field.
  - The server always names downloads `credit-note.pdf`; rename to `YYYYMMDD.pdf`.

## Naming rule
`YYYYMMDD.pdf` = the INVOICE DATE = `generationDate` (the date printed on the
PDF, e.g. invoice dated 01/12/2026 -> `20261201.pdf`). If `generationDate` is
missing, fall back to `publishedDate`. The destination folder comes from the
`ZENNER_PDF_DIR` env var (read from `.env`).