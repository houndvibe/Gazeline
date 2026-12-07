import re, io, glob, os, sys
root = sys.argv[1]
loc = io.open(os.path.join(root, 'Locale.lua'), encoding='utf-8').read()
src = ''.join(io.open(f, encoding='utf-8').read() for f in glob.glob(os.path.join(root, '*.lua'))
              if not os.path.basename(f).startswith('Locale'))  # все Locale*.lua: переводы — не использование
sys.stdout.reconfigure(encoding='utf-8')
for m in re.finditer(r'\["((?:[^"\\]|\\.)*)"\]\s*=', loc):
    k = m.group(1)
    if '"' + k + '"' not in src:
        print(loc[:m.start()].count('\n') + 1, k)
