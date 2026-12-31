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

## Building commands that survive the shell layers — MANDATORY (Windows)

Tool calls run as PowerShell → (optionally) `wsl.exe` → bash → ssh. Each layer
re-interprets `$ " ( ) |`. Two failure modes, both seen in practice:

1. **Inline nesting corrupts the command.** Building a complex remote command
   inline through `wsl.exe -e bash -c "... $var ... 'quotes' ..."` produces
   `syntax error near unexpected token '('`, `rm: invalid option`, etc.
   **Rule: any command with quotes/pipes/variables/subshells goes in a SCRIPT
   FILE** — author it on the Windows side (editor tool), then execute the file.
   Never assemble nested quotes inline across layers.

1b. **Remote Windows targets: ssh → cmd.exe → powershell is 3 layers.** Inline
    remote PowerShell corrupts `$var`/quotes/`$null` per layer. **Rule: author a
    `.ps1` locally, `scp` it to `C:/temp/x.ps1` (forward slashes), run
    `ssh <host> "powershell -NoProfile -ExecutionPolicy Bypass -File C:/temp/x.ps1"`,
    delete after.** Never inline nested quotes for remote Windows commands.
    (Full recipe: hector-ssh_scp rule, "Remote Windows" section.)

2. **Windows-authored scripts carry CRLF.** bash chokes on `\r`
   (`set: pipefail` errors, `head: invalid trailing option -- \r`, last-line
   breakage). **Rule: before piping/executing a Windows-authored script in bash
   (WSL or remote), strip CR and write UTF-8 without BOM:**
   ```powershell
   $c = (Get-Content $p -Raw) -replace "`r", ''
   [IO.File]::WriteAllText($p, $c, (New-Object System.Text.UTF8Encoding $false))
   ```

WSL-specific gotchas:
- **Tilde expansion depends on how bash receives the path.**
  `wsl.exe -e bash ~/script.sh` passes `~` as a literal filename operand —
  bash does not expand operands in that position → "No such file or
  directory". `wsl.exe -e bash -c "~/script.sh"` gives bash a command line
  to parse, where `~` at the start of a word expands normally.
  **Always use the `bash -c` form** (or absolute `/home/<user>/...` paths)
  when invoking WSL scripts.
- `$HOME` inside WSL can inherit a mangled Windows value (drive-letter path).
  Scripts must use `~` or a hardcoded `/home/<user>/`, never `$HOME`.
- Pass WSL-side paths as `/mnt/c/...` when copying files from Windows.

Verification habit: after writing a script file, `bash -n <file>` (syntax check)
before first execution when the command is non-trivial.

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