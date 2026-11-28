@echo off
powershell.exe -NoProfile -ExecutionPolicy Bypass -STA -File "%~dp0src\LetMeInForever.ps1"
if errorlevel 1 (
    echo.
    echo Let Me In Forever could not start. Please copy the error above.
    pause
)
