import re, sys
sys.stdout.reconfigure(encoding='utf-8')
root = sys.argv[1]
src = open(root + '/Options.lua', encoding='utf-8').read()
labels = set(re.findall(r'p:(?:Check|Slider|Choice|Color|Sound|Key|Toggle|Number)\(\s*"[^"]*"\s*,\s*"([^"]+)"', src))
labels |= set(re.findall(r'p:Row\(\s*"([^"]+)"', src))
PAIR = re.compile(r'\["((?:[^"\\]|\\.)*)"\] = "((?:[^"\\]|\\.)*)"')
def load(f):
    return dict(PAIR.findall(open(root + '/' + f, encoding='utf-8').read()))
en = load('Locale.lua')
langs = [('de', load('Locale_de.lua')), ('es', load('Locale_es.lua')), ('fr', load('Locale_fr.lua'))]
rows = []
for l in labels:
    base = max(len(l), len(en.get(l, '')))
    for n, d in langs:
        t = d.get(l)
        if t and len(t) > max(30, base + 2):
            rows.append((len(t), n, l, en.get(l, ''), t))
for r in sorted(rows, reverse=True):
    print(r)
print(len(labels), 'labels;', 'longest ru', max(len(l) for l in labels))
