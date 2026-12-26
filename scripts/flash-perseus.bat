@echo off
chcp 65001 >nul
setlocal EnableExtensions
title MIX 3（perseus）postmarketOS 刷机工具
cd /d "%~dp0"

set "IMG_DIR="
set "FASTBOOT="
set "BOOT="
set "ROOTFS="
set "RC=0"

cls
call :banner
call :find_fastboot
if errorlevel 1 goto :quit
call :find_images
if errorlevel 1 goto :quit

:menu
cls
call :banner
echo  镜像目录 : %IMG_DIR%
echo  fastboot : %FASTBOOT%
echo.
echo   [1] 完整刷入   擦除 dtbo + 写入 boot + 写入 rootfs
echo   [2] 仅临时启动 不写任何分区，只做验证
echo   [3] 回滚原厂   用原厂 boot.img 和 dtbo.img 恢复
echo   [4] 重新扫描   重新查找镜���和 fastboot
echo   [5] 退出
echo.
set "PICK="
set /p "PICK=请输入 1-5 后回车: "
if "%PICK%"=="1" goto :flash_full
if "%PICK%"=="2" goto :temp_boot
if "%PICK%"=="3" goto :rollback
if "%PICK%"=="4" goto :rescan
if "%PICK%"=="5" goto :quit
echo.
echo  输入无效，请重新选择。
timeout /t 2 /nobreak >nul
goto :menu

:rescan
call :find_fastboot
call :find_images
goto :menu

:flash_full
call :need_device
if errorlevel 1 goto :menu
echo.
echo  警告：写入 userdata 会清空手机上全部 Android 数据。
echo  请先确认你手上有原厂 boot.img 和 dtbo.img 用于回滚。
echo.
set "ANS="
set /p "ANS=是否先临时启动一次做验证？[Y/n]: "
if /i "%ANS%"=="n" goto :do_flash
echo.
echo  正在从内存临时启动 %BOOT%，不写入任何分区。
"%FASTBOOT%" boot "%BOOT%"
if errorlevel 1 goto :temp_failed
echo.
echo  手机现在应该进入了 postmarketOS。
echo  USB 网络：手机 172.16.42.1，用户名 user。
echo  在手机里执行 cat /sys/kernel/security/lsm 可检查 landlock。
echo.
set "ANS="
set /p "ANS=临时启动是否正常？[y/N]: "
if /i not "%ANS%"=="y" goto :abort
echo.
echo  手机当前在 postmarketOS 里，不在 fastboot。
echo  请关机后按住 音量下 + 电源 重新进入 fastboot。
pause
call :need_device
if errorlevel 1 goto :menu

:do_flash
echo.
echo  即将执行：
echo     fastboot erase dtbo
echo     fastboot flash boot boot.img
echo     fastboot -S 64M flash userdata xiaomi-perseus.img
echo     fastboot reboot
echo.
set "CONFIRM="
set /p "CONFIRM=请输入 FLASH PERSEUS 确认继续: "
if not "%CONFIRM%"=="FLASH PERSEUS" goto :abort
echo.
echo  正在擦除 dtbo ...
"%FASTBOOT%" erase dtbo
if errorlevel 1 goto :flash_failed
echo  正在写入 boot ...
"%FASTBOOT%" flash boot "%BOOT%"
if errorlevel 1 goto :flash_failed
echo  正在写入 rootfs，需要几分钟 ...
"%FASTBOOT%" -S 64M flash userdata "%ROOTFS%"
if errorlevel 1 goto :flash_failed
echo  正在重启 ...
"%FASTBOOT%" reboot
if errorlevel 1 goto :flash_failed
echo.
echo  刷机完成。开机后连接：ssh -i 你的私钥 user@172.16.42.1
echo.
pause
goto :menu

:temp_boot
call :need_device
if errorlevel 1 goto :menu
echo.
echo  正在从内存临时启动 %BOOT%，不写入任何分区。
"%FASTBOOT%" boot "%BOOT%"
if errorlevel 1 goto :temp_failed
echo.
echo  手机现在应该进入了 postmarketOS。
echo  USB 网络：手机 172.16.42.1，用户名 user。
echo  在手机里执行 cat /sys/kernel/security/lsm 可检查 landlock。
echo.
pause
goto :menu

:rollback
echo.
echo  回滚需要你手上有原厂的 boot.img 和 dtbo.img。
set "SB="
set /p "SB=原厂 boot.img 的完整路径: "
if not exist "%SB%" goto :rollback_missing
set "SD="
set /p "SD=原厂 dtbo.img 的完整路径: "
if not exist "%SD%" goto :rollback_missing
echo.
set "CONFIRM="
set /p "CONFIRM=请输入 ROLLBACK 确认继续: "
if not "%CONFIRM%"=="ROLLBACK" goto :abort
call :need_device
if errorlevel 1 goto :menu
"%FASTBOOT%" flash boot "%SB%"
if errorlevel 1 goto :flash_failed
"%FASTBOOT%" flash dtbo "%SD%"
if errorlevel 1 goto :flash_failed
"%FASTBOOT%" reboot
echo.
echo  原厂镜像已恢复。
pause
goto :menu

