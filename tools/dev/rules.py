# Prüft die Projektregeln: Zeilenlänge, Datei- und Funktionslänge,
# Farbliterale und Elternpfade. Innere Klassen zählen korrekt.
import re, pathlib

# Höchst zulässige Werte aus AGENTS.md und docs/technik/CODING_STANDARDS.md.
MAX_FILE_LINES = 300
MAX_FUNC_LINES = 40
MAX_LINE_CHARS = 110
# Funktionsanfänge dürfen eingerückt sein (innere Klassen).
FUNC_START = re.compile(r"^\s*(static )?func ")


# Doc-Kommentarzeile, die zur folgenden Definition gehört.
def _is_doc(line):
    return line.strip().startswith("##")


# Zählt die Zeilen einer Funktion bis zu ihrer Abschlusszeile.
def _func_end(lines, start, i):
    end = i
    while end > start and (lines[end - 1].strip() == "" or _is_doc(lines[end - 1])):
        end -= 1
    return end


# Prüft eine Datei und liefert die Zahl ihrer Verstöße.
def _check_file(path):
    lines = path.read_text().split("\n")
    bad = 0
    if len(lines) > MAX_FILE_LINES:
        print(path, "Datei", len(lines))
        bad += 1
    start = -1
    base = 0
    for i, line in enumerate(lines):
        indent = len(line) - len(line.lstrip())
        text = line.strip()
        if start >= 0 and i > start and text and indent <= base and not _is_doc(line):
            end = _func_end(lines, start, i)
            if end - start > MAX_FUNC_LINES:
                print(path, "Funktion", lines[start][:40], end - start)
                bad += 1
            start = -1
        if FUNC_START.match(line):
            start = i
            base = indent
        if len(line) > MAX_LINE_CHARS:
            print(path, i + 1, "Zeile", len(line))
            bad += 1
        if "neon_palette" not in str(path) and re.search(r'Color\(\s*["0-9]', line):
            print(path, i + 1, "Farbliteral")
            bad += 1
        if '"../' in line or "$.." in line:
            print(path, i + 1, "Elternpfad")
            bad += 1
    if start >= 0:
        end = _func_end(lines, start, len(lines))
        if end - start > MAX_FUNC_LINES:
            print(path, "Funktion", lines[start][:40], end - start)
            bad += 1
    return bad


# Prüft den Quellcode und die Tests.
FILES = list(pathlib.Path("src").rglob("*.gd")) + list(pathlib.Path("tests").rglob("*.gd"))
VERSTOSSE = sum(_check_file(p) for p in FILES)
print("Verstöße:", VERSTOSSE)
