@echo off
setlocal EnableExtensions DisableDelayedExpansion
title Troca de XREF recortado em lote - Civil 3D
rem ==========================================================================
rem  batch_xref_clip_replace.bat
rem  Roda o xref_clip_replace.lsp em todos os DWGs de uma pasta pelo
rem  accoreconsole: troca os blocos antigos recortados (XCLIP) pelo XREF do
rem  TEMPLATE, com o mesmo recorte. Faz backup de cada DWG antes.
rem
rem  COMO USAR:
rem    - Coloque o TEMPLATE.dwg na pasta dos DWGs.
rem    - Configure a lista de blocos (*AX:NOMES*) no xref_clip_replace.lsp.
rem    - De dois cliques (usa a pasta do .bat) ou arraste a pasta em cima dele.
rem ==========================================================================

rem ===================== CONFIGURACAO =====================
rem Caminho do accoreconsole.exe. Vazio = procura sozinho.
rem Ex.: set "ACCORE=C:\Program Files\Autodesk\AutoCAD 2025\accoreconsole.exe"
set "ACCORE="

rem Idioma instalado do Civil 3D (en-US, pt-BR ...)
set "IDIOMA=en-US"

rem Nomes aceitos para o arquivo modelo (usa o primeiro que existir)
set "NOMES_TEMPLATE=TEMPLATE.dwg TEMPLATE_BASE.dwg"
rem ========================================================

rem Pasta de trabalho: a pasta do .bat, ou uma pasta arrastada sobre ele
set "PASTA=%~dp0"
if not "%~1"=="" set "PASTA=%~f1\"
rem LISP ao lado do .bat ou na pasta ..\lisp do repositorio
set "LSP=%~dp0xref_clip_replace.lsp"
if not exist "%LSP%" for %%I in ("%~dp0..\lisp\xref_clip_replace.lsp") do set "LSP=%%~fI"

echo.
echo  Pasta: %PASTA%
echo.

if not exist "%LSP%" (
  echo [ERRO] xref_clip_replace.lsp nao encontrado ao lado do .bat nem em ..\lisp
  goto :fim
)

rem ---- TEMPLATE ----
set "TEMPLATE="
for %%T in (%NOMES_TEMPLATE%) do if not defined TEMPLATE if exist "%PASTA%%%T" set "TEMPLATE=%PASTA%%%T"
if not defined TEMPLATE (
  echo [ERRO] Nenhum template na pasta. Nomes aceitos: %NOMES_TEMPLATE%
  goto :fim
)
echo  Template: %TEMPLATE%

rem ---- accoreconsole: prefere instalacao com Civil 3D ----
if defined ACCORE goto :tem_accore
for /d %%D in ("%ProgramFiles%\Autodesk\AutoCAD 20*") do if exist "%%D\C3D\" if exist "%%D\accoreconsole.exe" set "ACCORE=%%D\accoreconsole.exe"
if defined ACCORE goto :tem_accore
for /d %%D in ("%ProgramFiles%\Autodesk\AutoCAD 20*") do if exist "%%D\accoreconsole.exe" set "ACCORE=%%D\accoreconsole.exe"
:tem_accore
if not exist "%ACCORE%" (
  echo [ERRO] accoreconsole.exe nao encontrado. Preencha ACCORE no topo do .bat.
  goto :fim
)
echo  Console:  %ACCORE%

rem ---- pastas de backup e log ----
set "STAMP="
for /f %%I in ('powershell -NoProfile -Command "Get-Date -Format yyyyMMdd_HHmmss"') do set "STAMP=%%I"
if not defined STAMP set "STAMP=%RANDOM%%RANDOM%"
set "BACKUP=%PASTA%_backup_%STAMP%"
set "LOGDIR=%PASTA%_logs_automacao"
mkdir "%BACKUP%" 2>nul
mkdir "%LOGDIR%" 2>nul
set "LOG=%LOGDIR%\resumo_%STAMP%.txt"
set "SCR=%LOGDIR%\automacao_%STAMP%.scr"
set "LISTA=%LOGDIR%\lista_%STAMP%.txt"

rem ---- caminhos com barra normal para o LISP ----
set "LSP_L=%LSP:\=/%"
set "TEMPLATE_L=%TEMPLATE:\=/%"
set "LOG_L=%LOG:\=/%"

rem ---- script que o accoreconsole roda em cada DWG ----
> "%SCR%" echo (setq ax_sl (getvar "SECURELOAD"))
>>"%SCR%" echo (setvar "SECURELOAD" 0)
>>"%SCR%" echo (load "%LSP_L%")
>>"%SCR%" echo (ax:processar "%TEMPLATE_L%" "%LOG_L%")
>>"%SCR%" echo (if *AX:ALTEROU* (command "_.QSAVE"))
>>"%SCR%" echo (setvar "SECURELOAD" ax_sl)

rem ---- lista os DWGs antes de comecar ----
dir /b /a-d "%PASTA%*.dwg" > "%LISTA%" 2>nul

echo.
echo  Backup em: %BACKUP%
echo.
echo  Processando:
set /a TOTAL=0
for /f "usebackq delims=" %%F in ("%LISTA%") do call :processa "%PASTA%%%F"

echo.
echo  %TOTAL% arquivo(s) processado(s).
echo.
echo  ===================== RESUMO =====================
if exist "%LOG%" (type "%LOG%") else echo  Nenhum log gerado. Veja os .log em %LOGDIR%
echo  ==================================================
goto :fim


:processa
set "NOMEARQ=%~nx1"
if /i not "%~x1"==".dwg" goto :eof
for %%T in (%NOMES_TEMPLATE%) do if /i "%NOMEARQ%"=="%%T" goto :eof
copy /y "%~1" "%BACKUP%\" >nul
echo   - %NOMEARQ%
"%ACCORE%" /i "%~1" /s "%SCR%" /product C3D /l %IDIOMA% > "%LOGDIR%\%~n1.log" 2>&1
set /a TOTAL+=1
goto :eof


:fim
echo.
pause
endlocal
