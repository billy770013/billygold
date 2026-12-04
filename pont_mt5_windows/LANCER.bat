@echo off
title BillyGold - pont MT5 (DEMO)
cd /d "%~dp0"
echo Installation des modules (une seule fois)...
py -m pip install --quiet MetaTrader5 requests
py mt5_pont.py
pause
