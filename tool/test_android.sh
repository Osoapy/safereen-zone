#!/usr/bin/env bash
# Testes de alarme num EMULADOR descartável: atualização, saída da conta e
# reinício com o celular bloqueado.
#
#   tool/test_android.sh <app-debug.apk> <app-debug-androidTest.apk>
#
# Reinstala o app, põe um PIN e reinicia o aparelho, por isso se recusa a
# rodar num celular de verdade.
set -euo pipefail
export MSYS_NO_PATHCONV=1 # Git Bash: não converter caminhos do Android

APP_APK=$1
TEST_APK=$2
PKG=com.safereenzone.safereen_hub
TESTS=$PKG.alarm
RUNNER=$PKG.test/androidx.test.runner.AndroidJUnitRunner
PIN=1234
ALARM_IN=${ALARM_IN_SECONDS:-240}
ADB=${ADB:-adb}

SERIAL=${ANDROID_SERIAL:-$("$ADB" devices | awk '$2 == "device" && $1 ~ /^emulator-/ { print $1; exit }')}
case "$SERIAL" in
  emulator-*) ;;
  *) echo "ERRO: só roda em emulador (encontrado: '${SERIAL:-nenhum}')"; exit 1 ;;
esac

adb_() { "$ADB" -s "$SERIAL" "$@"; }
sh_() { adb_ shell "$@" | tr -d '\r'; }
fail() { echo "FALHOU: $*"; exit 1; }

instrument() {
  local out
  out=$(sh_ am instrument -w "$@" "$RUNNER")
  echo "$out"
  grep -q '^OK (' <<<"$out" || fail "testes no aparelho"
}

wait_boot() {
  adb_ wait-for-device
  for _ in $(seq 1 120); do
    [ "$(sh_ getprop sys.boot_completed 2>/dev/null || true)" = 1 ] && return
    sleep 2
  done
  fail "o emulador não ligou"
}

user_state() { sh_ am get-started-user-state 0 2>/dev/null || true; }

cleanup() {
  sh_ locksettings clear --old "$PIN" >/dev/null 2>&1 || true
  adb_ uninstall "$PKG.test" >/dev/null 2>&1 || true
  adb_ uninstall "$PKG" >/dev/null 2>&1 || true
}
trap cleanup EXIT

wait_boot
adb_ uninstall "$PKG" >/dev/null 2>&1 || true
adb_ install -g "$APP_APK"
adb_ install -g "$TEST_APK"

echo "== Gestos e alarmes: atualização, saída da conta e pular"
instrument -e class "$PKG.launcher.BottomGestureTest,$PKG.launcher.BankNotificationTest,$TESTS.AlarmDeviceTest"

echo "== Reinício: o alarme toca antes do primeiro desbloqueio"
# Um app nunca aberto não recebe o aviso de que o celular ligou.
sh_ am start -W -n "$PKG/.MainActivity" >/dev/null
instrument -e class "$TESTS.RebootPreparation" -e alarmInSeconds "$ALARM_IN"
deadline=$((SECONDS + ALARM_IN + 60))
sh_ locksettings set-pin "$PIN"
adb_ reboot
sleep 5
wait_boot
[ "$(user_state)" = RUNNING_LOCKED ] || fail "o emulador não ficou bloqueado: $(user_state)"
[ $((SECONDS + 60)) -lt "$deadline" ] || fail "o reinício demorou demais; aumente ALARM_IN_SECONDS"
echo "Ligado e bloqueado; esperando o alarme"

while ! sh_ dumpsys activity services "$PKG" | grep -q 'AlarmRingingService'; do
  [ "$SECONDS" -lt "$deadline" ] || {
    sh_ dumpsys alarm | grep -A3 "$PKG" | head -20 || true
    fail "o alarme não tocou com o celular bloqueado"
  }
  sleep 2
done
sleep 2
[ "$(user_state)" = RUNNING_LOCKED ] || fail "desbloqueou antes do alarme"
audio=$(sh_ dumpsys audio)
grep -E 'state:started.*USAGE_ALARM' <<<"$audio" | head -1 | grep . ||
  fail "o serviço do alarme subiu, mas sem som"

echo "OK: tudo passou"
