import sys, re, datetime
# Aufruf: log.py "<Schritt>" "<Ergebnis>" "<Commit>" "<Stand-Zeile>"
step, result, commit, stand = sys.argv[1:5]
today = datetime.date.today().isoformat()
p = 'docs/FORTSCHRITT.md'
s = open(p).read()
s = re.sub(r"^- Phase: .*$", "- Phase: " + stand, s, count=1, flags=re.M)
s = re.sub(r"^- Letzter grüner `check.sh`: .*$", "- Letzter grüner `check.sh`: " + today + ", " + result.split(';')[0], s, count=1, flags=re.M)
row = "| %s | %s | %s | %s |\n" % (today, step, result, commit)
s = s.replace("|---|---|---|---|\n", "|---|---|---|---|\n" + row, 1)
open(p, 'w').write(s)
