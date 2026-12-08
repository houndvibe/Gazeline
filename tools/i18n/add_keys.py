import sys, os, json, io
# Добавить новые строки в переводы de/es/fr.
# usage: python tools/i18n/add_keys.py new.json
#   new.json: [["русский ключ", "English", "Deutsch", "Español", "Français"], ...]
# Потом: python tools/i18n/build.py Targetline  (пересобирает Locale_de/es/fr.lua).
# Английский в Locale.en добавляется отдельно: python tools/add_locale.py Targetline/Locale.lua pairs.json
sys.stdout.reconfigure(encoding='utf-8')
here = os.path.dirname(os.path.abspath(__file__))
rows = json.load(io.open(sys.argv[1], encoding='utf-8'))


def path(name):
    return os.path.join(here, name + '.tsv')


existing = {}
for line in io.open(path('keys'), encoding='utf-8'):
    line = line.rstrip('\n')
    if line:
        i, ru, _ = line.split('\t')
        existing[ru] = int(i)
n = max(existing.values(), default=0)
added = 0
files = {k: io.open(path(k), 'a', encoding='utf-8', newline='\n') for k in ('keys', 'de', 'es', 'fr')}
for r in rows:
    if len(r) != 5 or any('\t' in s or '\n' in s for s in r):
        print('пропуск (нужно 5 строк без табов и переводов строки):', r[0] if r else r)
        continue
    ru, en, de, es, fr = r
    if ru in existing:
        print('уже есть:', existing[ru], ru)
        continue
    n += 1
    files['keys'].write(f'{n}\t{ru}\t{en}\n')
    for k, v in (('de', de), ('es', es), ('fr', fr)):
        files[k].write(f'{n}\t{v}\n')
    existing[ru] = n
    added += 1
for f in files.values():
    f.close()
print('добавлено:', added)
