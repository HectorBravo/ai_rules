@echo off
rem install.bat - copy this repo's rules/ and skills/ into the agent folder under the repo prefix.
rem
rem   rules\<name>.md      ->  %USERPROFILE%\.agents\rules\<prefix>-<name>.md
rem   skills\<name>\       ->  %USERPROFILE%\.agents\skills\<prefix>-<name>\
rem
rem Copy-only: matching rules and skill files are overwritten, NOTHING is ever deleted. Items
rem renamed or removed on one side leave the other side's copy; both scripts report them as
rem ORPHAN warnings and leave the decision to you.
rem Byte-identical in every rules repo - only rulesync.cfg (prefix=) differs.
rem
rem Exit codes: 0 ok (warnings included) | 1 config error | 2 copy failure

setlocal enabledelayedexpansion

set "URC=1"
set "MODE=install"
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
set "CFG_CLINK="
for /f "usebackq tokens=1,* delims==" %%k in ("%CFG%") do (
  if "%%k"=="prefix"      set "CFG_PREFIX=%%l"
  if "%%k"=="exclude"     set "EXCLUDE=%%l"
  if "%%k"=="exclude_dir" set "EXCLUDE_DIR=%%l"
  if "%%k"=="cline_link"  set "CFG_CLINK=%%l"
)
set "PREFIX=%CFG_PREFIX%"
if "%PREFIX%"=="" (
  echo ERROR: prefix= is missing in "%CFG%" >&2
  exit /b 1
)

