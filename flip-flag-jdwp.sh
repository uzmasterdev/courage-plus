#!/usr/bin/env bash
# Courage+: снять блок установки сторонних APK (для европейской машины) — версия для macOS/Linux.
#
# Разрешить установку сторонних .apk на ГУ VOYAH Courage, где прошивка её запрещает
# (свойство sys.config.app_install_disabled=true). После снятия блока "Магазин",
# "Обновления" и обычный adb install работают; при перезагрузке блок возвращается сам.
# Установку APK этот скрипт НЕ делает — только снимает (или возвращает) блок.
#
# Зачем отдельно от install-to-hu: на европейской машине (H37Z) простой setprop из adb
# отклоняется политикой безопасности, и install-to-hu упирается в "App not installed".
# Этот скрипт снимает блок надёжным путём.
#
# Как работает: сначала пробует простой способ (adb setprop) — на китайской машине и части
# сборок этого хватает. Если блок не снялся (европейская машина) — снимает его через
# отладочный канал JDWP штатной службы DAB-радио (com.adayo.service.dab, ей системная
# политика менять свойство разрешает). Для этого пути нужен jdb из состава JDK.
#
# В отличие от Windows-версии (flip-flag-jdwp.bat) портативных adb/jdk рядом нет — берутся
# из системы: adb из PATH или Android SDK, jdb из PATH / JAVA_HOME / Android Studio.
#
# Использование:
#   ./flip-flag-jdwp.sh            снять блок (разрешить установку)
#   ./flip-flag-jdwp.sh restore    вернуть блок
#
# Подготовка: включить USB Debugging (инженерное меню), кабель USB-A—USB-A, подтвердить
# отладку на экране авто. Для европейской машины дополнительно: установленный JDK (нужен
# jdb) и открытое на ГУ DAB-радио (чтобы служба была запущена).
#
# После успешного СНЯТИЯ блока скрипт удаляет сам себя (в режиме restore и при ошибке —
# остаётся).

set -u

PROP='sys.config.app_install_disabled'
DAB='com.adayo.service.dab'
PORT=8699
SELF="$0"

usage() {
  local me; me="$(basename "$SELF")"
  cat <<EOF
Использование: $me [restore]

  $me            снять блок установки сторонних APK (разрешить установку)
  $me restore    вернуть блок

Снимает (или возвращает) $PROP на ГУ VOYAH Courage.
На европейской машине (H37Z) использует JDWP штатной службы DAB-радио; тогда нужен
установленный JDK (jdb) и открытое на ГУ DAB-радио.
adb берётся из PATH или Android SDK, jdb — из PATH / JAVA_HOME / Android Studio.
EOF
}

case "${1-}" in
  -h|--help|-\?) usage; exit 1 ;;
esac

VALUE='false'
if [ "${1-}" = 'restore' ]; then
  VALUE='true'
elif [ -n "${1-}" ]; then
  usage; exit 1
fi

# Завершение. Самоудаление — только после успешного СНЯТИЯ блока (VALUE=false, rc=0);
# в режиме restore и при ошибке файл остаётся.
success_exit() {
  local rc="$1"
  if [ "$rc" = 0 ] && [ "$VALUE" = 'false' ]; then
    echo 'Блок снят — скрипт больше не нужен и удалит себя.'
    rm -f -- "$SELF" 2>/dev/null || true
  fi
  exit "$rc"
}

# --- поиск adb: PATH, затем типичные места Android SDK/Studio на macOS ---
find_adb() {
  if [ -n "${EU_ADB-}" ] && [ -x "$EU_ADB" ]; then echo "$EU_ADB"; return 0; fi
  if command -v adb >/dev/null 2>&1; then command -v adb; return 0; fi
  local c
  for c in \
    "$HOME/Library/Android/sdk/platform-tools/adb" \
    "$HOME/Android/Sdk/platform-tools/adb" \
    "/usr/local/bin/adb" "/opt/homebrew/bin/adb" \
    "/Applications/Android Studio.app/Contents/platform-tools/adb"; do
    if [ -x "$c" ]; then echo "$c"; return 0; fi
  done
  return 1
}

