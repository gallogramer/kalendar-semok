#!/bin/bash
# Снимает только заказанные экраны: ci/shots.sh "detail,weather" или "all".
# Экран считается готовым, когда два снимка подряд совпали (а не через фиксированную паузу).
set -u
WANT=",${1:-},"
U=$2
mkdir -p shots
grep -v '^#' ci/shots.txt | while IFS='|' read -r N A; do
  [ -z "$N" ] && continue
  case "$WANT" in *",all,"*|*",$N,"*) ;; *) continue;; esac
  xcrun simctl launch $U ru.slava.semki -demo YES $A -AppleLanguages "(ru)" -AppleLocale ru_RU >/dev/null
  sleep 1.5
  prev=""
  for i in 1 2 3 4; do
    xcrun simctl io $U screenshot --type=png /tmp/s.png >/dev/null 2>&1
    h=$(md5 -q /tmp/s.png)
    [ "$h" = "$prev" ] && break
    prev=$h; sleep 0.7
  done
  mv /tmp/s.png shots/$N.png
  echo "$N готов"
  xcrun simctl terminate $U ru.slava.semki >/dev/null 2>&1 || true
done
# остров на экране блокировки: приложение запускаем и уводим в фон
case "$WANT" in *",all,"*|*",island,"*)
  xcrun simctl launch $U ru.slava.semki -demo YES -startTab 2 -AppleLanguages "(ru)" -AppleLocale ru_RU >/dev/null
  sleep 4; xcrun simctl launch $U com.apple.Preferences >/dev/null; sleep 3
  xcrun simctl io $U screenshot shots/island.png >/dev/null; echo "island готов";;
esac
