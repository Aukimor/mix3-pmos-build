@echo off
setlocal EnableExtensions
title MIX 3 (perseus) postmarketOS flasher
cd /d "%~dp0"

set "IMG_DIR="
set "FASTBOOT="
set "BOOT="
set "ROOTFS="
set "RC=0"

cls
call :banner
call :locate_fastboot
if errorlevel 1 goto :quit
call :locate_images
if errorlevel 1 goto :quit

:menu
cls
call :banner
echo  Images   : %IMG_DIR%
echo  Fastboot : %FASTBOOT%
echo.
echo   [1] Flash full image    (erase dtbo + flash boot + flash userdata)
echo   [2] Temporary boot only (no partition is written)
echo   [3] Roll back to stock  (stock boot.img + dtbo.img)
echo   [4] Re-scan images and fastboot
echo   [5] Exit
echo.
set "PICK="
set /p "PICK=Select 1-5 then Enter: "
if "%PICK%"=="1" goto :flash_full
if "%PICK%"=="2" goto :temp_boot
if "%PICK%"=="3" goto :rollback
if "%PICK%"=="4" goto :rescan
if "%PICK%"=="5" goto :quit
echo.
echo  Invalid choice. Try again.
timeout /t 2 /nobreak >nul
goto :menu

:rescan
call :locate_fastboot
call :locate_images
goto :menu

:flash_full
call :need_device
if errorlevel 1 goto :menu
echo.
echo  WARNING: flashing userdata ERASES all Android data.
echo  Keep your stock boot.img and dtbo.img so you can roll back.
echo.
set "ANS="
set /p "ANS=Boot the image once from memory for a preflight check? [Y/n]: "
if /i "%ANS%"=="n" goto :do_flash
echo.
echo  Booting %BOOT% from memory. No partition is written.
"%FASTBOOT%" boot "%BOOT%"
if errorlevel 1 goto :temp_boot_failed
echo.
echo  The phone should now run postmarketOS.
echo  Check USB networking and SSH: phone 172.16.42.1, user 'user'.
echo  Inside the phone run: cat /sys/kernel/security/lsm
echo.
set "ANS="
set /p "ANS=Did the temporary boot pass? [y/N]: "
if /i not "%ANS%"=="y" goto :abort
echo.
echo  Phone is in postmarketOS now, not fastboot.
echo  Power it off, then hold Volume Down + Power to return to fastboot.
pause
call :need_device
if errorlevel 1 goto :menu

:do_flash
echo.
echo  About to run:
echo     fastboot erase dtbo
echo     fastboot flash boot boot.img
echo     fastboot -S 64M flash userdata xiaomi-perseus.img
echo     fastboot reboot
echo.
set "CONFIRM="
set /p "CONFIRM=Type FLASH PERSEUS to continue: "
if not "%CONFIRM%"=="FLASH PERSEUS" goto :abort
echo.
echo  Erasing dtbo ...
"%FASTBOOT%" erase dtbo
if errorlevel 1 goto :flash_failed
echo  Flashing boot ...
"%FASTBOOT%" flash boot "%BOOT%"
if errorlevel 1 goto :flash_failed
echo  Flashing rootfs, this takes a few minutes ...
"%FASTBOOT%" -S 64M flash userdata "%ROOTFS%"
if errorlevel 1 goto :flash_failed
echo  Rebooting ...
"%FASTBOOT%" reboot
if errorlevel 1 goto :flash_failed
echo.
echo  Done. After it boots: ssh -i <your-key> user@172.16.42.1
echo.
pause
goto :menu

:temp_boot
call :need_device
if errorlevel 1 goto :menu
echo.
echo  Booting %BOOT% from memory. No partition is written.
"%FASTBOOT%" boot "%BOOT%"
if errorlevel 1 goto :temp_boot_failed
echo.
echo  The phone should now run postmarketOS.
echo  Phone 172.16.42.1, user 'user'. Check: cat /sys/kernel/security/lsm
echo.
pause
goto :menu

:rollback
echo.
echo  Rolling back needs your stock boot.img and dtbo.img.
set "SB="
set /p "SB=Path to stock boot.img: "
if not exist "%SB%" goto :rollback_missing
set "SD="
set /p "SD=Path to stock dtbo.img: "
if not exist "%SD%" goto :rollback_missing
echo.
set "CONFIRM="
set /p "CONFIRM=Type ROLLBACK to continue: "
if not "%CONFIRM%"=="ROLLBACK" goto :abort
call :need_device
if errorlevel 1 goto :menu
"%FASTBOOT%" flash boot "%SB%"
if errorlevel 1 goto :flash_failed
"%FASTBOOT%" flash dtbo "%SD%"
if errorlevel 1 goto :flash_failed
"%FASTBOOT%" reboot
echo.
echo  Stock images restored.
pause
goto :menu

:rollback_missing
echo.
echo  File not found. Nothing was flashed.
pause
goto :menu

:abort
echo.
echo  Stopped. No partition was flashed.
pause
goto :menu

:temp_boot_failed
echo.
echo  ERROR: temporary boot failed. Nothing was written.
pause
goto :menu

:flash_failed
echo.
echo  ERROR: a fastboot command failed. Stop and check the phone.
echo  Roll back with option [3] using your stock boot.img and dtbo.img.
pause
goto :menu

