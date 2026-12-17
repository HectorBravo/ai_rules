@echo off
rem install-vendor-skills.bat - sync the third-party skills each user curates (idempotent).
rem
rem   template (tracked)  <repo>\vendor-skills.txt        comments only; never used as input
rem   your list (ignored) <repo>\vendor-skills.local.txt  created from the template on first run
rem
rem It is a SYNC, not a blind installer. Every run:
rem   1. reads installed global skills straight from `npx skills list -g --json` - no cache file,
rem      the CLI is the single source of truth, so nothing drifts when you install by hand
rem   2. adds only the entries that are NOT installed yet
rem   3. removes tracked skills whose <author>/<repo> left your list (never touches untracked ones)
rem   4. runs `npx skills update -g` so everything listed is at its latest version
rem
rem Telemetry of the `skills` CLI itself is always off before it runs (its own anonymous usage telemetry +
rem security-audit requests; nothing to do with the vendored skills): set DISABLE_TELEMETRY=1 + DO_NOT_TRACK=1
rem for every npx call, plus `npx skills config set -g telemetry false` (%USERPROFILE%\.config\skills\config.yaml).
rem See https://github.com/vercel-labs/skills/blob/main/docs/troubleshooting.md#telemetry
rem
rem node/npx is a prerequisite: Windows -> install Node.js from the web (nodejs.org); Linux/macOS ->
rem   sudo apt update && sudo apt install nodejs npm -y
rem The `skills` CLI itself needs no separate install: npx fetches it on first use. The list-vs-installed
rem diff is computed by a small Node script written to %TEMP% (node is already required; jq is not).
rem
rem Exit codes: 0 ok (warnings included) | 1 prerequisite/config error | 2 add or remove failure

setlocal enabledelayedexpansion

set "URC=1"
set "MODE=add"
set "LIST="
set "NOUPDATE="
set "REPO=%~dp0.."

set "DISABLE_TELEMETRY=1"
set "DO_NOT_TRACK=1"

:parse
set "A=%~1"
if "%A%"=="" goto :parsed
if /i "%A%"=="--list" (
  set LIST=%~2
  if not defined LIST ( echo ERROR: --list needs a file >&2 & exit /b 1 )
  shift
  shift
  goto :parse
)
if /i "%A%"=="--dry-run"   set "MODE=dry-run-add"&shift&goto :parse
if /i "%A%"=="--no-update" set "NOUPDATE=1"&shift&goto :parse
if /i "%A%"=="-h"          set "URC=0"&goto :usage
if /i "%A%"=="--help"      set "URC=0"&goto :usage
echo ERROR: unknown argument: !A! >&2
set "URC=1"
goto :usage

:parsed
for %%p in ("%REPO%") do set "REPO=%%~fp"
>nul 2>&1 chcp 65001

set "TEMPLATE=%REPO%\vendor-skills.txt"
if "%LIST%"=="" set "LIST=%REPO%\vendor-skills.local.txt"

set /a FAILED=0, WARNED=0, ADDED=0, REMOVED=0, SKIPPED=0

rem --- prerequisite: node + npx (never installed by this script) ---
where npx >nul 2>&1
if errorlevel 1 (
  echo ERROR: npx not found - Node.js is required. >&2
  echo        Windows: install Node.js from https://nodejs.org ^(web installer^). >&2
  echo        Linux/macOS: sudo apt update ^&^& sudo apt install nodejs npm -y >&2
  exit /b 1
)
for /f "usebackq delims=" %%v in (`node -v 2^>nul`) do set "NODEV=%%v"
echo npx    : npx on PATH ^(!NODEV!^)

rem --- telemetry of the skills CLI itself off: env vars (set above) + persisted global config ---
if not "%MODE%"=="dry-run-add" goto :telemetry_apply
echo telemetry: would set DISABLE_TELEMETRY=1 DO_NOT_TRACK=1 and run: npx skills config set -g telemetry false
goto :telemetry_done

:telemetry_apply
>nul 2>&1 call npx --yes -- skills@latest config set -g telemetry false
if errorlevel 1 (
  echo WARN: could not write the global skills config - env vars still disable it >&2
  set /a WARNED+=1
) else (
  echo telemetry: skills CLI disabled ^(env DISABLE_TELEMETRY=1 DO_NOT_TRACK=1 + global config telemetry=false^)
)

