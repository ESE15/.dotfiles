@echo off
setlocal
for /f "delims=" %%N in ('node -p "process.execPath"') do set "node_runtime=%%N"
if not defined node_runtime exit /b 127
for %%N in ("%node_runtime%") do set "node_dir=%%~dpN"
set "gyp_entry=%node_dir%node_modules\npm\node_modules\node-gyp\bin\node-gyp.js"
if not exist "%gyp_entry%" exit /b 127
"%node_runtime%" "%gyp_entry%" %*
exit /b %ERRORLEVEL%
