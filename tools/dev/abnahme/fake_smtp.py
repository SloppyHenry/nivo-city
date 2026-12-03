#!/usr/bin/env python3
"""Fake-SMTP für die Server-Verwaltung (G1e): nimmt Mails an und legt sie als .eml ab.

Verschickt nie etwas weiter. AUTH wird ohne Prüfung angenommen, die Zugangsdaten werden
weder gespeichert noch ausgegeben. Nur für lokale Tests.

    python3 tools/dev/abnahme/fake_smtp.py [--port 2525] [--ordner build/fake_smtp]

In der Verwaltung: SMTP-Host 127.0.0.1, Port 2525, Sicherheit „keine“.
"""
import argparse
import asyncio
import pathlib
import time


def antwort(befehl: str) -> tuple[bytes, bool]:
    """Antwort auf eine Befehlszeile und ob danach DATA folgt."""
    b = befehl.upper()
    if b.startswith("EHLO"):
        return b"250-fake-smtp\r\n250-AUTH PLAIN LOGIN\r\n250 8BITMIME\r\n", False
    if b.startswith("AUTH"):
        return b"235 angenommen (Fake, nicht geprueft)\r\n", False
    if b.startswith("DATA"):
        return b"354 Mail bis . senden\r\n", True
    if b.startswith("QUIT"):
        return b"221 tschuess\r\n", False
    return b"250 ok\r\n", False


async def sitzung(reader, writer, ordner: pathlib.Path) -> None:
    writer.write(b"220 fake-smtp bereit\r\n")
    daten, zeilen = False, []
    while line := await reader.readline():
        text = line.decode("utf-8", "replace").rstrip("\r\n")
        if daten:
            if text == ".":
                daten = ablegen(ordner, zeilen)
                zeilen = []
                writer.write(b"250 abgelegt\r\n")
            else:
                zeilen.append(text)
            continue
        out, daten = antwort(text)
        writer.write(out)
        await writer.drain()
        if text.upper().startswith("QUIT"):
            break
    writer.close()


def ablegen(ordner: pathlib.Path, zeilen: list[str]) -> bool:
    ordner.mkdir(parents=True, exist_ok=True)
    datei = ordner / f"{time.time_ns()}.eml"
    datei.write_text("\n".join(zeilen) + "\n", encoding="utf-8")
    betreff = next((z for z in zeilen if z.lower().startswith("subject:")), "Subject: ?")
    an = next((z for z in zeilen if z.lower().startswith("to:")), "To: ?")
    print(f"{an} | {betreff} -> {datei}", flush=True)
    return False


async def main() -> None:
    p = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    p.add_argument("--port", type=int, default=2525)
    p.add_argument("--ordner", default="build/fake_smtp")
    a = p.parse_args()
    ordner = pathlib.Path(a.ordner)
    server = await asyncio.start_server(lambda r, w: sitzung(r, w, ordner), "127.0.0.1", a.port)
    print(f"Fake-SMTP auf 127.0.0.1:{a.port}, Mails in {ordner}", flush=True)
    async with server:
        await server.serve_forever()


if __name__ == "__main__":
    asyncio.run(main())
