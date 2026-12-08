import sys, re, io, os
START = os.getcwd()
os.chdir(os.path.dirname(os.path.abspath(__file__)))  # keys.tsv и *.tsv лежат рядом
sys.stdout.reconfigure(encoding='utf-8')
out_dir = os.path.abspath(os.path.join(START, sys.argv[1]))
keys = {}
for line in open('keys.tsv', encoding='utf-8'):
    line = line.rstrip('\n')
    if not line: continue
    i, ru, en = line.split('\t')
    keys[int(i)] = (ru, en)

def load(lang):
    t = {}
    for line in open(f'{lang}.tsv', encoding='utf-8'):
        line = line.rstrip('\n')
        if not line: continue
        i, s = line.split('\t', 1)
        t[int(i)] = s
    return t

def tokens(s):
    return (sorted(re.findall(r'%[sd]', s)), sorted(re.findall(r'/tl(?: \w+)?', s)), s.endswith(' '), s.count('\n'))

def lq(s):
    BS = chr(92)
    return '"' + s.replace(BS, BS + BS).replace('"', BS + '"').replace(chr(10), BS + 'n') + '"'

# Officially named extras that are not keys of Locale.en (English-keyed skill names, stock profile titles go elsewhere)
EXTRA = {
    'de': {'Kick': 'Tritt', 'Shank': 'Scharfe Klinge', 'Riposte': 'Riposte'},
    'es': {'Kick': 'Patada', 'Shank': 'Apuñalar', 'Riposte': 'Estocada'},
    'fr': {'Kick': 'Coup de pied', 'Shank': 'Surin', 'Riposte': 'Riposte'},
}
NAMES = {'de': 'немецкий', 'es': 'испанский', 'fr': 'французский'}
# esMX: official Mexican-client names that differ from esES (wago, build 1.60.1)
MX = [('Golpe a los riñones', 'Golpe en los riñones'), ('Incapacitación', 'Gubia'), ('Zapar', 'Porrazo'),
      ('Apuñalar', 'Punzar'), ('Estocada', 'Contestación'), ('Ráfaga con espada', 'Aluvión de acero'),
      ('Marca de muerte', 'Marca mortal'), ('Esfumar', 'Esfumarse'), ('Correr', 'Sprint'),
      ('Polvo cegador', 'Partículas cegadoras'), ('Poción de curación', 'Poción de sanación'), ('poción de curación', 'poción de sanación'),
      ('Diente y zarpa', 'Garras y dientes'), ('Buena racha', 'Una buena racha'),
      ('Oleada sangrienta', 'Oleada de sangre'), ('Maestro tirador', 'Maestro Tirador'),
      ('Gracia de la naturaleza', 'Gracia de la Naturaleza')]

errors = 0
for lang in ('de', 'es', 'fr'):
    t = load(lang)
    missing = [i for i in keys if i not in t]
    extra = [i for i in t if i not in keys]
    if missing or extra:
        print(lang, 'missing', missing, 'extra', extra); errors += 1
    for i, (ru, en) in keys.items():
        s = t.get(i, '')
        if tokens(s) != tokens(en) or tokens(s) != tokens(ru):
            print(lang, i, 'token mismatch:', tokens(ru), tokens(s), '|', s); errors += 1
        if s.strip() == '' : print(lang, i, 'empty'); errors += 1
    lines = [f"-- Targetline: {NAMES[lang]} язык интерфейса (2.14.0). Ключ — русский текст из кода, как в Locale.en.",
             "-- Названия приёмов, предметов, классов и срабатываний — официальные, из игровых таблиц клиента",
             "-- (wago.tools: SpellName / ItemSparse / ChrClasses, сборка 1.60.1; чего там нет — из MoP Classic 5.5.4 и ретейла).",
             "local _, ns = ...", "ns = ns or {}", "local Locale = ns.Locale", "if not Locale then return end", "",
             f"Locale.{lang} = {{"]
    for i in sorted(keys, key=lambda k: keys[k][0]):
        lines.append(f"    [{lq(keys[i][0])}] = {lq(t[i])},")
    lines.append("    -- приёмы, которые в коде названы по-английски")
    for k, v in EXTRA[lang].items():
        lines.append(f"    [{lq(k)}] = {lq(v)},")
    lines.append("}")
    if lang == 'es':
        mx = {}
        allpairs = [(keys[i][0], t[i]) for i in keys] + list(EXTRA['es'].items())
        for k, v in allpairs:
            nv = v
            for a, b in MX:
                nv = nv.replace(a, b)
            if nv != v: mx[k] = nv
        lines.append("")
        lines.append("-- Мексиканский клиент (esMX): там часть официальных названий другая — только отличающиеся строки.")
        lines.append("Locale.esMX = {")
        for k in sorted(mx):
            lines.append(f"    [{lq(k)}] = {lq(mx[k])},")
        lines.append("}")
        print('esMX entries:', len(mx))
    lines.append("")
    open(f'{out_dir}/Locale_{lang}.lua', 'w', encoding='utf-8', newline='\n').write('\n'.join(lines))
    print(lang, 'written', len(keys) + len(EXTRA[lang]))
print('errors:', errors)
