@echo off
rem backup.bat - copy installed rules and skills from the agent folder back into this repo.
rem
rem   %USERPROFILE%\.agents\rules\<prefix>-<name>.md  ->  rules\<name>.md
rem   %USERPROFILE%\.agents\skills\<prefix>-<name>\   ->  skills\<name>\
rem
rem Use it after editing a rule or skill in the agent folder so the change reaches version control.
rem Copy-only: matching files are overwritten, NOTHING in the repo is ever deleted - a rule removed
rem in the agent folder stays in the repo and is reported. Only items carrying THIS repo's prefix
rem are touched. ".env" and friends never enter the repo.
rem Byte-identical in every rules repo - only rulesync.cfg (prefix=) differs.
rem
rem Exit codes: 0 ok (warnings included) | 1 config error | 2 copy failure

setlocal enabledelayedexpansion

set "URC=1"
set "MODE=backup"
set "SCRIPT_VERSION=1"
set "PREFIX="
set "REPO=%~dp0.."

:parse
set "A=%~1"
if "%A%"=="" goto :parsed
if /i "%A%"=="--dry-run"  set "MODE=dry-run"&shift&goto :parse
if /i "%A%"=="-h"         set "URC=0"&goto :usage
if /i "%A%"=="--help"     set "URC=0"&goto :usage
echo ERROR: unknown argument: !A! >&2
set "URC=1"
goto :usage

:parsed

rem --- repo root, config ---
for %%p in ("%REPO%") do set "REPO=%%~fp"
if not exist "%REPO%" (
  echo ERROR: repo path is not a directory: %REPO% >&2
  exit /b 1
)
set "CFG=%REPO%\rulesync.cfg"
if not exist "%CFG%" (
  echo ERROR: no rulesync.cfg at "%CFG%"
  echo        run this script from inside a rules repo
  exit /b 1
)

set "CFG_PREFIX="
set "EXCLUDE="
set "EXCLUDE_DIR="
for /f "usebackq tokens=1,* delims==" %%k in ("%CFG%") do (
  if "%%k"=="prefix"      set "CFG_PREFIX=%%l"
  if "%%k"=="exclude"     set "EXCLUDE=%%l"
  if "%%k"=="exclude_dir" set "EXCLUDE_DIR=%%l"
)
set "PREFIX=%CFG_PREFIX%"
if "%PREFIX%"=="" (
  echo ERROR: prefix= is missing in "%CFG%" >&2
  exit /b 1
)

