@echo off
rem install-vendor-skills.bat - first install (or refresh) of the third-party skills each user curates.
rem
rem   template (tracked)  <repo>\vendor-skills.txt        comments only; never used as input
rem   your list (ignored) <repo>\vendor-skills.local.txt  created from the template on first run
rem   every entry         npx skills add <entry> -g -y    (-g global, -y never ask)
rem
rem Telemetry of the `skills` CLI itself is always off before it runs (its own anonymous usage telemetry +
rem security-audit requests; nothing to do with the vendored skills): set DISABLE_TELEMETRY=1 + DO_NOT_TRACK=1
rem for every npx call, plus `npx skills config set -g telemetry false` (%USERPROFILE%\.config\skills\config.yaml).
rem See https://github.com/vercel-labs/skills/blob/main/docs/troubleshooting.md#telemetry
rem
rem node/npx is a prerequisite: Windows -> install Node.js from the web (nodejs.org); Linux/macOS ->
rem   sudo apt update && sudo apt install nodejs npm -y
rem The `skills` CLI itself needs no separate install: npx fetches it on first use.
rem Nothing is deleted; skills removed from the list stay installed until you remove them by hand.
rem
rem Exit codes: 0 ok (warnings included) | 1 prerequisite/config error | 2 add failure

setlocal enabledelayedexpansion

set "URC=1"
set "MODE=add"
set "LIST="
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
if /i "%A%"=="--dry-run" set "MODE=dry-run-add"&shift&goto :parse
if /i "%A%"=="-h"        set "URC=0"&goto :usage
if /i "%A%"=="--help"    set "URC=0"&goto :usage
echo ERROR: unknown argument: !A! >&2
set "URC=1"
goto :usage

:parsed
for %%p in ("%REPO%") do set "REPO=%%~fp"
>nul 2>&1 chcp 65001

set "AGENT_HOME=%USERPROFILE%\.agents"
set "TEMPLATE=%REPO%\vendor-skills.txt"
if "%LIST%"=="" set "LIST=%REPO%\vendor-skills.local.txt"

set /a FAILED=0, WARNED=0, ADDED=0

rem --- prerequisite: node + npx (never installed by this script) ---
where npx >nul 2>&1
if errorlevel 1 (
  echo ERROR: npx not found - Node.js is required. >&2
  echo        Windows: install Node.js from https://nodejs.org ^(web installer^). >&2
  echo        Linux/macOS: sudo apt update ^&^& sudo apt install nodejs npm -y >&2
  exit /b 1
)
for /f "usebackq delims=" %%v in (`node -v 2^>nul`) do set "NODEV=%%v"
echo npx    : npx on PATH (!NODEV!)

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
if "%MODE%"=="dry-run-add" echo mode   : dry-run (nothing installed)
set /a N=0
for /f "usebackq eol=# tokens=1,*" %%e in ("%LIST%") do call :add_entry "%%e"
if !N! EQU 0 echo NOTE   : no entries in "%LIST%" - nothing to install
goto :finish

:add_entry
rem %1 = one <author>/<repo> or <author>/<repo>@<skill> entry
set "ENTRY=%~1"
for /f "tokens=1* delims=	" %%a in ("!ENTRY!") do set "ENTRY=%%a"
for /f "tokens=* delims= " %%a in ("!ENTRY!") do set "ENTRY=%%a"
if "!ENTRY!"=="" goto :eof
rem Must contain '/' and must not start with '-'.
if "!ENTRY:~0,1!"=="-" goto :add_entry_bad
if not "!ENTRY:/=!"=="!ENTRY!" goto :add_entry_ok

:add_entry_bad
echo WARN: skipping '!ENTRY!' - expected ^<author^>/^<repo^> or ^<author^>/^<repo^>@^<skill^>
set /a WARNED+=1
goto :eof

:add_entry_ok
set /a N+=1, ADDED+=1
if "%MODE%"=="dry-run-add" ( echo   + npx skills add !ENTRY! -g -y & goto :eof )
echo skill !N!: npx skills add !ENTRY! -g -y
call npx --yes -- skills@latest add "!ENTRY!" -g -y <nul
if errorlevel 1 ( echo ERROR: failed to add !ENTRY! >&2 & set /a FAILED+=1 )
goto :eof

:finish
echo done   : added=!ADDED! warnings=!WARNED! failures=!FAILED!
if !FAILED! GTR 0 exit /b 2
exit /b 0

:usage
echo install-vendor-skills.bat - first install (or refresh) of the skills listed in vendor-skills.local.txt ^(repo root^)
echo.
echo   --list ^<f^>    use another list file instead of the default per-user list
echo   --dry-run     print the commands, install nothing
echo   -h, --help    this help
echo.
echo Telemetry of the skills CLI itself is disabled for every call ^(DISABLE_TELEMETRY=1, DO_NOT_TRACK=1, and
echo `npx skills config set -g telemetry false`^). Never deletes. See scripts\README.md.
exit /b %URC%