:telemetry_done

rem --- the per-user curated list; created from the tracked template on first run ---
if exist "%LIST%" goto :list_ready
if not exist "%TEMPLATE%" ( echo ERROR: no template at "%TEMPLATE%" >&2 & exit /b 1 )
if "%MODE%"=="dry-run-add" (
  echo list   : would create "%LIST%" from vendor-skills.txt ^(empty - add your own entries^)
  exit /b 0
)
copy /y "%TEMPLATE%" "%LIST%" >nul
if errorlevel 1 ( echo ERROR: cannot create "%LIST%" >&2 & exit /b 1 )
echo list   : created "%LIST%" from vendor-skills.txt - edit it, then re-run
exit /b 0

:list_ready
echo repo   : %REPO%
echo list   : %LIST%
if "%MODE%"=="dry-run-add" echo mode   : dry-run ^(nothing changed^)

rem --- read the list into one space-separated string (comments/blanks dropped by :read_list) ---
set "ENTRIES="
call :read_list
if not defined ENTRIES ( echo NOTE   : no entries in "%LIST%" - nothing to sync & exit /b 0 )

rem --- diff the list against what the CLI reports installed, using node (already a prerequisite) ---
set "PLANFILE=%TEMP%\vendor-skills-plan-%RANDOM%.txt"
set "JSFILE=%TEMP%\vendor-skills-diff-%RANDOM%.js"
call :write_diff_js
node "%JSFILE%" "%LIST%" "%PLANFILE%"
set "DIFFERR=!errorlevel!"
del /q "%JSFILE%" >nul 2>&1
if not "!DIFFERR!"=="0" exit /b 1

set "HASPLAN=0"
for /f "usebackq tokens=1,* delims= " %%r in ("%PLANFILE%") do (
  set "HASPLAN=1"
  call :apply_row "%%r" "%%s"
)
del /q "%PLANFILE%" >nul 2>&1
if "!HASPLAN!"=="0" echo NOTE   : nothing to do - list and installed skills already match

rem --- final update so everything listed is at its latest version ---
if defined NOUPDATE (
  echo update : skipped ^(--no-update^)
) else if "%MODE%"=="dry-run-add" (
  echo update : would run npx skills update -g
) else (
  echo update : npx skills update -g
  call npx --yes -- skills@latest update -g -y <nul
  if errorlevel 1 ( echo WARN: update reported a problem - re-run: npx skills update -g >&2 & set /a WARNED+=1 )
)

echo done   : added=!ADDED! removed=!REMOVED! up-to-date=!SKIPPED! warnings=!WARNED! failures=!FAILED!
echo note   : refresh these any time with: npx skills update -g
if !FAILED! GTR 0 exit /b 2
exit /b 0

:read_list
rem Builds ENTRIES from the list file; '#' starts a comment (also inline), blank lines ignored.
for /f "usebackq tokens=1,* delims=" %%a in ("%LIST%") do call :read_line "%%a"
goto :eof

:read_line
set "L=%~1"
if not defined L goto :eof
for /f "tokens=1 delims=#" %%c in ("!L!") do set "L=%%c"
call :trim "!L!"
if not defined L goto :eof
rem Must contain '/' and must not start with '-'.
if "!L:~0,1!"=="-" ( echo WARN: skipping '!L!' - expected ^<author^>/^<repo^> or ^<author^>/^<repo^>@^<skill^> >&2 & set /a WARNED+=1 & goto :eof )
if not "!L:/=!""==""!L!"" ( echo WARN: skipping '!L!' - expected ^<author^>/^<repo^> or ^<author^>/^<repo^>@^<skill^> >&2 & set /a WARNED+=1 & goto :eof )
if defined ENTRIES ( set "ENTRIES=!ENTRIES! !L!" ) else ( set "ENTRIES=!L!" )
goto :eof

:trim
rem %1 -> trimmed value in RETVAL (leading and trailing spaces removed)
set "T=%~1"
for /f "tokens=* delims= " %%t in ("!T!") do set "T=%%t"
:trim_end
if not "!T:~-1!"==" " goto :trimp_done
set "T=!T:~0,-1!"
goto :trim_end
:trimp_done
set "RETVAL=!T!"
goto :eof

