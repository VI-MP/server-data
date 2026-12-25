@echo off
rem Puts every synctest bot in a server: open this file, or  bots.cmd <ip>:<port>
rem Without an address, the server on this PC (127.0.0.1:7788). Only on a server of your own. Ctrl+C takes them out.
rem vimp-bot.exe comes in VI:MP's Windows zip and installer; set VIMP_BOT to use one from somewhere else.
setlocal enabledelayedexpansion
set "SERVER=%~1"
if not defined SERVER set "SERVER=127.0.0.1:7788"
set "BOT=%VIMP_BOT%"
for %%D in ("%~dp0..\..\.." "%~dp0..\.." "%~dp0.") do if not defined BOT if exist "%%~D\vimp-bot.exe" set "BOT=%%~D\vimp-bot.exe"
if not defined BOT (
    echo vimp-bot.exe is not here. It comes in VI:MP's Windows zip, in the folder that has vimp.exe:
    echo put this server's folder in it, or copy vimp-bot.exe beside resources.
    pause
    exit /b 1
)
set "LANES="
for /f "delims=" %%L in ('^""%BOT%" --list-lanes^"') do set "LANES=!LANES!,%%L"
"%BOT%" --server %SERVER% --synctest --lanes %LANES:~1%
if errorlevel 1 pause
