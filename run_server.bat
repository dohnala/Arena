@echo off
rem Starts the exported dedicated server (export it first with the
rem "Windows Server" preset). Extra options are passed through, e.g.
rem   run_server.bat --port=7777 --max-players=3
rem Stop the server with Ctrl+C or by closing this window.

set SERVER_EXE=%~dp0builds\server\ArenaServer.console.exe
if not exist "%SERVER_EXE%" (
	echo Server build not found: %SERVER_EXE%
	echo Export it in Godot: Project ^> Export... ^> "Windows Server" ^> Export Project.
	pause
	exit /b 1
)

"%SERVER_EXE%" --headless %*
