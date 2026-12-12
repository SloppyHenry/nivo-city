# Dedicated Nivo City server (Godot 4.8, headless), amd64 and arm64.
# Build first: tools/server/export.sh   Build from the project folder:
#   docker build -f deploy/Dockerfile -t nivo-city-server .
FROM debian:bookworm-slim

# Von Docker je Zielplattform gesetzt (amd64, arm64).
ARG TARGETARCH
RUN useradd --create-home --uid 10001 neon && mkdir -p /data && chown neon:neon /data

# The whole export folder: program, .pck and the Rust library (if built).
COPY --chmod=0755 build/server/${TARGETARCH}/ /opt/nivo-city/
COPY --chmod=0755 deploy/entrypoint.sh deploy/healthcheck.sh /opt/nivo-city/

# This puts user:// into the volume.
ENV XDG_DATA_HOME=/data \
    NPC_PORT=24560 NPC_MAP=neontal NPC_WORLD= NPC_MAX=16 NPC_FPS=
VOLUME /data
USER neon
WORKDIR /opt/nivo-city
EXPOSE 24560/tcp
HEALTHCHECK --interval=15s --timeout=5s --start-period=20s --retries=3 \
  CMD ["/opt/nivo-city/healthcheck.sh"]
ENTRYPOINT ["/opt/nivo-city/entrypoint.sh"]