rem prefix must be letters/digits/dot/dash/underscore, and not end with '-'
echo(%PREFIX%| findstr /r "^[A-Za-z0-9][A-Za-z0-9._-]*$" >nul || (
  echo ERROR: invalid prefix '%PREFIX%' >&2
  exit /b 1
)
set "PP=%PREFIX%-"
if "%PREFIX:~-1%"=="-" echo WARN: prefix '%PREFIX%' ends with '-', installed names will contain '--'

rem fixed layout: repo rules/ + skills/  ->  %USERPROFILE%\.agents\rules + \skills
set "AGENT_HOME=%USERPROFILE%\.agents"
set "RULES_SRC=%REPO%\rules"
set "SKILLS_SRC=%REPO%\skills"
set "RULES_DST=%AGENT_HOME%\rules"
set "SKILLS_DST=%AGENT_HOME%\skills"
set "REG_DIR=%AGENT_HOME%\ai_rules\sources"
set "MAN_DIR=%AGENT_HOME%\ai_rules\manifest"
set "CLINK=%CFG_CLINK%"

set /a COPIED=0, FAILED=0, WARNED=0
set "MANIFEST="

rem length of "<prefix>-" for prefix tests
set /a PLEN=0
:len_loop
if defined PP ( set "PP=!PP:~1!"&set /a PLEN+=1&goto :len_loop )

rem --- main ---
pushd "%REPO%"

echo repo   : %REPO%
echo prefix : %PREFIX%
echo target : %AGENT_HOME%
if "%MODE%"=="dry-run" echo mode   : dry-run (nothing written)

call :do_rules
call :do_skills
call :warn_orphans
call :write_state
call :link_cline

if "%MODE%"=="dry-run" (echo done   : would_copy=!COPIED! warnings=!WARNED! failures=!FAILED!) else (echo done   : copied=!COPIED! warnings=!WARNED! failures=!FAILED!)

:finish
popd
if %FAILED% GTR 0 exit /b 2
exit /b 0

rem ---------------------------------------------------------------- subroutines

:do_rules
if not exist "%RULES_SRC%" ( echo WARN: no rules folder at "%RULES_SRC%" & set /a WARNED+=1 & goto :eof )
set /a TOP=0
for %%f in ("%RULES_SRC%\*.md") do set /a TOP+=1
set /a ALL=0
for /f "usebackq delims=" %%f in (`dir /b /s /a-d "%RULES_SRC%\*.md" 2^>nul`) do set /a ALL+=1
if !ALL! GTR !TOP! (
  echo WARN: nested rule files are ignored, only the top level is installed
  echo         !TOP! top-level of !ALL! .md files under rules\
  set /a WARNED+=1
)
for %%f in ("%RULES_SRC%\*.md") do call :install_rule "%%~f"
goto :eof

:install_rule
rem %1 = full path to a repo rule file
set "SRCF=%~1"
set "BASE=%~nx1"
set "NAME=%~n1"
if /i "!BASE:~0,%PLEN%!"=="%PREFIX%-" (
  echo WARN: rules\!BASE! already carries the prefix, skipped ^(would become %PREFIX%-!BASE!^)
  set /a WARNED+=1
  goto :eof
)
call :copy_file "%SRCF%" "%RULES_DST%\%PREFIX%-%BASE%"
set "MANIFEST=!MANIFEST! rules:!NAME!"
goto :eof

:copy_file
rem %1 = src file   %2 = dst file
if "%MODE%"=="dry-run" (
  echo   + %~1  -^>  %~2
  set /a COPIED+=1
  goto :eof
)
for %%d in ("%~2") do set "DSTDIR=%%~dph"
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
if not exist "%SKILLS_SRC%" ( echo WARN: no skills folder at "%SKILLS_SRC%" & set /a WARNED+=1 & goto :eof )
for /d %%d in ("%SKILLS_SRC%\*") do call :install_skill "%%~nxd"
goto :eof

:install_skill
rem %1 = skill folder name, no path
set "NAME=%~1"
echo(%NAME%| findstr /r "^\." >nul && goto :eof
if /i "!NAME:~0,%PLEN%!"=="%PREFIX%-" (
  echo WARN: skills\!NAME! already carries the prefix, skipped ^(would become %PREFIX%-!NAME!^)
  set /a WARNED+=1
  goto :eof
)
echo skill: !NAME!  -^>  %SKILLS_DST%\%PREFIX%-!NAME!
call :sync_dir "%SKILLS_SRC%\!NAME!" "%SKILLS_DST%\%PREFIX%-!NAME!"
set "MANIFEST=!MANIFEST! skills:!NAME!"
goto :eof

rem --- state ---

:warn_orphans
rem installed items of OUR prefix with no repo counterpart - reported, never deleted
for %%f in ("%RULES_DST%\%PREFIX%-*.md") do (
  set "ON=%%~nf"
  if /i "!ON:~0,%PLEN%!"=="%PREFIX%-" set "ON=!ON:~%PLEN%!"
  if not exist "%RULES_SRC%\!ON!.md" (
    echo ORPHAN: "%RULES_DST%\!ON!.md"  - no rules\!ON!.md in the repo; delete it by hand if unwanted
    set /a WARNED+=1
  )
)
for /d %%d in ("%SKILLS_DST%\%PREFIX%-*") do (
  set "OD=%%~nxd"
  if /i "!OD:~0,%PLEN%!"=="%PREFIX%-" set "OD=!OD:~%PLEN%!"
  if not exist "%SKILLS_SRC%\!OD!" (
    echo ORPHAN: "%SKILLS_DST%\!OD!"  - no skills\!OD! in the repo; delete it by hand if unwanted
    set /a WARNED+=1
  )
)
goto :eof

:write_state
if not "%MODE%"=="install" goto :eof
if not exist "%REG_DIR%" mkdir "%REG_DIR%" 2>nul
if not exist "%MAN_DIR%" mkdir "%MAN_DIR%" 2>nul
if not exist "%REG_DIR%" ( echo ERROR: cannot write "%REG_DIR%" >&2 & set /a FAILED+=1 & goto :eof )
set "REPO_URL=no-remote"
for /f "usebackq delims=" %%u in (`git -C "%REPO%" remote get-url origin 2^>nul`) do set "REPO_URL=%%u"
set "STAMP=%DATE% %TIME%"
for /f "usebackq delims=" %%t in (`powershell -NoProfile -Command "(Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')" 2^>nul`) do set "STAMP=%%t"
set "PREV="
if exist "%REG_DIR%\%PREFIX%.cfg" for /f "usebackq tokens=1,* delims==" %%k in ("%REG_DIR%\%PREFIX%.cfg") do if "%%k"=="repo" set "PREV=%%l"
if defined PREV if not "!PREV!"=="%REPO%" (
  echo NOTE: prefix '%PREFIX%' was installed from !PREV! before; registry now points at %REPO%
  set /a WARNED+=1
)
> "%REG_DIR%\%PREFIX%.cfg" (
  echo prefix=%PREFIX%
  echo repo=%REPO%
  echo repo_url=!REPO_URL!
  echo installed=!STAMP!
  echo script_version=%SCRIPT_VERSION%
)
if errorlevel 1 ( echo ERROR: cannot write the registry >&2 & set /a FAILED+=1 & goto :eof )
if not "%MANIFEST%"=="" (
  rem merge, never clobber: the manifest keeps every item this repo has ever installed
  if not exist "%MAN_DIR%\%PREFIX%.txt" type nul > "%MAN_DIR%\%PREFIX%.txt"
  for %%m in (%MANIFEST%) do findstr /x /c:"%%m" "%MAN_DIR%\%PREFIX%.txt" >nul 2>&1 || >> "%MAN_DIR%\%PREFIX%.txt" echo %%m
)
goto :eof

:link_cline
if "%CLINK%"=="" goto :eof
set "CLT=%CLINK%"
if "%CLT:~0,1%"=="~" set "CLT=%USERPROFILE%!CLT:~1!"
if not "%CLT:~1,1%"==":" if not "%CLT:~0,1%"=="\" set "CLT=%USERPROFILE%\%CLT%"
for %%p in ("%CLT%") do set "CLPAR=%%~dpp"
for %%p in ("%CLT%") do set "CLBASE=%%~nxp"
set "OLDNM=%CLBASE%_old"
set "CLTOLD=%CLT%_old"

set "CLFOUND="
where cline >nul 2>&1 && set "CLFOUND=1"
if exist "%USERPROFILE%\.cline\" set "CLFOUND=1"
if exist "%USERPROFILE%\.vscode\extensions\saoudrizwan.claude-dev*" set "CLFOUND=1"
if exist "%APPDATA%\Code\User\globalStorage\saoudrizwan.claude-dev" set "CLFOUND=1"
if not defined CLFOUND (
  echo NOTE: cline not detected on this system - skipped the rules link "%CLT%" ^(cline_link= in rulesync.cfg controls it^)
  set /a WARNED+=1
  goto :eof
)

if not "%MODE%"=="dry-run" goto :clink_apply
rem --- dry-run: report the intent, write nothing ---
if not exist "%CLT%" ( echo link   : would create "%CLT%" -^> "%RULES_DST%" & goto :eof )
fsutil reparsepoint query "%CLT%" >nul 2>&1
if errorlevel 1 (
  if exist "%CLTOLD%" (
    echo link   : "%CLT%" is a real folder and "%CLTOLD%" already exists - would leave both untouched
  ) else (
    echo link   : would move "%CLT%" to "%CLTOLD%", then point "%CLT%" -^> "%RULES_DST%"
  )
  goto :eof
)
call :link_target
if /i "!OLD!"=="%RULES_DST%" ( echo link   : up to date ^("!CLT!" -^> !OLD!^) & goto :eof )
echo link   : would re-point "%CLT%" -^> "%RULES_DST%" ^(was -^> !OLD!^)
goto :eof

:clink_apply
if not exist "%RULES_DST%\" ( echo WARN: "%RULES_DST%" does not exist - skipped the rules link & set /a WARNED+=1 & goto :eof )
if not exist "%CLPAR%" mkdir "%CLPAR%" 2>nul
if not exist "%CLPAR%" ( echo WARN: cannot create "%CLPAR%" & set /a WARNED+=1 & goto :eof )
if not exist "%CLT%" (
  mklink /J "%CLT%" "%RULES_DST%" >nul
  if errorlevel 1 ( echo ERROR: cannot create the link "%CLT%" >&2 & set /a FAILED+=1 & goto :eof )
  echo link   : created "%CLT%" -^> "%RULES_DST%"
  goto :eof
)
fsutil reparsepoint query "%CLT%" >nul 2>&1
if errorlevel 1 goto :clink_real
call :link_target
if /i "!OLD!"=="%RULES_DST%" ( echo link   : up to date ^("!CLT!" -^> !OLD!^) & goto :eof )
rmdir "%CLT%"
if errorlevel 1 ( echo WARN: cannot replace the link "%CLT%" & set /a WARNED+=1 & goto :eof )
mklink /J "%CLT%" "%RULES_DST%" >nul
if errorlevel 1 ( echo ERROR: cannot create the link "%CLT%" >&2 & set /a FAILED+=1 & goto :eof )
echo link   : re-pointed "%CLT%" -^> "%RULES_DST%"  (was -^> !OLD!)
set /a WARNED+=1
goto :eof

:clink_real
rem a real folder sits where the link belongs: keep it as <path>_old, never delete it
if exist "%CLTOLD%" (
  echo WARN: "%CLT%" is not a link and "%CLTOLD%" already exists - both left untouched; move one away and re-run
  set /a WARNED+=1
  goto :eof
)
ren "%CLT%" "%OLDNM%"
if errorlevel 1 (
  echo WARN: cannot move "%CLT%" to "%CLTOLD%" - left untouched
  set /a WARNED+=1
  goto :eof
)
mklink /J "%CLT%" "%RULES_DST%" >nul
if errorlevel 1 (
  echo ERROR: cannot create the link "%CLT%" - the old folder is safe at "%CLTOLD%" >&2
  set /a FAILED+=1
  goto :eof
)
echo link   : created "%CLT%" -^> "%RULES_DST%"
echo NOTE   : the previous "%CLT%" folder was moved to "%CLTOLD%" - review it, then remove it by hand when unwanted
set /a WARNED+=1
goto :eof

:link_target
rem best-effort read of a junction/symlink target into OLD (left empty if undetectable)
set "OLD="
for /f "tokens=1,* delims=[" %%a in ('dir /al "%CLT%" 2^>nul ^| findstr /i /c:"^<"') do set "OLD=%%b"
if defined OLD set "OLD=!OLD:]=!"
goto :eof

:usage
echo install.bat - install this repo's rules and skills into the agent folder ^(prefix from rulesync.cfg^)
echo.
echo   --dry-run    print what would be copied, write nothing
echo   -h, --help   this help
echo.
echo Prefix and the cline rules link come from rulesync.cfg; the folders are fixed:
echo   repo rules\ and skills\  install into  %USERPROFILE%\.agents\rules and \skills
echo Never deletes. See scripts\README.md.
exit /b %URC%


