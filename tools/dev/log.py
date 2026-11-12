import sys, re
# Aufruf: log.py "<Schritt>" "<Ergebnis>" "<Commit>" "<Stand-Zeile>"
step, result, commit, stand = sys.argv[1:5]
p = 'docs/FORTSCHRITT.md'
s = open(p).read()
s = re.sub(r"^- Phase: .*$", "- Phase: " + stand, s, count=1, flags=re.M)
s = re.sub(r"^- Letzter grüner `check.sh`: .*$", "- Letzter grüner `check.sh`: 2026-11-11, " + result.split(';')[0], s, count=1, flags=re.M)
row = "| 2026-11-11 | %s | %s | %s |\n" % (step, result, commit)
s = s.replace("|---|---|---|---|\n", "|---|---|---|---|\n" + row, 1)
open(p, 'w').write(s)