echo(%PREFIX%| findstr /r "^[A-Za-z0-9][A-Za-z0-9._-]*$" >nul || (
  echo ERROR: invalid prefix '%PREFIX%' >&2
  exit /b 1
)
if "%PREFIX:~-1%"=="-" echo WARN: prefix '%PREFIX%' ends with '-', installed names will contain '--'

rem fixed layout: %USERPROFILE%\.agents\rules + \skills  ->  repo rules/ + skills/
set "AGENT_HOME=%USERPROFILE%\.agents"
set "RULES_SRC=%REPO%\rules"
set "SKILLS_SRC=%REPO%\skills"
set "RULES_DST=%AGENT_HOME%\rules"
set "SKILLS_DST=%AGENT_HOME%\skills"
set "REG_DIR=%AGENT_HOME%\ai_rules\sources"

set /a COPIED=0, FAILED=0, WARNED=0

set "PP=%PREFIX%-"
set /a PLEN=0
:len_loop
if defined PP ( set "PP=!PP:~1!"&set /a PLEN+=1&goto :len_loop )

rem --- main ---
pushd "%REPO%"

echo repo   : %REPO%
echo prefix : %PREFIX%
echo source : %AGENT_HOME%
if "%MODE%"=="dry-run" echo mode   : dry-run (nothing written)

call :check_registry
call :do_rules
call :do_skills
call :note_missing_rules
call :note_missing_skills

if "%MODE%"=="dry-run" (echo done   : would_copy=!COPIED! warnings=!WARNED! failures=!FAILED!) else (echo done   : copied=!COPIED! warnings=!WARNED! failures=!FAILED!)

if not "%MODE%"=="backup" goto :finish
git -C "%REPO%" rev-parse --git-dir >nul 2>&1 || goto :finish
echo --- repo git status ^(rules, skills^) ---
for /f "usebackq delims=" %%l in (`git -C "%REPO%" status --short -- rules skills 2^>nul`) do echo   %%l
for /f "usebackq delims=" %%l in (`git -C "%REPO%" diff --stat -- rules skills 2^>nul`) do echo   %%l
echo   review then commit: git -C "%REPO%" add rules skills

:finish
popd
if %FAILED% GTR 0 exit /b 2
exit /b 0

rem ---------------------------------------------------------------- subroutines

:do_rules
if not exist "%RULES_DST%" ( echo WARN: no installed rules at "%RULES_DST%" ^(run scripts\install.bat first^) & set /a WARNED+=1 & goto :eof )
for %%f in ("%RULES_DST%\%PREFIX%-*.md") do call :backup_rule "%%~f"
goto :eof

:backup_rule
rem %1 = full path of an installed rule file (carries the prefix)
set "SRCF=%~1"
set "ON=%~n1"
if /i "!ON:~0,%PLEN%!"=="%PREFIX%-" set "ON=!ON:~%PLEN%!"
if /i "!ON:~0,%PLEN%!"=="%PREFIX%-" (
  echo WARN: double-prefixed installed rule skipped: "%SRCF%"
  set /a WARNED+=1
  goto :eof
)
call :copy_file "%SRCF%" "%RULES_SRC%\!ON!.md"
goto :eof

:copy_file
rem %1 = src file   %2 = dst file inside the repo
if "%MODE%"=="dry-run" (
  echo   + %~1  -^>  %~2
  set /a COPIED+=1
  goto :eof
)
for %%d in ("%~2") do set "DSTDIR=%%~dpd"
if not exist "!DSTDIR!" mkdir "!DSTDIR!" 2>nul
if not exist "!DSTDIR!" ( echo ERROR: cannot create "!DSTDIR!" >&2 & set /a FAILED+=1 & goto :eof )
copy /y "%~1" "%~2" >nul
if errorlevel 1 ( echo ERROR: copy "%~1" -^> "%~2" failed >&2 & set /a FAILED+=1 & goto :eof )
set /a COPIED+=1
goto :eof

:sync_dir
rem %1 = src folder  %2 = dst folder ; robocopy /L is used for dry-run
set "FLAGS=/E /XD %EXCLUDE_DIR% /XF %EXCLUDE% /NFL /NDL /NJH /NJS /NP /R:1 /W:1"
if "%MODE%"=="dry-run" set "FLAGS=/L !FLAGS!"
robocopy "%~1" "%~2" !FLAGS!
set "RC=%ERRORLEVEL%"
if %RC% GEQ 8 (
  echo ERROR: robocopy failed, rc=!RC!: "%~1" -^> "%~2" >&2
  set /a FAILED+=1
)
goto :eof

:do_skills
if not exist "%SKILLS_DST%" ( echo WARN: no installed skills at "%SKILLS_DST%" ^(run scripts\install.bat first^) & set /a WARNED+=1 & goto :eof )
for /d %%d in ("%SKILLS_DST%\%PREFIX%-*") do call :backup_skill "%%~nxd"
goto :eof

:backup_skill
rem %1 = installed skill folder name (carries the prefix)
set "NAME=%~1"
if /i "!NAME:~0,%PLEN%!"=="%PREFIX%-" set "NAME=!NAME:~%PLEN%!"
if /i "!NAME:~0,%PLEN%!"=="%PREFIX%-" (
  echo WARN: double-prefixed installed skill skipped: "%SKILLS_DST%\%~1"
  set /a WARNED+=1
  goto :eof
)
echo skill: !NAME!  -^>  skills\!NAME!
call :sync_dir "%SKILLS_DST%\%~1" "%SKILLS_SRC%\!NAME!"
goto :eof

rem --- notes and registry ---

:note_missing_rules
for %%f in ("%RULES_SRC%\*.md") do (
  set "NM=%%~nf"
  if not exist "%RULES_DST%\%PREFIX%-!NM!.md" (
    echo NOTE: rules\!NM!.md is not installed - nothing to back up
    set /a WARNED+=1
  )
)
goto :eof

:note_missing_skills
for /d %%d in ("%SKILLS_SRC%\*") do call :note_one_skill "%%~nxd"
goto :eof

:note_one_skill
set "NM=%~1"
echo(!NM!| findstr /r "^\." >nul && goto :eof
if exist "%SKILLS_DST%\%PREFIX%-!NM!" goto :eof
echo NOTE: skills\!NM! is not installed - nothing to back up
set /a WARNED+=1
goto :eof

:check_registry
if not exist "%REG_DIR%\%PREFIX%.cfg" (
  echo NOTE: no registry entry for prefix '%PREFIX%' - run scripts\install.bat to record this repo path for the agent
  set /a WARNED+=1
  goto :eof
)
set "REGREPO="
for /f "usebackq tokens=1,* delims==" %%k in ("%REG_DIR%\%PREFIX%.cfg") do if "%%k"=="repo" set "REGREPO=%%l"
if defined REGREPO if not "!REGREPO!"=="%REPO%" (
  echo NOTE: registry says prefix '%PREFIX%' lives in !REGREPO! - this backup writes to %REPO%
  set /a WARNED+=1
)
goto :eof

:usage
echo backup.bat - bring agent-folder edits back into this rules repo ^(prefix from rulesync.cfg^)
echo.
echo   --dry-run    print what would be copied, write nothing
echo   -h, --help   this help
echo.
echo The prefix comes from rulesync.cfg; the folders are fixed:
echo   %USERPROFILE%\.agents\rules and \skills  back into  repo rules\ and skills\
echo Never deletes. Ends with 'git status --short' on the repo. See scripts\README.md.
exit /b %URC%


