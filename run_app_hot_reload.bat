@echo off
setlocal EnableDelayedExpansion
cd /d "%~dp0"

if not defined ANDROID_HOME (
  if exist "%LOCALAPPDATA%\Android\Sdk" set "ANDROID_HOME=%LOCALAPPDATA%\Android\Sdk"
)
if defined ANDROID_HOME (
  set "ANDROID_SDK_ROOT=%ANDROID_HOME%"
  set "PATH=%ANDROID_HOME%\platform-tools;%PATH%"
)
if not defined JAVA_HOME (
  if exist "%LOCALAPPDATA%\dev_tools\jdk17" set "JAVA_HOME=%LOCALAPPDATA%\dev_tools\jdk17"
)
if defined JAVA_HOME set "PATH=%JAVA_HOME%\bin;%PATH%"
where flutter >nul 2>&1
if errorlevel 1 (
  if exist "%LOCALAPPDATA%\dev_tools\flutter\bin\flutter.bat" (
    set "PATH=%LOCALAPPDATA%\dev_tools\flutter\bin;%PATH%"
  )
)

where flutter >nul 2>&1
if errorlevel 1 (
  echo [ERROR] Khong tim thay Flutter trong PATH. Hay cai Flutter SDK hoac them vao PATH.
  exit /b 1
)

echo Checking connected Android devices...
flutter devices
echo.
echo Launching Album cap doi on default Android target (r: Hot Reload, R: Restart, q: Quit)...
flutter run
exit /b %ERRORLEVEL%
