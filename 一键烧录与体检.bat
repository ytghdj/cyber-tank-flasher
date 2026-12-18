@echo off
chcp 65001 >nul
title CyberTank Pro v14.2 全能烧录、换屏接线与体检工具 (ESP32-S3 DIO)
echo ==============================================================
echo   CyberTank Pro v14.2 赛博全息鱼缸 全能烧录 / 换屏 / 体检工具
echo ==============================================================
echo.

where esptool >nul 2>nul
if errorlevel 1 (
  echo [提示] 未检测到 esptool，正在通过 Python 自动安装 esptool 和 pyserial...
  python -m pip install esptool pyserial
)

set PORT=
for /f "usebackq delims=" %%i in (`powershell -NoProfile -Command "Get-CimInstance Win32_PnPEntity | Where-Object { $_.Name -match 'COM\d+' -and ($_.Name -match 'USB|CH34|CP210|ESP|Serial|串行') } | Select-Object -First 1 -ExpandProperty Name"`) do (
  for /f "tokens=2 delims=()" %%p in ("%%i") do set PORT=%%p
)

if "%PORT%"=="" (
  set /p PORT=未自动识别到串口，请手动输入端口号（如 COM3）: 
) else (
  echo 已自动识别串口: %PORT%
)

echo.
echo [1] 全量一键烧录 0x0 (推荐！新板 / 救砖 / 有亮光没鱼必选，仅1.2MB)
echo [2] 老板快速升级 0x10000 (仅限已刷过本固件的旧板)
echo [3] 一键硬件体检 / 查错 (自动检测芯片、Flash、PSRAM、供电、Wi-Fi、引脚)
echo [4] 屏幕接线一键切换 (不亮屏/花屏/白屏秒切市面6种常见ST7789引脚)
set /p MODE=请选择模式 [直接回车默认 1]: 
if "%MODE%"=="" set MODE=1

if "%MODE%"=="4" goto :PINS
if "%MODE%"=="3" goto :DIAG
if "%MODE%"=="2" goto :APP

:FULL
echo.
echo 正在全量烧录 CyberTank-Pro-v14.2-full.bin 到 %PORT% (0x0, DIO 模式)...
esptool --chip esp32s3 --port %PORT% --baud 460800 --after hard-reset write-flash --flash-mode dio 0x0 "%~dp0CyberTank-Pro-v14.2-full.bin"
goto :DONE

:APP
echo.
echo 正在快速升级 CyberTank-Pro-v14.2-app.bin 到 %PORT% (0x10000, DIO 模式)...
esptool --chip esp32s3 --port %PORT% --baud 460800 --after hard-reset write-flash --flash-mode dio 0x10000 "%~dp0CyberTank-Pro-v14.2-app.bin"
goto :DONE

:DIAG
echo.
echo === 第一步：检测芯片型号与 Flash 硬件信息 ===
esptool --chip esp32s3 --port %PORT% flash-id
echo.
echo === 第二步：监听串口运行日志并自动诊断故障（约 7 秒，可顺手按一下板子 RST 键）===
python -c "import serial" >nul 2>nul
if errorlevel 1 python -m pip install pyserial
python "%~dp0diag_check.py" %PORT%
echo.
pause
exit /b 0

:PINS
echo.
echo === 请选择屏幕接线方案（断电永久保存，自动重启点屏）===
echo [1] 默认标配        : SCK=12 MOSI=11 RST=10 DC=9  CS=8  BLK=-1 MODE3 80MHz
echo [2] 7针无CS屏       : SCK=12 MOSI=11 RST=10 DC=9  CS=-1 BLK=13 MODE3 40MHz
echo [3] 淘宝S3通用套件A : SCK=12 MOSI=11 RST=47 DC=48 CS=10 BLK=45 MODE0 40MHz
echo [4] S3左侧排针版    : SCK=4  MOSI=5  RST=6  DC=7  CS=15 BLK=16 MODE3 40MHz
echo [5] S3高位引脚版    : SCK=40 MOSI=41 RST=42 DC=39 CS=38 BLK=45 MODE3 40MHz
echo [6] S3经典排针版    : SCK=18 MOSI=17 RST=16 DC=15 CS=14 BLK=21 MODE3 40MHz
echo [7] 自定义手填引脚
set /p PSEL=请输入编号 [1-7]: 
set PCMD=
if "%PSEL%"=="1" set PCMD=pins 12 11 10 9 8 -1 3 0 1 80
if "%PSEL%"=="2" set PCMD=pins 12 11 10 9 -1 13 3 0 1 40
if "%PSEL%"=="3" set PCMD=pins 12 11 47 48 10 45 0 0 1 40
if "%PSEL%"=="4" set PCMD=pins 4 5 6 7 15 16 3 0 1 40
if "%PSEL%"=="5" set PCMD=pins 40 41 42 39 38 45 3 0 1 40
if "%PSEL%"=="6" set PCMD=pins 18 17 16 15 14 21 3 0 1 40
if "%PSEL%"=="7" (
  echo 格式: SCK MOSI RST DC CS BLK MODE ROT INV MHZ
  echo 示例: 12 11 10 9 8 -1 3 0 1 40
  set /p CUSTOMP=请输入10个数字(空格分隔): 
  set PCMD=pins %CUSTOMP%
)
if "%PCMD%"=="" (
  echo 未选择有效编号。
  pause
  exit /b 1
)
python -c "import serial" >nul 2>nul
if errorlevel 1 python -m pip install pyserial
python "%~dp0diag_check.py" %PORT% "%PCMD%"
echo.
pause
exit /b 0

:DONE
if errorlevel 1 (
  echo.
  echo [失败] 烧录出错！排查建议：
  echo   1. 更换带数据传输功能的 USB-C 线（不要用纯充电线）
  echo   2. 先按住板子 BOOT 键不放再运行，看到开始写入百分比后松手
  echo   3. 运行本工具选 [3] 进行硬件体检
) else (
  echo.
  echo [成功] 烧录完成！建议拔插一次 USB 线（或按一下 RST 键）重启板子。
  echo 手机连接热点 Wi-Fi: CyberTank-S3 (密码 12345678)
  echo 浏览器打开 http://192.168.4.1 即可控制全息鱼缸及切换屏幕引脚！
  echo 若开机后不亮屏请选 [4] 切换屏幕接线，搜不到 Wi-Fi 请选 [3] 一键体检！
)
echo.
pause
