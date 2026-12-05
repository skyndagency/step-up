@echo off
rem Lance le front React (Vite) : installe les dependances si besoin, puis demarre le serveur.
rem Usage : .\dev  (depuis la racine)   ou   ..\dev  (depuis frontend\)
rem Port 5299 par defaut (5173 peut etre reserve par Windows) ; autre port : set STEPUP_PORT=xxxx
setlocal
if "%STEPUP_PORT%"=="" set STEPUP_PORT=5299
cd /d "%~dp0frontend"
if not exist node_modules\vite (
  echo Installation des dependances du front...
  call npm.cmd install || exit /b 1
)
echo STEP-Up : http://127.0.0.1:%STEPUP_PORT%/
call npm.cmd run dev -- --port %STEPUP_PORT% --host 127.0.0.1