:quit
echo.
echo  Exit.
pause
endlocal
exit /b %RC%

:banner
echo ============================================================
echo   MIX 3 / perseus  postmarketOS flasher
echo ============================================================
echo.
goto :eof

:locate_fastboot
set "FASTBOOT="
where fastboot.exe >nul 2>&1
if not errorlevel 1 set "FASTBOOT=fastboot.exe"
if defined FASTBOOT goto :lf_ok
if exist "%CD%\platform-tools\fastboot.exe" set "FASTBOOT=%CD%\platform-tools\fastboot.exe"
if defined FASTBOOT goto :lf_ok
if exist "C:\platform-tools\fastboot.exe" set "FASTBOOT=C:\platform-tools\fastboot.exe"
if defined FASTBOOT goto :lf_ok
if exist "%LOCALAPPDATA%\Android\Sdk\platform-tools\fastboot.exe" set "FASTBOOT=%LOCALAPPDATA%\Android\Sdk\platform-tools\fastboot.exe"
if defined FASTBOOT goto :lf_ok
echo.
echo  fastboot.exe was not found automatically.
echo  Install Android Platform-Tools, or type the full path to fastboot.exe.
echo  Press Enter with an empty value to search again.
set "P="
set /p "P=fastboot.exe path: "
if not defined P goto :lf_retry
if exist "%P%" set "FASTBOOT=%P%"
if defined FASTBOOT goto :lf_ok
echo  That path does not exist.
:lf_retry
echo  Searching again, press Ctrl+C to abort.
timeout /t 2 /nobreak >nul
goto :locate_fastboot
:lf_ok
"%FASTBOOT%" --version >nul 2>&1
if errorlevel 1 goto :lf_bad
exit /b 0
:lf_bad
echo.
echo  ERROR: %FASTBOOT% cannot be executed.
exit /b 1

:locate_images
if defined IMG_DIR if exist "%IMG_DIR%\boot.img" if exist "%IMG_DIR%\xiaomi-perseus.img" goto :li_ok
set "IMG_DIR="
if exist "boot.img" if exist "xiaomi-perseus.img" set "IMG_DIR=%CD%"
if not defined IMG_DIR if exist "out\boot.img" if exist "out\xiaomi-perseus.img" set "IMG_DIR=%CD%\out"
if not defined IMG_DIR for /r "%CD%" %%F in (boot.img) do call :li_try "%%~dpF"
if defined IMG_DIR goto :li_ok
echo.
echo  boot.img and xiaomi-perseus.img were not found.
echo  Extract the artifact zip first, then either put this .bat next to the
echo  two .img files, or type the folder that contains them below.
set "P="
set /p "P=Image folder: "
if not defined P exit /b 1
set "IMG_DIR=%P%"
goto :locate_images
:li_try
if defined IMG_DIR goto :eof
if exist "%~1xiaomi-perseus.img" set "IMG_DIR=%~1"
goto :eof
:li_ok
set "BOOT=%IMG_DIR%\boot.img"
set "ROOTFS=%IMG_DIR%\xiaomi-perseus.img"
exit /b 0

:need_device
call :wait_device
if errorlevel 1 exit /b 1
call :verify_device
if errorlevel 1 exit /b 1
exit /b 0

:wait_device
echo.
echo  Put the phone into fastboot mode: power off, hold Volume Down + Power,
echo  then connect the USB cable.
echo  Waiting for device ...
set /a WAIT=0
:wait_loop
set "DEVLINE="
for /f "usebackq delims=" %%L in (`"%FASTBOOT%" devices 2^>nul`) do set "DEVLINE=%%L"
if not "%DEVLINE%"=="" goto :wait_ok
set /a WAIT+=2
if %WAIT% GEQ 60 goto :wait_timeout
timeout /t 2 /nobreak >nul
goto :wait_loop
:wait_timeout
echo.
echo  No fastboot device after 60 seconds.
echo  Check the cable, try a USB 2.0 port, confirm the fastboot screen.
set "ANS="
set /p "ANS=Keep waiting? [Y/n]: "
if /i "%ANS%"=="n" exit /b 1
set /a WAIT=0
goto :wait_loop
:wait_ok
echo  Device found: %DEVLINE%
exit /b 0

:verify_device
set "PRODOK="
for /f "usebackq delims=" %%L in (`"%FASTBOOT%" getvar product 2^>^&1`) do echo %%L | findstr /i /c:"perseus" >nul && set "PRODOK=1"
if not defined PRODOK goto :vd_wrong
set "UNLOCKOK="
for /f "usebackq delims=" %%L in (`"%FASTBOOT%" oem device-info 2^>^&1`) do echo %%L | findstr /i /c:"unlocked: true" >nul && set "UNLOCKOK=1"
if not defined UNLOCKOK goto :vd_locked
echo  Target verified: perseus, bootloader unlocked.
exit /b 0
:vd_wrong
echo.
echo  ERROR: this device is not a Xiaomi MIX 3 (perseus). Nothing was flashed.
pause
exit /b 1
:vd_locked
echo.
echo  ERROR: bootloader is not confirmed unlocked. Nothing was flashed.
echo  Run: "%FASTBOOT%" oem device-info
pause
exit /b 1

