@echo off
setlocal EnableExtensions
title XREF do template em lote - Civil 3D
REM ==========================================================================
REM  Anexa um DWG TEMPLATE (ex.: ortofotos + base do projeto) como XREF em
REM  todos os DWGs de uma pasta e define o sistema de coordenadas do desenho.
REM  Roda o xref_template_attach.lsp pelo accoreconsole (nao abre nada na tela).
REM
REM  COMO USAR:
REM    1. Preencha TPL (caminho do template) e CS (codigo do sistema) abaixo.
REM       Se TPL ficar vazio, o .bat pergunta na hora.
REM    2. De dois cliques e cole o caminho da pasta com os DWGs,
REM       ou arraste a pasta em cima do .bat,
REM       ou crie uma subpasta "dwg" ao lado do .bat e so aperte Enter.
REM
REM  O proprio template, se estiver na mesma pasta, e pulado.
REM  FACA BACKUP DA PASTA ANTES DE RODAR.
REM ==========================================================================

REM ----------------------------- CONFIGURACAO -----------------------------
REM DWG que sera anexado como XREF. Exemplo:
REM set "TPL=C:\CAD\projeto\TEMPLATE.dwg"
set "TPL="

REM Codigo do sistema de coordenadas da biblioteca do Map/Civil 3D.
REM Vazio = nao mexe no sistema. Exemplo (SIRGAS 2000 / UTM 23S): SA-SIR-23S
set "CS="

REM Caminho do accoreconsole.exe. Vazio = detecta a versao mais nova instalada.
set "ACC="
REM ------------------------------------------------------------------------

set "BASE=%~dp0"

if "%ACC%"=="" for /d %%D in ("C:\Program Files\Autodesk\AutoCAD 20*") do if exist "%%~fD\accoreconsole.exe" set "ACC=%%~fD\accoreconsole.exe"
if not exist "%ACC%" goto :sem_accore

REM --- procura o LISP ao lado do .bat ou na pasta ..\lisp do repositorio ---
set "LSP=%BASE%xref_template_attach.lsp"
if not exist "%LSP%" for %%I in ("%BASE%..\lisp\xref_template_attach.lsp") do set "LSP=%%~fI"
if not exist "%LSP%" goto :sem_lsp
set "LSPF=%LSP:\=/%"

REM --- template ---
if "%TPL%"=="" set /p "TPL=Cole o caminho do DWG template: "
set "TPL=%TPL:"=%"
if not exist "%TPL%" goto :sem_tpl
for %%I in ("%TPL%") do set "TPL=%%~fI" & set "XNAME=%%~nI"
set "TPLF=%TPL:\=/%"

REM --- pasta dos DWGs ---
set "PASTA=%~1"
if "%PASTA%"=="" set /p "PASTA=Cole o caminho da pasta com os DWGs [Enter = subpasta dwg]: "
if "%PASTA%"=="" set "PASTA=%BASE%dwg"
set "PASTA=%PASTA:"=%"
if "%PASTA:~-1%"=="\" set "PASTA=%PASTA:~0,-1%"
if not exist "%PASTA%\*.dwg" goto :sem_dwg

for /f %%T in ('powershell -NoProfile -Command "Get-Date -Format yyyyMMdd_HHmmss"') do set "STAMP=%%T"
set "LOG=%PASTA%\LOG_XREF_TEMPLATE_%STAMP%.txt"
set "SCR=%TEMP%\xref_template_attach_auto.scr"

REM --- argumento do sistema de coordenadas: "CODIGO" ou nil ---
if "%CS%"=="" (set "CSARG=nil") else (set "CSARG="%CS%"")

> "%SCR%"  echo (setvar "SECURELOAD" 0)
>> "%SCR%" echo (load "%LSPF%")
>> "%SCR%" echo (anexar-template "%TPLF%" "%XNAME%" %CSARG%)
>> "%SCR%" echo (setvar "SECURELOAD" 1)
>> "%SCR%" echo _.QSAVE

> "%LOG%" echo Inicio %date% %time%
>> "%LOG%" echo Pasta   : %PASTA%
>> "%LOG%" echo Template: %TPL%
>> "%LOG%" echo Sistema : %CSARG%

echo.
echo Usando : %ACC%
echo Pasta  : %PASTA%
echo XREF   : %XNAME%
echo Sistema: %CSARG%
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
REM nao anexa o template nele mesmo (referencia circular)
if /i "%~1"=="%TPL%" goto :proc_pula
set /a N+=1
echo [%N%] Processando %~2 ...
>> "%LOG%" echo ===== %~2 =====
"%ACC%" /i "%~1" /s "%SCR%" /product C3D >> "%LOG%" 2>&1
exit /b 0

:proc_pula
echo     pulando %~2 - e o proprio template
>> "%LOG%" echo ===== %~2 ===== pulado: e o proprio template
exit /b 0

REM ==========================================================================
:sem_accore
echo.
echo Nao encontrei o accoreconsole.exe.
echo Edite a variavel ACC no inicio deste .bat com o caminho correto.
goto :fim

:sem_lsp
echo.
echo Nao encontrei o xref_template_attach.lsp ao lado do .bat nem em ..\lisp
goto :fim

:sem_tpl
echo.
echo Template nao encontrado: %TPL%
goto :fim

:sem_dwg
echo.
echo Nenhum arquivo DWG encontrado em: %PASTA%
goto :fim

:fim
echo.
if defined LOG if exist "%LOG%" echo Log em: %LOG%
pause
