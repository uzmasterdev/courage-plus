#!/usr/bin/env bash
# Вернуть штатные приложения Dreamer (H56C), выключенные функцией Courage+ «Штатные приложения»
# (docs/dreamer-apps.md). Нужен, если Courage+ удалён, не открывается или заменён версией без этой
# функции; иначе всё возвращает сам Courage+ — кнопка «Вернуть всё как было».
# Скрипт ещё и блокирует функцию (courage_stockapps_block): иначе стоящий Courage+ мог бы выключить
# приложения снова. Снять блокировку — зайти в «Штатные приложения» и выбрать приложения заново.
# В install-to-hu.* этого нет намеренно: установщик запускают и при обновлении.
# Использование: ./restore-stock-apps-h56c.sh   (adb — из PATH или ADB=/path/to/adb)
set -u
ADB="${ADB:-adb}"
command -v "$ADB" >/dev/null 2>&1 || { echo "[x] adb не найден в PATH (или укажи ADB=/path/to/adb)"; exit 1; }
echo "Ожидание ГУ (подтверди отладку на экране авто)..."
"$ADB" wait-for-device
"$ADB" shell settings put global courage_stockapps_block 1 >/dev/null 2>&1
for PKG in cn.cmvideo.car.play com.voyah.voice.drawing com.tencent.qqlive.audiobox com.voyah.cockpit.messagepush; do
  "$ADB" shell pm enable --user 0 $PKG >/dev/null 2>&1
done
"$ADB" shell settings delete global courage_stockapps_off >/dev/null 2>&1
echo "Проверка: ниже — выключенные пакеты каталога (пусто — всё включено)."
"$ADB" shell pm list packages -d 2>/dev/null | tr -d '\r' | grep -E "cn.cmvideo.car.play|com.voyah.voice.drawing|com.tencent.qqlive.audiobox|com.voyah.cockpit.messagepush" || echo "[ok] Ничего из каталога не выключено."
