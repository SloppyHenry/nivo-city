#!/usr/bin/env bash
# Gesund heißt: Der Server beantwortet einen WebSocket-Handschlag, seine Schleife läuft also.
port="${1:-${NPC_PORT:-24560}}"
exec 3<>"/dev/tcp/127.0.0.1/$port" || exit 1
printf 'GET / HTTP/1.1\r\nHost: localhost\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Key: aGVhbHRoY2hlY2sxMjM0NQ==\r\nSec-WebSocket-Version: 13\r\n\r\n' >&3
IFS= read -r -t 3 line <&3 || exit 1
case "$line" in *" 101 "*) exit 0 ;; *) exit 1 ;; esac
