@echo off
setlocal DisableDelayedExpansion

set "root=%~dp0"
set "venv=%root%.biofigure-gallery-venv"
set "venvPython=%venv%\Scripts\python.exe"
set "requirements=%root%biofigure\requirements.txt"
set "PYTHONUTF8=1"

if not exist "%venvPython%" (
    py -3 -c "import sys; sys.exit(sys.version_info < (3, 10))" >nul 2>&1
    if not errorlevel 1 (
        py -3 -m venv "%venv%" || goto failed
    ) else (
        python -c "import sys; sys.exit(sys.version_info < (3, 10))" >nul 2>&1 || goto need_python
        python -m venv "%venv%" || goto failed
    )
)

fc /b "%requirements%" "%venv%\gallery-requirements.txt" >nul 2>&1
if errorlevel 1 (
    "%venvPython%" -m pip --disable-pip-version-check --no-input install -r "%requirements%" || goto failed
    copy /y "%requirements%" "%venv%\gallery-requirements.txt" >nul || goto failed
)

set "PATH=%venv%\Scripts;%PATH%"
"%venvPython%" "%root%biofigure\bin\biofigure" gallery-web --open %*
if errorlevel 1 goto failed
exit /b 0

:need_python
echo BioFigure requires Python 3.10 or newer from https://www.python.org/downloads/windows/
echo Enable the Python launcher or add Python to PATH, then reopen this file.
goto failed

:failed
echo BioFigure could not start. See the message above.
pause
exit /b 1
