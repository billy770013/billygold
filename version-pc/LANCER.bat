@echo off
chcp 65001 >nul
title BillyGold
cd /d "%~dp0"

rem ===========================================================
rem  Demarre BillyGold. Double-clique, c'est tout.
rem
rem  Rien n'est fabrique : aucun fichier .exe n'est cree, donc
rem  aucun antivirus ne s'en melera. Tu peux lire tout ce que
rem  ce fichier fait : il est juste en dessous.
rem ===========================================================

echo.
echo   ====================================================
echo                   B I L L Y G O L D
echo   ====================================================
echo.

rem --- 1. Python est-il la, et est-ce un vrai Python ? ---
rem  Windows contient un faux "python" qui ouvre le Microsoft
rem  Store : on le detecte en lui demandant sa version.
python -c "import sys" >nul 2>&1
if errorlevel 1 goto pas_de_python

rem --- 2. Python 64 bits ? (MetaTrader5 n'existe pas en 32 bits) ---
python -c "import struct,sys; sys.exit(0 if struct.calcsize('P')==8 else 1)" >nul 2>&1
if errorlevel 1 goto python_32

rem --- 3. Ce qu'il faut, seulement si ca manque ---
python -c "import MetaTrader5, tzdata, requests" >nul 2>&1
if not errorlevel 1 goto pret

echo   Premier lancement : installation de ce qu'il manque
echo   (une minute environ, il faut Internet)...
echo.
python -m pip install --disable-pip-version-check --quiet MetaTrader5 tzdata requests
python -c "import MetaTrader5, tzdata, requests" >nul 2>&1
if errorlevel 1 goto echec_pip
echo   OK, c'est installe.
echo.

:pret
echo   Le tableau de bord va s'ouvrir dans ton navigateur.
echo   Garde cette fenetre ouverte : la fermer arrete le robot.
echo.
python lanceur.py
echo.
pause
exit /b 0

:pas_de_python
echo   Python n'est pas installe (ou c'est le raccourci du
echo   Microsoft Store, qui ne suffit pas).
echo.
echo   1. Va sur https://www.python.org/downloads/
echo   2. Clique sur le gros bouton jaune "Download Python"
echo   3. Pendant l'installation, COCHE "Add python.exe to PATH"
echo      (en bas de la premiere fenetre), puis "Install Now"
echo   4. Relance LANCER.bat
echo.
start "" https://www.python.org/downloads/
pause
exit /b 1

:python_32
echo   Ton Python est en 32 bits, et MetaTrader 5 a besoin du 64 bits.
echo   Desinstalle-le, puis installe celui de https://www.python.org/downloads/
echo   (le bouton jaune donne le bon), en cochant "Add python.exe to PATH".
echo.
pause
exit /b 1

:echec_pip
echo.
echo   L'installation n'a pas marche. Le plus souvent :
echo   - pas de connexion Internet : verifie-la et relance ;
echo   - Python trop recent pour MetaTrader5 : installe Python 3.12
echo     depuis https://www.python.org/downloads/ et relance.
echo   Le message d'erreur exact est juste au-dessus.
echo.
pause
exit /b 1
