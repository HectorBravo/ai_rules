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

Windows OpenSSH has **no ControlMaster/ControlPath support**. Options, in
preference order:

1. Run ssh/scp from WSL and apply steps 1–4 there.
2. Without WSL: minimize calls — batch every remote command into ONE
   `ssh <host> '<cmd1>; <cmd2>; ...'` invocation, and push/pull files in as
   few `scp` transfers as possible. State the limitation in the final report.

## Forbidden

- Per-command fresh connections when a master already exists for that host.
- Sockets in the project/repo directory.
- `pkill`/`taskkill` on ssh processes to "clean up".