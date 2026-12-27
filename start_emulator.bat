@echo off
setlocal EnableDelayedExpansion

if not defined ANDROID_HOME (
  if exist "%LOCALAPPDATA%\Android\Sdk" set "ANDROID_HOME=%LOCALAPPDATA%\Android\Sdk"
)
if not defined ANDROID_HOME (
  echo [ERROR] Khong tim thay ANDROID_HOME. Hay cai Android SDK truoc khi khoi chay gia lap.
  exit /b 1
)

set "EMULATOR=%ANDROID_HOME%\emulator\emulator.exe"
if not exist "%EMULATOR%" (
  echo [ERROR] Khong tim thay emulator.exe tai %EMULATOR%.
  exit /b 1
)

set "AVD_NAME=%~1"
if "%AVD_NAME%"=="" (
  for /f "delims=" %%A in ('"%EMULATOR%" -list-avds') do (
    if "!AVD_NAME!"=="" set "AVD_NAME=%%A"
  )
)
if "%AVD_NAME%"=="" (
  echo [ERROR] Khong co AVD nao duoc tao. Hay tao AVD truoc (vd: avdmanager create avd).
  exit /b 1
)

echo Starting Android Emulator (%AVD_NAME%)...
start "" "%EMULATOR%" -avd "%AVD_NAME%" -no-boot-anim -gpu auto -no-audio
exit /b 0
