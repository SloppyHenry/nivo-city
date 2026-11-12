import re, sys, pathlib
bad = 0
for p in list(pathlib.Path('src').rglob('*.gd')) + list(pathlib.Path('tests').rglob('*.gd')):
    lines = p.read_text().split('\n')
    if len(lines) > 300: print(p, 'Datei', len(lines)); bad += 1
    start = None
    for i, l in enumerate(lines + ['func _end():']):
        if re.match(r'^(static )?func ', l):
            if start is not None:
                end = i
                while end > start and (lines[end-1].strip() == '' or lines[end-1].startswith('##')): end -= 1
                if end - start > 40: print(p, 'Funktion', lines[start][:40], end - start); bad += 1
            start = i
        if i < len(lines):
            if len(l) > 110: print(p, i+1, 'Zeile', len(l)); bad += 1
            if 'neon_palette' not in str(p) and re.search(r'Color\(\s*["0-9]', l): print(p, i+1, 'Farbliteral'); bad += 1
            if '"../' in l or "$.." in l: print(p, i+1, 'Elternpfad'); bad += 1
print('Verstöße:', bad)
