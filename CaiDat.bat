@echo off
chcp 65001 >nul
cd /d "%~dp0"
title Cai dat tool Phim Huyen (ban .exe)
echo ================================================
echo    CAI DAT TOOL PHIM HUYEN (chi can chay 1 lan)
echo ================================================
echo.
where ffmpeg >nul 2>nul
if errorlevel 1 (
  if not exist "%LOCALAPPDATA%\Microsoft\WinGet\Packages\Gyan.FFmpeg*" (
    echo [1/2] Dang cai ffmpeg...
    winget install -e --id Gyan.FFmpeg --accept-package-agreements --accept-source-agreements
  ) else echo [1/2] ffmpeg: co roi.
) else echo [1/2] ffmpeg: co roi.
echo [2/2] Dang cai plugin vao Roblox Studio...
GiaoDien.exe cai-plugin
echo.
echo ================================================
echo  XONG! Tiep theo:
echo   1. Tat va mo lai Roblox Studio (de nap plugin Phim Huyen).
echo   2. Nhap dup GiaoDien.exe de mo tool.
echo ================================================
pause
