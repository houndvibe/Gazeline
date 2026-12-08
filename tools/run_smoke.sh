#!/bin/sh
# Smoke-прогон аддона на заглушках WoW API (fengari = Lua 5.1 на node).
# Запуск из любой папки:  sh tools/run_smoke.sh            — прогон и сравнение с эталоном
#                         sh tools/run_smoke.sh --update   — то же, потом сделать результат новым эталоном
#                         sh tools/run_smoke.sh plain de   — только указанные варианты
# Итог по каждому варианту: exit (0 — без падения), diff (строк отличий от эталона), pcall-caught errors.
T="$(cd "$(dirname "$0")" && pwd)"
cd "$T/.." || exit 1
UPDATE=0
if [ "$1" = "--update" ]; then UPDATE=1; shift; fi
VARIANTS="$*"
[ -n "$VARIANTS" ] || VARIANTS="plain secret nousable nodesc comboplain notemplates longnote english de es fr warrior"
LAST="$T/smoke/last"; BASE="$T/smoke/baseline"
mkdir -p "$LAST" "$BASE"
f(){ sed 's/0x[0-9a-f]*//g;s/smoke.lua:[0-9]*//g' "$1"; }
: > "$LAST/summary.txt"
for v in $VARIANTS; do
  node "$T/lua/lua-check.js" "$T/lua/fengari-51" run "tools/smoke/smoke_$v.lua" > "$LAST/out_$v.txt" 2>&1
  code=$?
  if [ -f "$BASE/out_$v.txt" ]; then
    f "$BASE/out_$v.txt" > "$LAST/.a"; f "$LAST/out_$v.txt" > "$LAST/.b"
    d=$(diff "$LAST/.a" "$LAST/.b" | grep -c '^[<>]')
  else
    d="нет эталона"
  fi
  e=$(grep -o "pcall-caught errors: [0-9]*" "$LAST/out_$v.txt" | tail -1)
  echo "== $v exit=$code diff=$d $e" >> "$LAST/summary.txt"
  [ $UPDATE = 1 ] && cp "$LAST/out_$v.txt" "$BASE/out_$v.txt"
done
rm -f "$LAST/.a" "$LAST/.b"
cat "$LAST/summary.txt"
echo "Подробно: diff tools/smoke/baseline/out_<вариант>.txt tools/smoke/last/out_<вариант>.txt"
