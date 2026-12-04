@echo off
rem UTF-8 before any Cyrillic byte: cmd must not read this file in cp866.
rem Keep this file CRLF (.gitattributes: *.bat eol=crlf).
chcp 65001 >nul
rem Вернуть штатные приложения Dreamer (H56C), выключенные функцией Courage+ "Штатные приложения"
rem (docs/dreamer-apps.md). Нужен, если Courage+ удалён или заменён версией без этой функции.
rem Скрипт ещё и блокирует функцию (courage_stockapps_block). В install-to-hu.* этого нет намеренно.
set "DIR=%~dp0"
set "ADB=%DIR%adb\win\adb.exe"
if not exist "%ADB%" set "ADB=adb"
echo Ожидание ГУ ^(подтверди отладку на экране авто^)...
"%ADB%" wait-for-device
"%ADB%" shell settings put global courage_stockapps_block 1 >nul 2>nul
"%ADB%" shell pm enable --user 0 cn.cmvideo.car.play >nul 2>nul
"%ADB%" shell pm enable --user 0 com.voyah.voice.drawing >nul 2>nul
"%ADB%" shell pm enable --user 0 com.tencent.qqlive.audiobox >nul 2>nul
"%ADB%" shell pm enable --user 0 com.voyah.cockpit.messagepush >nul 2>nul
"%ADB%" shell settings delete global courage_stockapps_off >nul 2>nul
echo Проверка: ниже список выключенных пакетов, из каталога там быть ничего не должно
"%ADB%" shell pm list packages -d
pause