# --- поиск jdb: EU_JDB, PATH, JAVA_HOME, java_home, Android Studio jbr ---
find_jdb() {
  if [ -n "${EU_JDB-}" ] && [ -x "$EU_JDB" ]; then echo "$EU_JDB"; return 0; fi
  if command -v jdb >/dev/null 2>&1; then command -v jdb; return 0; fi
  if [ -n "${JAVA_HOME-}" ] && [ -x "$JAVA_HOME/bin/jdb" ]; then echo "$JAVA_HOME/bin/jdb"; return 0; fi
  local jh
  if jh="$(/usr/libexec/java_home 2>/dev/null)" && [ -x "$jh/bin/jdb" ]; then echo "$jh/bin/jdb"; return 0; fi
  local c
  for c in \
    "/Applications/Android Studio.app/Contents/jbr/Contents/Home/bin/jdb" \
    "/Library/Java/JavaVirtualMachines"/*/Contents/Home/bin/jdb \
    "$HOME/Library/Java/JavaVirtualMachines"/*/Contents/Home/bin/jdb; do
    if [ -x "$c" ]; then echo "$c"; return 0; fi
  done
  return 1
}

ADB="$(find_adb)" || { echo '[x] adb не найден. Поставь platform-tools (brew install android-platform-tools) или задай EU_ADB=/путь/adb.'; exit 1; }

SERIAL=''
adbc() { "$ADB" -s "$SERIAL" "$@"; }

# --- ждём ГУ ---
echo 'Ожидание ГУ (подтверди отладку на экране авто)...'
"$ADB" wait-for-device

# --- аппарат ---
DEVS=()
while IFS= read -r _dev; do
  [ -n "$_dev" ] && DEVS+=("$_dev")
done < <("$ADB" devices | tail -n +2 | awk '$2=="device"{print $1}')
if [ "${#DEVS[@]}" -eq 0 ]; then
  echo '[x] Нет ГУ в состоянии "device". Проверь кабель/порт и USB Debugging.'; exit 1
fi
if [ -n "${EU_JDWP_SERIAL-}" ]; then
  SERIAL="$EU_JDWP_SERIAL"
elif [ "${#DEVS[@]}" -gt 1 ]; then
  echo '[x] Подключено больше одного аппарата. Задай EU_JDWP_SERIAL=<серийник>.'; exit 1
else
  SERIAL="${DEVS[0]}"
fi
echo "[ok] ГУ подключено: $SERIAL"

if [ "$VALUE" = 'false' ]; then TARGET='снять блок (разрешить установку)'; else TARGET='вернуть блок'; fi
echo "Задача: $TARGET  [$PROP = $VALUE]"

getprop_val() { adbc shell getprop "$PROP" | tr -d '\r\n'; }

# --- текущее состояние ---
FLAG="$(getprop_val)"
if [ "$FLAG" = "$VALUE" ]; then
  echo "[ok] Уже в нужном состоянии ($PROP = '$FLAG'). Делать нечего."
  success_exit 0
fi

# --- 1) простой путь: setprop (китайская машина / часть сборок) ---
adbc shell setprop "$PROP" "$VALUE" >/dev/null 2>&1 || true
FLAG="$(getprop_val)"
if [ "$FLAG" = "$VALUE" ]; then
  if [ "$VALUE" = 'false' ]; then echo '[ok] Блок снят — установка APK разрешена.'
  else echo '[ok] Блок возвращён.'; fi
  success_exit 0
fi

# --- 2) европейская машина: setprop отклонён политикой -> через JDWP ---
echo 'Простой способ отклонён (похоже на европейскую машину) — захожу через JDWP службы DAB-радио...'

JDB="$(find_jdb)" || {
  echo '[x] Нужен jdb (идёт в составе JDK), но он не найден.'
  echo '    Поставь JDK (напр. Temurin 17+):  brew install --cask temurin'
  echo '    или задай путь вручную: export EU_JDB=/путь/к/bin/jdb'
  exit 1
}
echo "jdb: $JDB"

DABPID="$(adbc shell pidof "$DAB" | tr -d '\r' | awk '{print $1}')"
if [ -z "$DABPID" ]; then
  echo "[x] Служба $DAB не запущена. Открой на ГУ DAB-радио и повтори."; exit 1
