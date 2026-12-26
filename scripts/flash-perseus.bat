@echo off
setlocal EnableExtensions
title MIX 3 (perseus) postmarketOS installer
cd /d "%~dp0"

set "IMG_DIR=%~1"
set "FASTBOOT="

echo ==================================================
echo  MIX 3 / perseus postmarketOS flashing script
echo ==================================================
echo.

rem ---------- locate images ----------
if not "%IMG_DIR%"=="" goto :have_image_dir
if exist "boot.img" if exist "xiaomi-perseus.img" set "IMG_DIR=%CD%" & goto :have_image_dir
if exist "out\boot.img" if exist "out\xiaomi-perseus.img" set "IMG_DIR=%CD%\out" & goto :have_image_dir
for /r "%CD%" %%F in (boot.img) do call :try_dir "%%~dpF"

:have_image_dir
if "%IMG_DIR%"=="" goto :ask_image_dir
goto :check_images

:try_dir
if not "%IMG_DIR%"=="" goto :eof
if exist "%~1xiaomi-perseus.img" set "IMG_DIR=%~1"
goto :eof

:ask_image_dir
echo ERROR: boot.img and xiaomi-perseus.img were not found.
echo Extract the artifact zip first, then either put this .bat next to the images,
echo or pass the folder as the first argument:
echo    flash-perseus.bat C:\mix3-pmos
echo.
set /p "IMG_DIR=Image folder path: "
if "%IMG_DIR%"=="" echo Nothing to do. & exit /b 2

:check_images
set "BOOT=%IMG_DIR%\boot.img"
set "ROOTFS=%IMG_DIR%\xiaomi-perseus.img"
if not exist "%BOOT%" goto :missing_images
if not exist "%ROOTFS%" goto :missing_images
echo Images folder : %IMG_DIR%
echo boot.img      : %BOOT%
echo rootfs image  : %ROOTFS%
echo.
goto :find_fastboot

:missing_images
echo ERROR: missing file in "%IMG_DIR%"
echo Need both boot.img and xiaomi-perseus.img in the same folder.
exit /b 2

rem ---------- locate fastboot ----------
:find_fastboot
where fastboot.exe >nul 2>&1
if not errorlevel 1 set "FASTBOOT=fastboot.exe" & goto :fastboot_ready
if exist "%CD%\platform-tools\fastboot.exe" set "FASTBOOT=%CD%\platform-tools\fastboot.exe" & goto :fastboot_ready
if exist "C:\platform-tools\fastboot.exe" set "FASTBOOT=C:\platform-tools\fastboot.exe" & goto :fastboot_ready
if exist "%LOCALAPPDATA%\Android\Sdk\platform-tools\fastboot.exe" set "FASTBOOT=%LOCALAPPDATA%\Android\Sdk\platform-tools\fastboot.exe" & goto :fastboot_ready
echo ERROR: fastboot.exe not found.
echo Install Android Platform-Tools and add it to PATH, or put this script next to it.
exit /b 2

:fastboot_ready
echo Using fastboot : %FASTBOOT%
"%FASTBOOT%" --version
echo.

rem ---------- wait for device ----------
echo Put the phone into fastboot mode now (power off, hold Volume Down + Power).
echo Waiting for device ...
set /a WAIT=0

:wait_loop
set "DEVLINE="
for /f "usebackq delims=" %%L in (`"%FASTBOOT%" devices 2^>nul`) do set "DEVLINE=%%L"
if not "%DEVLINE%"=="" goto :device_found
set /a WAIT+=2
if %WAIT% GEQ 180 goto :no_device
timeout /t 2 /nobreak >nul
goto :wait_loop

:no_device
echo.
echo ERROR: no fastboot device after 180 seconds.
echo Check the USB cable, use a USB 2.0 port, and confirm the phone shows the fastboot screen.
exit /b 2

:device_found
echo Device found: %DEVLINE%
echo.

rem ---------- verify target device ----------
set "PRODOK="
for /f "usebackq delims=" %%L in (`"%FASTBOOT%" getvar product 2^>^&1`) do echo %%L | findstr /i /c:"perseus" >nul && set "PRODOK=1"
if not defined PRODOK goto :wrong_device

