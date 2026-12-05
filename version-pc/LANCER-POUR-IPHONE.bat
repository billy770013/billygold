@echo off
chcp 65001 >nul
title BillyGold - accessible depuis l'iPhone
cd /d "%~dp0"

rem ===========================================================
rem  Comme LANCER.bat, mais le tableau de bord devient joignable
rem  depuis les autres appareils du reseau : c'est ce qu'il faut
rem  pour que l'app iPhone parle a ce PC, sans louer de serveur.
rem
rem  A n'utiliser que sur un reseau de confiance (chez toi).
rem  La page ne demande aucun mot de passe : sur le Wi-Fi d'un
rem  hotel ou d'un cafe, utilise LANCER.bat a la place.
rem ===========================================================

echo.
echo   ====================================================
echo              B I L L Y G O L D   -   iPhone
echo   ====================================================
echo.
echo   Le tableau de bord sera joignable par les appareils
echo   de ton reseau. A faire chez toi, pas sur un Wi-Fi public.
echo.

where python >nul 2>&1
if errorlevel 1 (
  echo   Python n'est pas installe, ou pas dans le PATH.
  echo   https://www.python.org/downloads/  ^(coche "Add python.exe to PATH"^)
  echo.
  pause
  exit /b 1
)

python -m pip install --quiet requests MetaTrader5 tzdata 2>nul
set BG_RESEAU=1

echo   Recopie l'adresse affichee ci-dessous dans le fichier
echo   version-ios\App\Secret.swift de l'app iPhone.
echo.

python lanceur.py
pause