:rollback_missing
echo.
echo  文件不存在，未执行任何写入。
pause
goto :menu

:abort
echo.
echo  已取消，未写入任何分区。
pause
goto :menu

:temp_failed
echo.
echo  错误：临时启动失败，未写入任何分区。
pause
goto :menu

:flash_failed
echo.
echo  错误：fastboot 命令执行失败，请检查手机状态。
echo  可用菜单 [3] 配合原厂镜像回滚。
pause
goto :menu

:quit
echo.
echo  已退出。
pause
endlocal
exit /b %RC%

:banner
echo ============================================================
echo   MIX 3 / perseus  postmarketOS 刷机工具
echo ============================================================
echo.
goto :eof

:find_fastboot
set "FASTBOOT="
where fastboot.exe >nul 2>&1
if not errorlevel 1 set "FASTBOOT=fastboot.exe"
if defined FASTBOOT goto :ff_ok
if exist "%CD%\platform-tools\fastboot.exe" set "FASTBOOT=%CD%\platform-tools\fastboot.exe"
if defined FASTBOOT goto :ff_ok
if exist "C:\platform-tools\fastboot.exe" set "FASTBOOT=C:\platform-tools\fastboot.exe"
if defined FASTBOOT goto :ff_ok
if exist "%LOCALAPPDATA%\Android\Sdk\platform-tools\fastboot.exe" set "FASTBOOT=%LOCALAPPDATA%\Android\Sdk\platform-tools\fastboot.exe"
if defined FASTBOOT goto :ff_ok
echo.
echo  没有自动找到 fastboot.exe。
echo  请安装 Android Platform-Tools，或直接输入 fastboot.exe 的完整路径。
echo  直接回车则重新搜索。
set "P="
set /p "P=fastboot.exe 路径: "
if not defined P goto :ff_retry
if exist "%P%" set "FASTBOOT=%P%"
if defined FASTBOOT goto :ff_ok
echo  该路径不存在。
:ff_retry
echo  正在重新搜索，按 Ctrl+C 可中止。
timeout /t 2 /nobreak >nul
goto :find_fastboot
:ff_ok
"%FASTBOOT%" --version >nul 2>&1
if errorlevel 1 goto :ff_bad
exit /b 0
:ff_bad
echo.
echo  错误：%FASTBOOT% 无法执行。
exit /b 1

:find_images
if defined IMG_DIR if exist "%IMG_DIR%\boot.img" if exist "%IMG_DIR%\xiaomi-perseus.img" goto :fi_ok
set "IMG_DIR="
if exist "boot.img" if exist "xiaomi-perseus.img" set "IMG_DIR=%CD%"
if not defined IMG_DIR if exist "out\boot.img" if exist "out\xiaomi-perseus.img" set "IMG_DIR=%CD%\out"
if not defined IMG_DIR for /r "%CD%" %%F in (boot.img) do call :fi_try "%%~dpF"
if defined IMG_DIR goto :fi_ok
echo.
echo  没有找到 boot.img 和 xiaomi-perseus.img。
echo  请先解压下载的压缩包，然后把本脚本放到这两个文件旁边，
echo  或者在下面输入它们所在的文件夹路径。
set "P="
set /p "P=镜像文件夹: "
if not defined P exit /b 1
set "IMG_DIR=%P%"
goto :find_images
:fi_try
if defined IMG_DIR goto :eof
if exist "%~1xiaomi-perseus.img" set "IMG_DIR=%~1"
goto :eof
:fi_ok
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
echo  请让手机进入 fastboot：关机后按住 音量下 + 电源，然后插上数据线。
echo  正在等待设备 ...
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
echo  60 秒内没有检测到 fastboot 设备。
echo  请检查数据线、换一个 USB 2.0 接口，确认手机停在 fastboot 界面。
set "ANS="
set /p "ANS=继续等待？[Y/n]: "
if /i "%ANS%"=="n" exit /b 1
set /a WAIT=0
goto :wait_loop
:wait_ok
echo  已检测到设备：%DEVLINE%
exit /b 0

:verify_device
set "PRODOK="
for /f "usebackq delims=" %%L in (`"%FASTBOOT%" getvar product 2^>^&1`) do echo %%L | findstr /i /c:"perseus" >nul && set "PRODOK=1"
if not defined PRODOK goto :vd_wrong
set "UNLOCKOK="
for /f "usebackq delims=" %%L in (`"%FASTBOOT%" oem device-info 2^>^&1`) do echo %%L | findstr /i /c:"unlocked: true" >nul && set "UNLOCKOK=1"
if not defined UNLOCKOK goto :vd_locked
echo  设备校验通过：perseus，bootloader 已解锁。
exit /b 0
:vd_wrong
echo.
echo  错误：当前设备不是小米 MIX 3（perseus），未写入任何分区。
pause
exit /b 1
:vd_locked
echo.
echo  错误：bootloader 未确认解锁，未写入任何分区。
echo  可执行 "%FASTBOOT%" oem device-info 查看状态。
pause
exit /b 1

