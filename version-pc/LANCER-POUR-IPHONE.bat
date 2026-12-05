@echo off
chcp 65001 >nul
cd /d "%~dp0"

rem ===========================================================
rem  Comme LANCER.bat, mais le tableau de bord devient joignable
rem  depuis les autres appareils du reseau : c'est ce qu'il faut
rem  pour que l'app iPhone parle a ce PC, sans louer de serveur.
rem
rem  A n'utiliser que sur un reseau de confiance (chez toi).
rem  Sur le Wi-Fi d'un hotel ou d'un cafe, utilise LANCER.bat.
rem  Le compte MetaTrader, lui, ne se change que depuis ce PC.
rem ===========================================================

echo.
echo   Mode iPhone : le tableau de bord sera joignable par les
echo   appareils de ton reseau. A faire chez toi, pas sur un Wi-Fi public.
echo   L'adresse a mettre dans l'app s'affichera juste en dessous.
set BG_RESEAU=1
call "%~dp0LANCER.bat"
