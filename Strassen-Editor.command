#!/usr/bin/env bash
set -u

cd "$(dirname "$0")"

# Prüfen, ob schon ein Server läuft
if curl -s -o /dev/null http://127.0.0.1:8770/; then
    open http://127.0.0.1:8770/
    echo "Straßeneditor läuft schon"
    exit 0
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
