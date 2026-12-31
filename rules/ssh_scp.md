---
name: hector-ssh_scp
description: >-
  Remote-command efficiency: open ONE SSH ControlMaster connection per host at
  task start and reuse it for every ssh/scp call (~20x faster than a fresh
  handshake), with keepalives, a session-temp socket path, re-establish-on-death,
  and cleanup at task end. Windows OpenSSH has no multiplexing — use WSL ssh or
  batch commands instead.
---

# SSH/SCP session reuse — MANDATORY

Every fresh `ssh`/`scp` pays full TCP + auth + key-exchange handshake per call
(measured: ~2.2 s fresh vs ~0.1 s multiplexed, ~20x). Multiplexing removes
that handshake, so every connection benefits. When a task needs **2 or more**
remote commands to the same host, reuse one connection.

## 1. Open the master once, at task start

Linux/macOS (bash/zsh):

```bash
CM="${AI_DIR:-${TMPDIR:-/tmp}/ai_artifacts/<session>}/ssh-cm-<host>"
ssh -N -f -o ControlMaster=yes -o ControlPath="$CM" -o ControlPersist=8h \
    -o ServerAliveInterval=15 -o ServerAliveCountMax=4 \
    <host>   # -N before the host; host alias from ~/.ssh/config
```

Socket path lives in the session temp folder (never in the repo — see core
rules on temp files). `ControlPersist=8h` keeps it alive after the opener
exits; keepalives stop an idle channel being dropped by the server or network.

## 2. Reuse for every call

```bash
ssh -o ControlPath="$CM" <host> '<cmd>'
scp -o ControlPath="$CM" <local> <host>:<path>
```

Always pass `-o ControlPath` explicitly — shell aliases/functions that wrap
ssh may drop it. Batch independent commands in one call anyway (core rule).

## 3. Re-establish on death, once

If a multiplexed call fails with `socket does not exist` / `mux client: socket
connect failed`: the master died. Re-open it once (step 1), then retry the
command once. Two consecutive failures → fall back to fresh connections and
note it; do not loop.

## 4. Teardown at task end

```bash
ssh -O exit -o ControlPath="$CM" <host> 2>/dev/null
rm -f "$CM"
```

Kill only this task's master (its socket/PID) — never other sessions' sockets
(`ssh -O exit` on an unrelated path is out of scope; broad `pkill ssh` is
forbidden — see core rules).

## Windows

Windows OpenSSH (`OpenSSH_for_Windows`) has **no ControlMaster/ControlPath
support** — multiplexing is impossible with it. Detect WSL first
(`wsl.exe -l -v` / `wsl.exe which ssh`), then:

### Windows WITH WSL — full multiplexing (preferred, ~20x speedup)

WSL's `/usr/bin/ssh` is real OpenSSH; run steps 1–4 inside WSL. Do NOT build
the ssh commands inline through PowerShell (see os_host rule: script files
only). Recipe, validated in practice:

1. **Stage auth material in WSL** (once per host): `~/.ssh/known_hosts_<host>`
   (via `ssh-keyscan -p <port> <host>`), and if password auth: a `~/.ssh/askpass.sh`
   (`#!/bin/bash` + `echo '<password>'`, `chmod 700`). Never echo the password
   into the chat/logs.

2. **Open the master** — author `open_master.sh` on the Windows side, strip CRLF
   (os_host rule), copy to WSL (`/mnt/c/...` → `/home/<user>/`), run with
   `wsl.exe -e bash -c "~/open_master.sh"`:
   ```bash
   CM=~/ssh-cm-<host>            # socket in WSL home; NOT in any repo
   rm -f "$CM"
   export SSH_ASKPASS=$HOME/.ssh/askpass.sh SSH_ASKPASS_REQUIRE=force DISPLAY=wsl:0
   ssh -MNf -o ControlMaster=yes -o ControlPath="$CM" -o ControlPersist=8h \
       -o ServerAliveInterval=15 -o ServerAliveCountMax=4 \
       -o UserKnownHostsFile=$HOME/.ssh/known_hosts_<host> \
       -o StrictHostKeyChecking=yes -p <port> <user>@<host>
   ```
   Verify: `wsl.exe -e bash -c "ls -la ~/ssh-cm-<host>"` must show a socket
   (`srw-------`). Expect `MASTER_UP`.

