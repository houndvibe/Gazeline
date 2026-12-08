#!/bin/sh
# Тесты и проверки аддона. Запуск из любой папки:  sh tools/run_tests.sh
# 1) синтаксис всех .lua в строгом Lua 5.1 (fengari-51: пропатченный парсер с лимитом 60 upvalue, как в игре);
# 2) юнит-тесты tests/test_logic.lua;
# 3) переводы: все русские строки кода есть в Locale.en, нет лишних ключей, de/es/fr совпадают с tools/i18n.
T="$(cd "$(dirname "$0")" && pwd)"
cd "$T/.." || exit 1
fail=0
node "$T/lua/lua-check.js" "$T/lua/fengari-51" syntax Targetline/*.lua tests/test_logic.lua | grep -v '^OK ' && fail=1
node "$T/lua/lua-check.js" "$T/lua/fengari-51" run tests/test_logic.lua 2>&1 | tail -3
export PYTHONIOENCODING=utf-8
python "$T/check_locale.py" Targetline | tail -1
u=$(python "$T/unused_locale.py" Targetline | grep -v ' Русский$')
[ -n "$u" ] && { echo "Лишние ключи Locale.en:"; echo "$u"; fail=1; }
TMP="$T/i18n/.check"; mkdir -p "$TMP"
python "$T/i18n/build.py" "$TMP" > /dev/null
for l in de es fr; do cmp -s "$TMP/Locale_$l.lua" "Targetline/Locale_$l.lua" || { echo "Locale_$l.lua не совпадает с tools/i18n (пересоберите: python tools/i18n/build.py Targetline)"; fail=1; }; done
rm -rf "$TMP"
[ $fail = 0 ] && echo "Проверки: OK" || echo "Проверки: ЕСТЬ ОШИБКИ"
exit $fail
