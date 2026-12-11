---
name: hector-os_host
description: >-
  OS-specific host rules: detect the environment once at start, quote shell
  metacharacters on every platform, require explicit user approval before
  installing anything, and follow the matching privileges set (Windows with or
  without admin, Linux/macOS non-privileged, sudo only when requested).
---

# Host Rules

**MANDATORY — detect your environment ONCE at start:** `$PSVersionTable.PSVersion` (Windows) or
`uname -a` (Linux/macOS), then follow the matching ruleset below.

## Quoting arguments (all platforms) — MANDATORY

PowerShell and bash/zsh both treat bare metacharacters as operators/control
chars. **Always single-quote** any argument containing one of:

```
&  |  >  <  (  )  $  `  !  ;  ,  \  #  {  }  [  ]  '  "  *  ?  ^  =  @  %
```

Effect when left unquoted:

| Char | PowerShell | bash / zsh |
|------|-----------|------------|
| `&`  | call operator → parse error | backgrounds the command silently |
| `\|` | pipe | pipe |
| `>` `<` | redirect | redirect |
| `(` `)` | sub-expression | subshell |
| `$`  | variable/property expansion | variable expansion |
| `` ` `` | escape / line continuation | command substitution |
| `!`  | negation/history | history expansion |
| `;`  | statement separator | statement separator |
| `\`  | harmless | escape char |

Rules: single-quote URLs with query params (`goto '...list?offset=0&pageSize=5'`) and any
password/token (`fill <ref> '!&n2mXYZ^%!C'`). When in doubt, single-quote — safe on both shells.

## Software installation — MANDATORY user approval

**Never install anything without explicit user approval**, including: package managers
(`npm i -g`, `pip`, `apt`, `choco`, `winget`, `brew`, `nuget`); running a downloaded installer;
adding a project dependency; registering a CLI/service. Before installing, state **what**
(name+version), **why** (which step needs it), **where** (user/project/system level) — then wait.

---

## Windows with Admin
- **Only if the user explicitly requests elevation** — never assume admin.
- Elevated PowerShell (`Start-Process powershell -Verb RunAs`) when needed.
- May install system-wide, modify registry, manage services.
- All tool calls: PowerShell.

## Windows without Admin (DEFAULT)
- Assume non-privileged unless told otherwise.
- Standard PowerShell only (no elevation).
- User-level installs only (`-Scope CurrentUser`); no HKLM, no services.
- All tool calls: PowerShell.

## Linux / macOS
- Assume non-privileged unless told otherwise.
- bash/zsh commands. Package managers: `apt`, `yum`, `pacman` (detect which) — macOS: `brew`.
- Secrets: `secret-tool`/agent on Linux, Keychain (`security`) on macOS.
- Use `sudo` only when explicitly requested.
- All tool calls: bash.