3. **Reuse** via a runner script (avoids re-quoting per call):
   ```bash
   # runner.sh — arg form: ~/runner.sh '<remote cmd>'
   CM=~/ssh-cm-<host>
   ssh -o ControlPath="$CM" <user>@<host> "$@"     # or: ... 'bash -s'  to pipe a script
   ```
   Invoke: `wsl.exe -e bash -c "~/runner.sh 'remote cmd'"` or
   `wsl.exe -e bash -c "cat /mnt/c/.../script.sh | ~/runner.sh"`.
   Measured: ~0.3 s/command vs ~2–3 s fresh (through a WAN tunnel).

4. **Re-establish on death / teardown** — same as steps 3–4 above, run inside
   WSL: re-open once, retry once; at task end
   `wsl.exe -e bash -c "ssh -O exit -o ControlPath=~/ssh-cm-<host> <user>@<host>; rm -f ~/ssh-cm-<host>"`.

Gotchas (all observed):
- **Tilde expansion depends on how bash receives the path** (same mechanism as
  the os_host rule): `wsl.exe -e bash ~/script.sh` passes `~` as a literal
  filename operand → "No such file or directory"; `wsl.exe -e bash -c
  "~/script.sh"` lets bash parse and expand it. **Always use the `bash -c`
  form** (or absolute `/home/<user>/...` paths).
- `$HOME` in WSL may leak a Windows path → use `~` / absolute `/home/<user>/`.
- Host-key changes (IP reassigned to a different machine) → `ssh-keygen -R
  '[<host>]:<port>'` in WSL, re-keyscan; a stale key = hard failure, not a prompt.
- Password auth from a script: `SSH_ASKPASS_REQUIRE=force` + `DISPLAY` set, or
  ssh refuses the askpass helper.

### Windows WITHOUT WSL — no multiplexing possible

Accept the per-call handshake; compensate by **minimizing calls**:
- Batch every remote command into ONE `ssh <host> '<cmd1>; <cmd2>; ...'`.
- Push/pull files in as few `scp` transfers as possible.
- A persistent interactive session (`ssh` then reuse the shell) is not available
  through non-interactive tool calls — do not attempt it.
- State the limitation in the final report.

#### Password auth without WSL (validated in practice)

Windows OpenSSH `ssh.exe`/`scp.exe` + askpass — works headless, no pageant needed:

```powershell
# askpass.cmd — author via ARRAY values, never inline `r`n (Set-Content writes
# backticks literally and ssh then echoes garbage → "Permission denied"):
Set-Content -Encoding ASCII askpass.cmd -Value '@echo off','echo <password>'
$env:SSH_ASKPASS='<abs path>\askpass.cmd'; $env:SSH_ASKPASS_REQUIRE='force'; $env:DISPLAY='dummy'
ssh -o PreferredAuthentications=password,keyboard-interactive <user>@<host> '<cmd>'
scp <local> <user>@<host>:<remote>    # same env vars apply
```

- First contact: `-o StrictHostKeyChecking=accept-new` once, or pre-seed
  `known_hosts` (`ssh-keyscan` may fail against some servers — fall back to the
  fingerprint from a previous trusted connection + plink `-hostkey`).
- Delete the askpass.cmd + any token files at task end (secrets rule).
- Prefer ssh over WinRM for these hosts: WinRM/5985 is typically firewalled and
  costs several dead calls to discover.

#### Remote Windows (cmd default shell) — script-file pattern (strongest quoting)

ssh → cmd.exe → powershell is 3 quoting layers; inline nesting corrupts `$var`,
quotes, `$null` unpredictably. **Never inline complex remote PowerShell.** Instead:

1. Author the `.ps1` locally (`Set-Content -Encoding ASCII`).
2. `scp` it to the remote (`C:/temp/x.ps1` — **forward slashes** survive cmd).
3. Execute: `ssh <host> "powershell -NoProfile -ExecutionPolicy Bypass -File C:/temp/x.ps1"`.
4. Delete the remote script (+ secrets) at task end.

This is the os_host "script files" rule applied to remote Windows; every inline
attempt failed in practice, every script-file attempt worked.

## Forbidden

- Per-command fresh connections when a master already exists for that host.
- Sockets in the project/repo directory.
- `pkill`/`taskkill` on ssh processes to "clean up".
- Building nested-quote ssh commands inline through `wsl.exe -e bash -c "..."`
  (use script files — see os_host rule).