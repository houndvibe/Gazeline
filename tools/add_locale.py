import io, sys, json
# usage: add_locale.py Locale.lua pairs.json  (json: {"comment": "...", "pairs": [[ru, en], ...]})
p = sys.argv[1]
spec = json.load(io.open(sys.argv[2], encoding='utf-8'))
lines = io.open(p, encoding='utf-8').read().split('\n')
start = next(i for i, l in enumerate(lines) if l.startswith('Locale.en = {'))
end = next(i for i in range(start, len(lines)) if lines[i] == '}')


def q(s):
    return '"' + s.replace(chr(92), chr(92) * 2).replace('"', chr(92) + '"') + '"'


add = ['    -- ' + spec['comment']]
for ru, en in spec['pairs']:
    line = '    [' + q(ru) + '] = ' + q(en) + ','
    if len(line) > 120:
        line = '    [' + q(ru) + '] =\n        ' + q(en) + ','
    add.append(line)
lines[end:end] = add
io.open(p, 'w', encoding='utf-8', newline='').write('\n'.join(lines))
print('added', len(add) - 1)
