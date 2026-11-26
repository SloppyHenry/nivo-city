#!/usr/bin/env bash
set -u

cd "$(dirname "$0")"

# Läuft schon ein (evtl. veralteter) Editor-Server? Dann beenden, damit immer
# die aktuelle Version läuft.
ALT=$(lsof -t -nP -iTCP:8770 -sTCP:LISTEN 2>/dev/null)
if [ -n "$ALT" ]; then
    echo "Beende laufenden Editor-Server (PID $ALT) …"
    kill $ALT 2>/dev/null
    for i in $(seq 1 20); do
        lsof -t -nP -iTCP:8770 -sTCP:LISTEN >/dev/null 2>&1 || break
        sleep 0.25
    done
fi

# Server im Hintergrund starten
python3 tools/strassen_editor/serve.py &
SERVER_PID=$!

# Trap: Serverprozess beim Beenden beenden
cleanup() {
    kill "$SERVER_PID" 2>/dev/null
}
trap cleanup INT TERM EXIT

# Bis zu 15 s warten, bis der Server antwortet
for i in $(seq 1 30); do
    if curl -s -o /dev/null http://127.0.0.1:8770/; then
        open http://127.0.0.1:8770/
        echo "Straßeneditor läuft auf http://127.0.0.1:8770 – Fenster schließen oder Strg+C beendet ihn."
        wait "$SERVER_PID"
        exit 0
    fi
    sleep 0.5
done

echo "Server konnte nicht gestartet werden."
cleanup
exit 1
