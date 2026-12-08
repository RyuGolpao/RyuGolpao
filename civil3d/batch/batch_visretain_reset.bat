@echo off
setlocal EnableExtensions
title VISRETAIN = 0 em lote - Civil 3D

rem ==========================================================================
rem  batch_visretain_reset.bat
rem  Define VISRETAIN = 0 em todos os DWGs de uma pasta e salva.
rem  Com VISRETAIN = 0, o desenho deixa de guardar as alteracoes de layer
rem  das XREFs (cor, liga/desliga, congelada) e passa a seguir o arquivo
rem  referenciado sempre que for recarregado.
rem  Usa o accoreconsole do Civil 3D - nao abre nada na tela.
rem
rem  COMO USAR:
rem    - Feche os DWGs no Civil 3D.
rem    - De dois cliques neste .bat e cole o caminho da pasta,
rem      ou coloque o .bat dentro da pasta e so aperte Enter,
rem      ou arraste a pasta em cima do .bat.
rem
rem  FACA UM BACKUP DA PASTA ANTES DE RODAR.
rem ==========================================================================

rem ----------------------------- CONFIGURACAO -----------------------------
rem Caminho do accoreconsole.exe. Vazio = detecta automaticamente a versao
rem mais nova instalada. Exemplo:
rem set "ACCORE=C:\Program Files\Autodesk\AutoCAD 2024\accoreconsole.exe"
set "ACCORE="

rem Idioma do Civil 3D instalado: en-US ou pt-BR.
rem Deixe vazio se nao souber. Se der erro de idioma, preencha aqui.
set "IDIOMA="
rem ------------------------------------------------------------------------

if "%ACCORE%"=="" for /d %%D in ("C:\Program Files\Autodesk\AutoCAD 20*") do if exist "%%~fD\accoreconsole.exe" set "ACCORE=%%~fD\accoreconsole.exe"
if not exist "%ACCORE%" goto :sem_accore

set "PASTA=%~1"
if "%PASTA%"=="" set /p "PASTA=Cole o caminho da pasta com os DWGs [Enter = pasta deste .bat]: "
if "%PASTA%"=="" set "PASTA=%~dp0"
set "PASTA=%PASTA:"=%"
if "%PASTA:~-1%"=="\" set "PASTA=%PASTA:~0,-1%"
if not exist "%PASTA%\*.dwg" goto :sem_dwg

set "FLAG=%TEMP%\visret_flag.txt"
set "FLAGL=%FLAG:\=/%"
set "SCR=%TEMP%\visret_zero.scr"
set "DETERR=%TEMP%\visret_det_err.txt"
set "DETOK=%TEMP%\visret_det_ok.txt"

rem ---- script executado dentro de cada DWG ----
> "%SCR%" echo (progn (setq vr:a (getvar "VISRETAIN")) (setq vr:s (cond ((= vr:a 0) "JA") ((/= (getvar "WRITESTAT") 1) "SOMENTE_LEITURA") (t (setvar "VISRETAIN" 0) (command "_.QSAVE") (if (= (getvar "DBMOD") 0) "OK" "ERRO_SALVAR")))) (setq vr:f (open "%FLAGL%" "w")) (write-line vr:s vr:f) (close vr:f) (princ))

for /f %%T in ('powershell -NoProfile -Command "Get-Date -Format yyyyMMdd_HHmmss"') do set "STAMP=%%T"
set "LOG=%PASTA%\LOG_VISRETAIN_%STAMP%.txt"

type nul > "%DETERR%"
type nul > "%DETOK%"
set /a TOTAL=0, NOK=0, NJA=0, NRO=0, NERRS=0, NERRA=0

echo.
echo Usando: %ACCORE%
echo Pasta : %PASTA%
echo.

for %%F in ("%PASTA%\*.dwg") do call :proc "%%~fF" "%%~nxF"