:apply_row
rem %1 = skip | add | del   %2 = payload (entries for add, skill name for del)
set "ACT=%~1"
set "PAY=%~2"
if /i "%ACT%"=="skip" set /a SKIPPED+=1 & goto :eof
if /i "%ACT%"=="del"  (
  set /a REMOVED+=1
  echo        ^(no longer in your list^)
  if "%MODE%"=="dry-run-add" ( echo   + npx skills remove !PAY! -g -y & goto :eof )
  call npx --yes -- skills@latest remove "!PAY!" -g -y <nul
  if errorlevel 1 ( echo ERROR: failed to remove !PAY! >&2 & set /a FAILED+=1 )
  goto :eof
)
if /i "%ACT%"=="add" for %%e in (!PAY!) do (
  set /a ADDED+=1
  if "%MODE%"=="dry-run-add" ( echo   + npx skills add %%e -g -y & goto :eof )
  call npx --yes -- skills@latest add "%%e" -g -y <nul
  if errorlevel 1 ( echo ERROR: failed to add %%e >&2 & set /a FAILED+=1 )
)
goto :eof

:write_diff_js
rem Writes the diff program to %TEMP% and runs it: reads the list, asks the CLI what is installed,
rem emits one line per decision - "skip <entry>" | "add <entry>..." | "del <skill-name>".
rem Keyed on the repo (<author>/<repo>, case-insensitive) because that is how `skills` tracks sources;
rem an @skill suffix selects one skill of a repo already installed and must not re-add the whole repo.
>>"%JSFILE%" echo const fs=require("fs");
>>"%JSFILE%" echo const list=process.argv[2], plan=process.argv[3];
>>"%JSFILE%" echo const want=new Map();
>>"%JSFILE%" echo for (const raw of fs.readFileSync(list,"utf8").split(/\r?\n/)) {
>>"%JSFILE%" echo   const t=raw.split("#")[0].trim(); if(!t) continue;
>>"%JSFILE%" echo   const repo=t.split("@")[0].toLowerCase();
>>"%JSFILE%" echo   if(!want.has(repo)) want.set(repo,[]);
>>"%JSFILE%" echo   want.get(repo).push(t);
>>"%JSFILE%" echo }
>>"%JSFILE%" echo let out="";
>>"%JSFILE%" echo try {
>>"%JSFILE%" echo   const inst=JSON.parse(require("child_process").execSync(
>>"%JSFILE%" echo     "npx --yes skills@latest list -g --json",
>>"%JSFILE%" echo     {stdio:["ignore","pipe","ignore"],env:{...process.env,DISABLE_TELEMETRY:"1",DO_NOT_TRACK:"1"}}
>>"%JSFILE%" echo   ).toString());
>>"%JSFILE%" echo   const have=new Set(inst.filter(s=^>s.source^&^&s.status==="tracked")
>>"%JSFILE%" echo                          .map(s=^>String(s.source).toLowerCase()));
>>"%JSFILE%" echo   for (const [repo,l] of want) out+=(have.has(repo)?"skip ":"add  ")+l.join(" ")+"\n";
>>"%JSFILE%" echo   for (const s of inst) {
>>"%JSFILE%" echo     const src=String(s.source||"").toLowerCase();
>>"%JSFILE%" echo     if (src ^&^& !want.has(src)) out+="del   "+s.name+"\n";
>>"%JSFILE%" echo   }
>>"%JSFILE%" echo } catch(e){ console.error("ERROR: could not read installed skills: "+e.message); process.exit(3); }
>>"%JSFILE%" echo fs.writeFileSync(plan,out);
goto :eof

:usage
echo install-vendor-skills.bat - sync the skills listed in vendor-skills.local.txt ^(repo root^)
echo.
echo Adds what is missing, removes tracked skills that left your list, then updates everything.
echo.
echo   --list ^<f^>    use another list file instead of the default per-user list
echo   --dry-run     print the plan, change nothing
echo   --no-update   skip the final `npx skills update -g`
echo   -h, --help    this help
echo.
echo Telemetry of the skills CLI itself is disabled for every call ^(DISABLE_TELEMETRY=1, DO_NOT_TRACK=1, and
echo `npx skills config set -g telemetry false`^). See scripts\README.md.
exit /b %URC%