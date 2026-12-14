@echo off
if "%~1"=="husky" if "%~2"=="" if exist node_modules\husky\bin.js goto local_husky
pnpm dlx %*
exit /b %ERRORLEVEL%

:local_husky
node node_modules\husky\bin.js
exit /b %ERRORLEVEL%
