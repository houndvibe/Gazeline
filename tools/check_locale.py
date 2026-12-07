import re, sys, io, os
root = sys.argv[1]
loc = io.open(os.path.join(root, 'Locale.lua'), encoding='utf-8').read()
# keys of Locale.en: ["..."] =
keys = set()
for m in re.finditer(r'\["((?:[^"\\]|\\.)*)"\]\s*=', loc):
    keys.add(m.group(1).replace('\\n', '\n'))
missing = []
for name in [f for f in sorted(os.listdir(root)) if f.endswith(".lua") and f not in ("Locale.lua", "StockProfiles.lua")]:
    for i, line in enumerate(io.open(os.path.join(root, name), encoding='utf-8'), 1):
        if line.strip().startswith('--'):
            continue
        for lit in re.findall(r'"([^"]*)"', line):
            if re.search('[А-Яа-яЁё]', lit):
                text = lit.replace('\\n', '\n')
                if text not in keys:
                    missing.append(f"{name}:{i}: {text}")
sys.stdout.reconfigure(encoding='utf-8')
print(f"keys={len(keys)} missing={len(missing)}")
for m in missing:
    print("  " + m)
