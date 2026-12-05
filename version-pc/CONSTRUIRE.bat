@echo off
chcp 65001 >nul
title BillyGold - construire BillyGold.exe
cd /d "%~dp0"

rem ===========================================================
rem  Construit BillyGold.exe a partir des sources, sur TA machine.
rem
rem  Pourquoi un .bat et pas un .exe deja pret sur GitHub :
rem  un .exe telecharge, personne ne peut savoir ce qu'il contient,
rem  et les antivirus s'en mefient a juste titre. Ici tu lis tout
rem  (ce fichier, lanceur.py, robot\), tu modifies ce que tu veux,
rem  et tu fabriques ton propre exe.
rem
rem  Ce script ne fait que ca. Il ne touche a rien d'autre sur ton PC.
rem ===========================================================

echo.
echo   ========================================================
echo                    B I L L Y G O L D
echo             construction de BillyGold.exe
echo   ========================================================
echo.

echo   [1/3] Python...
where python >nul 2>&1
if errorlevel 1 (
  echo.
  echo   Python n'est pas installe, ou pas dans le PATH.
  echo   Telecharge-le ici : https://www.python.org/downloads/
  echo   IMPORTANT : coche "Add python.exe to PATH" pendant l'installation.
  echo.
  pause
  exit /b 1
)
for /f "tokens=2" %%v in ('python --version 2^>^&1') do echo         Python %%v trouve.

echo.
echo   [2/3] Dependances ^(requests, MetaTrader5, pyinstaller^)...
python -m pip install --quiet --upgrade pip
rem tzdata : Windows n'a pas la base des fuseaux horaires d'IANA, et
rem serveur.py en a besoin (zoneinfo). Sans elle, l'exe se construit mais
rem s'arrete au demarrage. Vu a l'essai du 05/12.
python -m pip install --quiet requests MetaTrader5 pyinstaller tzdata pyjwt cryptography
if errorlevel 1 (
  echo         Echec de l'installation. Le message est juste au-dessus.
  pause
  exit /b 1
)
echo         OK.

echo.
echo   [3/3] Construction ^(1 a 3 minutes, c'est normal^)...
if not exist ".build" mkdir ".build"
python -m PyInstaller --onefile --name BillyGold --console --noconfirm ^
  --distpath . --workpath ".build\travail" --specpath ".build" ^
  --hidden-import MetaTrader5 --hidden-import requests ^
  --collect-submodules http --collect-submodules urllib --collect-submodules email ^
  --hidden-import datetime --hidden-import math --hidden-import subprocess --hidden-import traceback ^
  --hidden-import itertools --hidden-import ipaddress --hidden-import runpy ^
  --hidden-import zoneinfo --hidden-import jwt --hidden-import cryptography ^
  --hidden-import csv --hidden-import statistics --hidden-import secrets ^
  --hidden-import hmac --hidden-import zipfile --hidden-import gzip ^
  --hidden-import multiprocessing --hidden-import concurrent.futures ^
  --collect-data tzdata ^
  lanceur.py > ".build\construction.log" 2>&1

if not exist "BillyGold.exe" (
  echo.
  echo         L'exe n'a pas ete produit.
  echo         Le detail est dans .build\construction.log
  echo.
  pause
  exit /b 1
)

echo.
echo   ========================================================
echo     TERMINE : BillyGold.exe est dans ce dossier.
echo   ========================================================
echo.
echo   Avant de le lancer :
echo     - lis AVERTISSEMENT.md
echo     - lis INSTALLATION.md : backtest, puis papier, puis demo
echo.
echo   L'exe sert le tableau de bord sur http://127.0.0.1:8772
echo   Rien ne sort de ta machine.
echo.
pause
