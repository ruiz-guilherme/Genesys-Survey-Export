@echo off
chcp 65001 >nul
setlocal enabledelayedexpansion

REM Obter o diretório do script
set "scriptDir=%~dp0"

REM Verificar e ajustar política de execução se necessário
powershell -NoProfile -ExecutionPolicy Bypass -Command "Set-ExecutionPolicy -ExecutionPolicy RemoteSigned -Scope CurrentUser -Force" >nul 2>&1

REM Executar o script de menu PowerShell
powershell -NoProfile -ExecutionPolicy Bypass -File "%scriptDir%Menu.ps1"

REM Manter a janela aberta para ver mensagens
pause