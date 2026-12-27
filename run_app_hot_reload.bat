@echo off
setlocal
set "JAVA_HOME=%LOCALAPPDATA%\dev_tools\jdk17"
set "ANDROID_HOME=%LOCALAPPDATA%\Android\Sdk"
set "ANDROID_SDK_ROOT=%LOCALAPPDATA%\Android\Sdk"
set "PATH=%JAVA_HOME%\bin;%LOCALAPPDATA%\dev_tools\flutter\bin;%ANDROID_HOME%\platform-tools;%PATH%"

cd /d "%~dp0"
echo Checking connected Android devices...
flutter devices
echo.
echo Launching Album cap doi on emulator-5554 (Hot Reload: press r, Restart: R, Quit: q)...
flutter run -d emulator-5554
pause
