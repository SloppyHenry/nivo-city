# Dedizierter Server von Nivo City (Godot 4.7, headless), amd64 und arm64.
# Vorher bauen: tools/server/export.sh   Bauen aus dem Projektordner:
#   docker build -f deploy/Dockerfile -t nivo-city-server .
FROM debian:bookworm-slim

# Von Docker je Zielplattform gesetzt (amd64, arm64).
ARG TARGETARCH
RUN useradd --create-home --uid 10001 neon && mkdir -p /data && chown neon:neon /data

# Ganzer Export-Ordner: Programm, .pck und die Rust-Bibliothek (falls gebaut).
COPY --chmod=0755 build/server/${TARGETARCH}/ /opt/nivo-city/
COPY --chmod=0755 deploy/entrypoint.sh deploy/healthcheck.sh /opt/nivo-city/

# user:// liegt damit im Volume.
ENV XDG_DATA_HOME=/data \
    NPC_PORT=24560 NPC_MAP=neontal NPC_WORLD= NPC_MAX=16 NPC_FPS=
VOLUME /data
USER neon
WORKDIR /opt/nivo-city
EXPOSE 24560/tcp
HEALTHCHECK --interval=15s --timeout=5s --start-period=20s --retries=3 \
  CMD ["/opt/nivo-city/healthcheck.sh"]
ENTRYPOINT ["/opt/nivo-city/entrypoint.sh"]
