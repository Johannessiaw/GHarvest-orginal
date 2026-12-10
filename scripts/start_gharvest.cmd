@echo off
setlocal
cd /d "%~dp0.."

echo Starting GHarvest Flutter web app...

where flutter >nul 2>nul
if errorlevel 1 (
  echo Flutter was not found. Install the Flutter SDK and add flutter\bin to PATH.
  exit /b 1
)

if exist "backend\.env" (
  where py >nul 2>nul
  if errorlevel 1 (
    echo Python launcher ^(py^) was not found. Starting the app without the optional backend.
  ) else (
    start "GHarvest Backend" /D "%CD%\backend" cmd /k "py -m uvicorn main:app --reload --host 127.0.0.1 --port 8000"
    echo Backend: http://127.0.0.1:8000
  )
) else (
  echo backend\.env was not found. Starting in standalone mode; backend AI and payments are unavailable.
)

start "GHarvest Flutter" /D "%CD%" cmd /k "flutter run -d web-server --web-port 3000"

echo Flutter: http://localhost:3000
endlocal
