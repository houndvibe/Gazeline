# Инструменты разработки Targetline

Папка лежит рядом с `Targetline/`, а не внутри неё, поэтому в игру не копируется.
Нужны `node` и `python` 3, а для `.sh` — Git Bash (`sh`). Скрипты можно запускать из любой папки.

| Что | Команда |
|---|---|
| Все проверки: синтаксис Lua 5.1, юнит-тесты, полнота переводов | `sh tools/run_tests.sh` |
| Smoke-прогон на заглушках WoW API, сравнение с эталоном | `sh tools/run_smoke.sh` |
| То же, но результат становится новым эталоном | `sh tools/run_smoke.sh --update` |
| Только некоторые варианты smoke | `sh tools/run_smoke.sh plain de` |
| Добавить английские строки в `Locale.en` | `python tools/add_locale.py Targetline/Locale.lua pairs.json` |
| Добавить строки de/es/fr | `python tools/i18n/add_keys.py new.json` |
| Пересобрать `Locale_de/es/fr.lua` | `python tools/i18n/build.py Targetline` |
| Длина подписей в настройках по языкам | `python tools/i18n/widths.py Targetline` |
| Русские строки без перевода в `Locale.en` | `python tools/check_locale.py Targetline` |
| Лишние ключи `Locale.en` (`Русский` — ложное срабатывание) | `python tools/unused_locale.py Targetline` |

Под Windows перед `python` полезно задать `PYTHONIOENCODING=utf-8`, иначе кириллица в выводе ломается.

## Состав

- **`lua/`** — Lua 5.1 на JavaScript (fengari) и запускалка `lua-check.js`.
  - `fengari-51` — fengari с пропатченным `lparser.js`: ограничения как в игре, например не больше 60 upvalue на функцию. На нём идут и синтаксис, и тесты, и smoke (обычный fengari удалён 2026-12-08: вывод smoke тот же).
- **`smoke/`** — заглушки WoW API (`smoke.lua`) и варианты прогона `smoke_<вариант>.lua`:
  - `plain` — обычные значения;
  - `secret` — «секретные» значения боя;
  - `nousable`, `nodesc`, `comboplain`, `notemplates`, `longnote` — урезанный или необычный клиент;
  - `english`, `de`, `es`, `fr` — язык интерфейса;
  - `warrior` — персонаж другого класса: аддон выключен и сообщает об этом.

  В `baseline/` лежит эталонный вывод, в `last/` — последний прогон (в git не хранится). Отличие от эталона не всегда ошибка: новая функция тоже меняет вывод. Отличия нужно прочитать (`diff tools/smoke/baseline/out_plain.txt tools/smoke/last/out_plain.txt`) и, если они ожидаемые, обновить эталон.
- **`i18n/`** — исходники переводов: `keys.tsv` (номер, русский ключ, английский) и `de.tsv`/`es.tsv`/`fr.tsv` (номер, перевод).
  - `Locale_de/es/fr.lua` в аддоне собираются из них; вручную эти файлы не правьте.
  - Названия приёмов, предметов и классов официальные, из таблиц клиента на wago.tools (SpellName, ItemSparse, ChrClasses, сборка 1.60.1). Чего там нет, взято из MoP Classic 5.5.4 или ретейла.
  - Мексиканские (esMX) отличия задаёт список `MX` в `build.py`.

## Как добавить строку интерфейса

1. В коде пишется русский текст; он же служит ключом перевода.
2. Добавьте английский перевод в `Locale.en`: `add_locale.py`.
3. Добавьте de/es/fr: `i18n/add_keys.py`, затем `i18n/build.py Targetline`.
4. Запустите `sh tools/run_tests.sh`. Он проверит, что строка есть во всех языках и что `Locale_xx.lua` совпадают с `i18n/`.
