@echo off
setlocal
set "ANDROID_HOME=%LOCALAPPDATA%\Android\Sdk"
set "ANDROID_SDK_ROOT=%LOCALAPPDATA%\Android\Sdk"
echo Starting Android Emulator (medium_phone)...
start "" "%ANDROID_HOME%\emulator\emulator.exe" -avd medium_phone -no-boot-anim -gpu auto -no-audio