rem ---- monta o log ----
> "%LOG%" echo LOG - VISRETAIN = 0 EM LOTE
>> "%LOG%" echo ------------------------------------------------------------
>> "%LOG%" echo Data/hora ........: %date% %time:~0,8%
>> "%LOG%" echo Pasta ............: %PASTA%
>> "%LOG%" echo.
>> "%LOG%" echo RESUMO
>> "%LOG%" echo ------------------------------------------------------------
>> "%LOG%" echo Arquivos DWG na pasta ................: %TOTAL%
>> "%LOG%" echo Alterados para 0 e salvos ............: %NOK%
>> "%LOG%" echo Ja estavam com VISRETAIN = 0 .........: %NJA%
>> "%LOG%" echo Somente leitura / em uso por alguem ..: %NRO%
>> "%LOG%" echo Erro ao salvar .......................: %NERRS%
>> "%LOG%" echo Erro ao abrir o arquivo ..............: %NERRA%
>> "%LOG%" echo.
>> "%LOG%" echo ARQUIVOS COM PROBLEMA
>> "%LOG%" echo ------------------------------------------------------------
type "%DETERR%" >> "%LOG%"
>> "%LOG%" echo.
>> "%LOG%" echo ARQUIVOS OK
>> "%LOG%" echo ------------------------------------------------------------
type "%DETOK%" >> "%LOG%"

del "%SCR%" "%FLAG%" "%DETERR%" "%DETOK%" 2>nul

echo.
echo Concluido. Total: %TOTAL%  OK: %NOK%  Ja estavam: %NJA%  Problemas: %NRO% leitura, %NERRS% salvar, %NERRA% abrir
echo Log: %LOG%
start "" notepad "%LOG%"
pause
exit /b 0

rem ==========================================================================
:proc
set /a TOTAL+=1
echo [%TOTAL%] %~2 ...
if exist "%FLAG%" del "%FLAG%"
if "%IDIOMA%"=="" (
  "%ACCORE%" /i "%~1" /s "%SCR%" /product C3D >nul 2>&1
) else (
  "%ACCORE%" /i "%~1" /s "%SCR%" /product C3D /l %IDIOMA% >nul 2>&1
)
set "ST=ERRO_ABRIR"
if exist "%FLAG%" set /p ST=<"%FLAG%"

rem ifs de uma linha so: nomes como "PRANCHA (1).dwg" quebram blocos ( ... )
if "%ST%"=="OK" set /a NOK+=1
if "%ST%"=="OK" >> "%DETOK%" echo   [OK]               %~2  -  VISRETAIN alterado para 0 e salvo
if "%ST%"=="JA" set /a NJA+=1
if "%ST%"=="JA" >> "%DETOK%" echo   [JA ESTAVA 0]      %~2  -  nada alterado
if "%ST%"=="SOMENTE_LEITURA" set /a NRO+=1
if "%ST%"=="SOMENTE_LEITURA" >> "%DETERR%" echo   [SOMENTE LEITURA]  %~2  -  arquivo aberto por alguem ou marcado como somente leitura
if "%ST%"=="ERRO_SALVAR" set /a NERRS+=1
if "%ST%"=="ERRO_SALVAR" >> "%DETERR%" echo   [ERRO SALVAR]      %~2  -  VISRETAIN mudou mas o arquivo nao foi salvo
if "%ST%"=="ERRO_ABRIR" set /a NERRA+=1
if "%ST%"=="ERRO_ABRIR" >> "%DETERR%" echo   [ERRO ABRIR]       %~2  -  nao abriu no accoreconsole - corrompido, versao mais nova ou erro de idioma
echo     %ST%
exit /b 0

rem ==========================================================================
:sem_accore
echo.
echo Nao encontrei o accoreconsole.exe.
echo Edite a variavel ACCORE no inicio deste .bat com o caminho correto, exemplo:
echo C:\Program Files\Autodesk\AutoCAD 2024\accoreconsole.exe
pause
exit /b 1

:sem_dwg
echo.
echo Nenhum arquivo DWG encontrado em: %PASTA%
pause
exit /b 1
