@echo off
setlocal
set "GODOT_EXE="
if defined GODOT_BIN if exist "%GODOT_BIN%" set "GODOT_EXE=%GODOT_BIN%"
if not defined GODOT_EXE if exist "%~dp0.godot-path" set /p GODOT_EXE=<"%~dp0.godot-path"
if not defined GODOT_EXE for /f "delims=" %%G in ('where godot 2^>nul') do if not defined GODOT_EXE set "GODOT_EXE=%%G"
if not defined GODOT_EXE (
  echo Godot 4.8 not found. Open project.godot in Godot and press F5.
  pause
  exit /b 1
)
if not exist "%~dp0.godot\global_script_class_cache.cfg" (
  "%GODOT_EXE%" --headless --path "%~dp0." --import
  if errorlevel 1 exit /b 1
)
"%GODOT_EXE%" --path "%~dp0." %*
exit /b %ERRORLEVEL%
