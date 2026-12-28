@echo off
setlocal
cd /d "%~dp0"
where py.exe >nul 2>&1
if errorlevel 1 goto python
py -3 -I app.py
goto done
:python
python -I app.py
:done
if errorlevel 1 (
  echo Just Run requires Python 3.10+ with Tcl/Tk and venv.
  echo https://www.python.org/downloads/windows/
  pause
)