fi
echo "DAB-радио PID = $DABPID"

# процесс debuggable? (есть в 'adb jdwp')
JWP="$(mktemp -t courage-jdwp)"
adbc jdwp >"$JWP" 2>/dev/null &
JWP_BG=$!
sleep 2
kill "$JWP_BG" 2>/dev/null || true
wait "$JWP_BG" 2>/dev/null || true
if ! grep -qx "$DABPID" "$JWP"; then
  echo "[x] Процесс $DABPID не отлаживается (нет в 'adb jdwp'). На этой сборке путь закрыт."
  rm -f "$JWP"; exit 1
fi
rm -f "$JWP"
echo 'Процесс отлаживается — OK.'

# --- драйвим jdb через FIFO (аналог .NET-канала в Windows-версии) ---
FIFO="$(mktemp -u -t courage-jdb-in)"
OUT="$(mktemp -t courage-jdb-out)"
mkfifo "$FIFO"

JDB_BG=''
FD_OPEN=0
cleanup_jdb() {
  [ "$FD_OPEN" = 1 ] && exec 3>&- 2>/dev/null || true
  [ -n "$JDB_BG" ] && kill "$JDB_BG" 2>/dev/null || true
  adbc forward --remove "tcp:$PORT" >/dev/null 2>&1 || true
  rm -f "$FIFO" "$OUT" 2>/dev/null || true
}
trap cleanup_jdb EXIT

wait_for() { # pattern seconds
  local pat="$1" sec="$2" i=0
  while [ "$i" -lt $(( sec * 10 )) ]; do
    grep -Eq "$pat" "$OUT" && return 0
    sleep 0.1; i=$(( i + 1 ))
  done
  return 1
}

adbc forward "tcp:$PORT" "jdwp:$DABPID" >/dev/null 2>&1

: >"$OUT"
"$JDB" -connect "com.sun.jdi.SocketAttach:hostname=localhost,port=$PORT" <"$FIFO" >"$OUT" 2>&1 &
JDB_BG=$!
# держим пишущий конец FIFO открытым, чтобы jdb не получил EOF
exec 3>"$FIFO"; FD_OPEN=1

JDWP_OK=0
if wait_for 'Initializing jdb' 15; then
  echo 'stop in android.os.Handler.dispatchMessage' >&3
  wait_for 'Set (deferred )?breakpoint|It will be set' 10 || true

  # Толчок: send-trim-memory шлёт сообщение в главный Handler -> dispatchMessage ->
  # брейкпоинт срабатывает. Повторяем, пока не поймаем остановку.
  hit=0
  for _ in $(seq 1 25); do
    adbc shell am send-trim-memory "$DABPID" RUNNING_MODERATE >/dev/null 2>&1 || true
    if wait_for 'Breakpoint hit' 2; then hit=1; break; fi
  done

  if [ "$hit" = 1 ]; then
    printf 'eval android.os.SystemProperties.set("%s", "%s")\n' "$PROP" "$VALUE" >&3
    sleep 1
    echo 'clear android.os.Handler.dispatchMessage' >&3
    echo 'cont' >&3
    sleep 1
    echo 'exit' >&3
    JDWP_OK=1
  else
    echo '[x] Брейкпоинт не сработал. Потыкай интерфейс DAB-радио на ГУ и повтори.'
  fi
else
  echo '[x] jdb не присоединился (attach failed).'
fi

# закрыть канал и подождать завершения jdb
exec 3>&- 2>/dev/null || true; FD_OPEN=0
( sleep 8; kill "$JDB_BG" 2>/dev/null ) 2>/dev/null &
KILLER=$!
wait "$JDB_BG" 2>/dev/null || true
kill "$KILLER" 2>/dev/null || true
JDB_BG=''
adbc forward --remove "tcp:$PORT" >/dev/null 2>&1 || true

FLAG="$(getprop_val)"
if [ "$FLAG" = "$VALUE" ]; then
  if [ "$VALUE" = 'false' ]; then echo '[ok] Блок снят через JDWP — установка APK разрешена.'
  else echo '[ok] Блок возвращён через JDWP.'; fi
  success_exit 0
else
  echo "[x] Не удалось изменить флаг (всё ещё '$FLAG')."
  exit 2
fi