set "UNLOCKOK="
for /f "usebackq delims=" %%L in (`"%FASTBOOT%" oem device-info 2^>^&1`) do echo %%L | findstr /i /c:"unlocked: true" >nul && set "UNLOCKOK=1"
if not defined UNLOCKOK goto :not_unlocked
echo Target verified: perseus, bootloader unlocked.
echo.
goto :warn_and_temp

:wrong_device
echo ERROR: this device is not a Xiaomi MIX 3 (perseus). Nothing was flashed.
exit /b 2

:not_unlocked
echo ERROR: bootloader is not confirmed as unlocked. Nothing was flashed.
echo Run: "%FASTBOOT%" oem device-info
exit /b 2

rem ---------- warning + optional temp boot ----------
:warn_and_temp
echo WARNING: flashing userdata ERASES all Android data on this phone.
echo Keep your stock boot.img and dtbo.img so you can roll back.
echo.
set /p "ANS=Boot the image temporarily first for a preflight check? [Y/n]: "
if /i "%ANS%"=="n" goto :confirm_flash
echo.
echo Booting %BOOT% from memory (no partition is written) ...
"%FASTBOOT%" boot "%BOOT%"
if errorlevel 1 goto :temp_boot_failed
echo.
echo The phone should now be running postmarketOS.
echo Check USB networking and SSH: phone 172.16.42.1, user 'user'.
echo Run inside the phone: cat /sys/kernel/security/lsm   (must contain landlock)
echo.
set /p "ANS=Did the temporary boot and checks pass? [y/N]: "
if /i not "%ANS%"=="y" goto :abort_clean
echo.
echo Phone is now in postmarketOS, not fastboot.
echo Power it off, then hold Volume Down + Power to return to fastboot.
pause
echo Waiting for fastboot again ...
set /a WAIT=0
goto :recheck

:recheck
set "DEVLINE="
for /f "usebackq delims=" %%L in (`"%FASTBOOT%" devices 2^>nul`) do set "DEVLINE=%%L"
if not "%DEVLINE%"=="" goto :confirm_flash
set /a WAIT+=2
if %WAIT% GEQ 300 goto :no_device
timeout /t 2 /nobreak >nul
goto :recheck

:temp_boot_failed
echo.
echo ERROR: temporary boot failed. Nothing was written to any partition.
exit /b 1

:abort_clean
echo.
echo Stopped. No partition was flashed.
exit /b 0

rem ---------- final confirmation ----------
:confirm_flash
echo.
echo About to run:
echo    fastboot erase dtbo
echo    fastboot flash boot boot.img
echo    fastboot -S 64M flash userdata xiaomi-perseus.img
echo    fastboot reboot
echo.
set /p "CONFIRM=Type FLASH PERSEUS to continue: "
if not "%CONFIRM%"=="FLASH PERSEUS" goto :cancelled

echo.
echo Erasing dtbo ...
"%FASTBOOT%" erase dtbo
if errorlevel 1 goto :flash_failed
echo Flashing boot ...
"%FASTBOOT%" flash boot "%BOOT%"
if errorlevel 1 goto :flash_failed
echo Flashing rootfs (this takes a few minutes) ...
"%FASTBOOT%" -S 64M flash userdata "%ROOTFS%"
if errorlevel 1 goto :flash_failed
echo Rebooting ...
"%FASTBOOT%" reboot
if errorlevel 1 goto :flash_failed
echo.
echo Done. After it boots, connect with:
echo    ssh -i ^<your-key^> user@172.16.42.1
pause
exit /b 0

:cancelled
echo Cancelled. Nothing was flashed.
exit /b 0

:flash_failed
echo.
echo ERROR: a fastboot command failed. Stop and check the phone state.
echo To roll back, flash your stock boot.img and dtbo.img with:
echo    "%FASTBOOT%" flash boot ^<stock boot.img^>
echo    "%FASTBOOT%" flash dtbo ^<stock dtbo.img^>
exit /b 1

