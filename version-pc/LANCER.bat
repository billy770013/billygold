@echo off
chcp 65001 >nul
title BillyGold
cd /d "%~dp0"

rem ===========================================================
rem  Demarre BillyGold tout de suite.
rem
rem  C'est la facon la plus simple : rien n'est fabrique, rien
rem  n'est installe a part les dependances Python. Aucun fichier
rem  .exe n'est cree, donc aucun antivirus ne s'en melera.
rem
rem  Tu veux une vraie icone a double-cliquer ? Lance
rem  CONSTRUIRE.bat une fois, il fabriquera BillyGold.exe.
rem ===========================================================

echo.
echo   ====================================================
echo                   B I L L Y G O L D
echo   ====================================================
echo.

where python >nul 2>&1
if errorlevel 1 (
  echo   Python n'est pas installe, ou pas dans le PATH.
  echo   Telecharge-le ici : https://www.python.org/downloads/
  echo   IMPORTANT : coche "Add python.exe to PATH" a l'installation.
  echo.
  pause
  exit /b 1
)

echo   Verification des dependances...
python -m pip install --quiet requests MetaTrader5 tzdata 2>nul
echo   OK.
echo.
echo   Le tableau de bord va s'ouvrir dans ton navigateur.
echo   Ferme cette fenetre pour tout arreter.
echo.

python lanceur.py
pause
