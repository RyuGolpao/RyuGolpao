@echo off
setlocal EnableExtensions
title SAD69 para SIRGAS 2000 em lote - Civil 3D
REM ==========================================================================
REM  Conversao em lote SAD69 -> SIRGAS 2000 (mesma zona UTM)
REM  Roda o datum_sad69_to_sirgas2000.lsp em todos os DWGs de uma pasta pelo
REM  accoreconsole (nao abre nada na tela) e salva cada arquivo.
REM
REM  COMO USAR:
REM    1. Preencha DX e DY abaixo com o deslocamento do ProGriD (IBGE).
REM    2. De dois cliques e cole o caminho da pasta com os DWGs,
REM       ou arraste a pasta em cima do .bat,
REM       ou crie uma subpasta "dwg" ao lado do .bat e so aperte Enter.
REM
REM  RODE EM COPIAS DOS DWG. FACA BACKUP ANTES.
REM ==========================================================================

REM ----------------------------- CONFIGURACAO -----------------------------
REM Deslocamento em metros (SIRGAS - SAD69), calculado no ProGriD do IBGE.
set "DX=0.0"
set "DY=0.0"

REM Caminho do accoreconsole.exe. Vazio = detecta a versao mais nova instalada.
REM Exemplo: set "ACC=C:\Program Files\Autodesk\AutoCAD 2024\accoreconsole.exe"
set "ACC="
REM ------------------------------------------------------------------------

set "BASE=%~dp0"

if "%DX%"=="0.0" if "%DY%"=="0.0" goto :sem_deslocamento

if "%ACC%"=="" for /d %%D in ("C:\Program Files\Autodesk\AutoCAD 20*") do if exist "%%~fD\accoreconsole.exe" set "ACC=%%~fD\accoreconsole.exe"
if not exist "%ACC%" goto :sem_accore

REM --- procura o LISP ao lado do .bat ou na pasta ..\lisp do repositorio ---
set "LSP=%BASE%datum_sad69_to_sirgas2000.lsp"
if not exist "%LSP%" for %%I in ("%BASE%..\lisp\datum_sad69_to_sirgas2000.lsp") do set "LSP=%%~fI"
if not exist "%LSP%" goto :sem_lsp
set "LSPF=%LSP:\=/%"

REM --- pasta dos DWGs ---
set "PASTA=%~1"
if "%PASTA%"=="" set /p "PASTA=Cole o caminho da pasta com os DWGs [Enter = subpasta dwg]: "
if "%PASTA%"=="" set "PASTA=%BASE%dwg"
set "PASTA=%PASTA:"=%"
if "%PASTA:~-1%"=="\" set "PASTA=%PASTA:~0,-1%"
if not exist "%PASTA%\*.dwg" goto :sem_dwg

for /f %%T in ('powershell -NoProfile -Command "Get-Date -Format yyyyMMdd_HHmmss"') do set "STAMP=%%T"
set "LOG=%PASTA%\LOG_SAD69_SIRGAS_%STAMP%.txt"
set "SCR=%TEMP%\sad69_to_sirgas2000_auto.scr"

REM --- monta o script com o caminho certo do LISP ---
> "%SCR%"  echo (setvar "SECURELOAD" 0)
>> "%SCR%" echo (load "%LSPF%")
>> "%SCR%" echo (sad2sirgas %DX% %DY%)
>> "%SCR%" echo (setvar "SECURELOAD" 1)
>> "%SCR%" echo _.QSAVE

> "%LOG%" echo Inicio %date% %time%
>> "%LOG%" echo Pasta: %PASTA%
>> "%LOG%" echo dE=%DX%  dN=%DY%

echo.
echo Usando: %ACC%
echo Pasta : %PASTA%
echo dE=%DX%  dN=%DY%
echo.

set /a N=0
for %%F in ("%PASTA%\*.dwg") do call :proc "%%~fF" "%%~nxF"

echo.
echo %N% arquivo(s) processado(s).
>> "%LOG%" echo %N% arquivo(s) processado(s).
del "%SCR%" 2>nul
goto :fim

REM ==========================================================================
:proc
set /a N+=1
echo [%N%] Convertendo %~2 ...
>> "%LOG%" echo ===== %~2 =====
"%ACC%" /i "%~1" /s "%SCR%" >> "%LOG%" 2>&1
exit /b 0

REM ==========================================================================
:sem_deslocamento
echo.
echo DX e DY estao zerados. Edite o inicio deste .bat com o deslocamento
echo calculado no ProGriD do IBGE (em metros, SIRGAS - SAD69).
goto :fim

:sem_accore
echo.
echo Nao encontrei o accoreconsole.exe.
echo Edite a variavel ACC no inicio deste .bat com o caminho correto.
goto :fim

:sem_lsp
echo.
echo Nao encontrei o datum_sad69_to_sirgas2000.lsp ao lado do .bat nem em ..\lisp
goto :fim

:sem_dwg
echo.
echo Nenhum arquivo DWG encontrado em: %PASTA%
goto :fim

:fim
echo.
if defined LOG if exist "%LOG%" echo Log em: %LOG%
pause
