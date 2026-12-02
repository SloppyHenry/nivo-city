# Dedizierter Server von Neon Pixel City (Godot 4.7, headless), amd64 und arm64.
# Vorher bauen: tools/server/export.sh   Bauen aus dem Projektordner:
#   docker build -f deploy/Dockerfile -t neonpixel-server .
FROM debian:bookworm-slim

# Von Docker je Zielplattform gesetzt (amd64, arm64).
ARG TARGETARCH
RUN useradd --create-home --uid 10001 neon && mkdir -p /data && chown neon:neon /data

COPY --chmod=0755 build/server/${TARGETARCH}/neonpixel-server /opt/neonpixel/
COPY build/server/${TARGETARCH}/neonpixel-server.pck /opt/neonpixel/
COPY --chmod=0755 deploy/entrypoint.sh deploy/healthcheck.sh /opt/neonpixel/

# user:// liegt damit im Volume.
ENV XDG_DATA_HOME=/data \
    NPC_PORT=24560 NPC_MAP=neontal NPC_WORLD= NPC_MAX=16
VOLUME /data
USER neon
WORKDIR /opt/neonpixel
EXPOSE 24560/tcp
HEALTHCHECK --interval=15s --timeout=5s --start-period=20s --retries=3 \
  CMD ["/opt/neonpixel/healthcheck.sh"]
ENTRYPOINT ["/opt/neonpixel/entrypoint.sh"]
