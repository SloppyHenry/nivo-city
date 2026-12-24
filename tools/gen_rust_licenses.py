#!/usr/bin/env python3
"""Writes resources/lizenzen/rust_pakete.json: the Rust packages inside the shipped library.

Run it after every change of native/rust/Cargo.lock (a Rust test compares both):

    python3 tools/gen_rust_licenses.py

With a crate folder and an output file it lists another program (the cinema browser).

Listed is what gets linked on at least one shipped platform. Packages that only build or
test (build scripts, macros, dev dependencies) or belong to other platforms are named under
`nicht_enthalten`, so that the test can tell "not shipped" from "forgotten". License texts
come from the packages themselves; packages without one get the standard text of the
toolchain's documentation.
"""
import json
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CRATE = Path(sys.argv[1]).resolve() if len(sys.argv) == 3 else ROOT / "native" / "rust"
OUT = (Path(sys.argv[2]).resolve() if len(sys.argv) == 3
       else ROOT / "resources" / "lizenzen" / "rust_pakete.json")
OWN = {"nivo_city_native", "nivo_cinema_browser"}
# The targets of .github/workflows/spiel.yml.
TARGETS = [
    "x86_64-unknown-linux-gnu",
    "aarch64-unknown-linux-gnu",
    "x86_64-pc-windows-msvc",
    "aarch64-apple-darwin",
    "x86_64-apple-darwin",
]
ALLOWED = {
    "0BSD", "Apache-2.0", "BSD-2-Clause", "BSD-3-Clause", "BSL-1.0", "CC0-1.0",
    "CDLA-Permissive-2.0", "ISC", "MIT", "MIT-0", "MPL-2.0", "Unicode-3.0", "Unlicense", "Zlib",
}
# Fallbacks from tools/licenses or the toolchain's documentation, in order of preference.
STANDARD_TEXTS = ["MPL-2.0", "MIT", "Apache-2.0", "BSD-2-Clause", "ISC", "Unicode-3.0"]
TEXT_FILE = re.compile(r"^(licen[sc]e|copying|copyright|notice|unlicense)", re.IGNORECASE)
NOT_TEXT = {".rs", ".toml", ".json", ".py", ".sh", ".html"}


def run(*args: str) -> str:
    return subprocess.run(args, cwd=CRATE, check=True, capture_output=True, text=True).stdout


def shipped() -> set:
    """(name, version) of everything linked into the library on one of the targets."""
    out = set()
    for target in TARGETS:
        tree = run("cargo", "tree", "--locked", "-e", "normal,no-proc-macro", "--target", target,
                   "--prefix", "none", "-f", "{p}")
        for line in tree.splitlines():
            m = re.match(r"^(\S+) v(\S+)", line)
            if m and m.group(1) not in OWN:
                out.add((m.group(1), m.group(2)))
    return out


def allowed(expression: str) -> bool:
    """True if one of the offered choices consists of allowed licenses only."""
    text = re.sub(r"\bWITH\s+\S+", "", expression.replace("/", " OR "))
    names = re.sub(r"[A-Za-z0-9.+-]+", lambda m: {"OR": "or", "AND": "and"}.get(
        m.group(0), str(m.group(0) in ALLOWED)), text)
    return bool(eval(names, {"__builtins__": {}}))  # only True/False/and/or/() are left


def standard_text(name: str) -> str:
    kept = ROOT / "tools" / "licenses" / f"{name}.txt"
    if kept.exists():
        return kept.read_text(encoding="utf-8")
    doc = Path(run("rustc", "--print", "sysroot").strip()) / "share/doc/rust/licenses"
    return (doc / f"{name}.txt").read_text(encoding="utf-8")


def package_texts(folder: Path) -> list:
    found = []
    for path in sorted(folder.rglob("*")):
        parts = path.relative_to(folder).parts
        if len(parts) > 3 or not TEXT_FILE.match(path.name) or path.suffix in NOT_TEXT:
            continue
        if path.is_file():
            found.append(path.read_text(encoding="utf-8", errors="replace"))
    # Some packages also have a file that only names the choice ("MIT OR Apache-2.0").
    return [t for t in found if len(t.strip()) > 100]


class Texts:
    """License texts, each stored once."""

    def __init__(self) -> None:
        self.all: list = []
        self._index: dict = {}

    def add(self, text: str) -> int:
        clean = "\n".join(line.rstrip() for line in text.splitlines()).strip()
        key = " ".join(clean.split())
        if key not in self._index:
            self._index[key] = len(self.all)
            self.all.append(clean)
        return self._index[key]


def entry(meta: dict, texts: Texts) -> dict:
    license_name = meta["license"] or ""
    if not allowed(license_name):
        sys.exit(f"license not allowed: {meta['name']} {meta['version']}: {license_name!r}")
    own = package_texts(Path(meta["manifest_path"]).parent)
    if not own:
        names = re.findall(r"[A-Za-z0-9.-]+", license_name)
        choice = next((n for n in STANDARD_TEXTS if n in names), None)
        if choice is None:
            sys.exit(f"no license text: {meta['name']} {meta['version']}: {license_name}")
        print(f"standard text {choice}: {meta['name']} {meta['version']}")
        own = [standard_text(choice)]
    return {
        "name": meta["name"],
        "version": meta["version"],
        "lizenz": license_name,
        "urheber": ", ".join(re.sub(r"\s*<[^>]*>", "", a) for a in meta["authors"]),
        "quelle": meta["repository"] or f"https://crates.io/crates/{meta['name']}",
        "texte": sorted({texts.add(t) for t in own}),
    }


def main() -> None:
    linked = shipped()
    packages = json.loads(run("cargo", "metadata", "--locked", "--format-version", "1"))["packages"]
    texts = Texts()
    toolchain = re.search(r'channel = "([^"]+)"', (ROOT / "native/rust-toolchain.toml").read_text())
    listed = [{
        "name": "Rust standard library",
        "version": toolchain.group(1),
        "lizenz": "MIT OR Apache-2.0",
        "urheber": "The Rust Project Developers",
        "quelle": "https://github.com/rust-lang/rust",
        "texte": [texts.add(standard_text("MIT")), texts.add(standard_text("Apache-2.0"))],
    }]
    left_out = []
    for meta in sorted(packages, key=lambda p: (p["name"], p["version"])):
        if meta["name"] in OWN:
            continue
        if (meta["name"], meta["version"]) in linked:
            listed.append(entry(meta, texts))
        else:
            left_out.append(f"{meta['name']} {meta['version']}")
    OUT.parent.mkdir(parents=True, exist_ok=True)
    data = {"pakete": listed, "nicht_enthalten": left_out, "texte": texts.all}
    OUT.write_text(json.dumps(data, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    print(f"{len(listed)} packages, {len(left_out)} left out, {len(texts.all)} texts")


if __name__ == "__main__":
    main()
