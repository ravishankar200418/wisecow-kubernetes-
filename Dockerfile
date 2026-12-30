FROM debian:bookworm-slim

LABEL org.opencontainers.image.title="wisecow" \
      org.opencontainers.image.description="Wisecow wisdom web server containerised for Kubernetes" \
      org.opencontainers.image.source="https://github.com/nyrahul/wisecow"

# Runtime dependencies of wisecow.sh:
#   fortune-mod -> fortune, cowsay -> cowsay, netcat-openbsd -> nc
RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        bash \
        cowsay \
        fortune-mod \
        netcat-openbsd \
    && rm -rf /var/lib/apt/lists/* \
    && groupadd --system wisecow \
    && useradd --system --gid wisecow --home-dir /app --shell /usr/sbin/nologin wisecow

# Debian installs cowsay and fortune under /usr/games, which is not on
# the default container PATH, so wisecow.sh cannot find them without this.
ENV PATH="/usr/games:${PATH}"

WORKDIR /app
COPY wisecow.sh /app/wisecow.sh
RUN chmod +x /app/wisecow.sh \
    && chown -R wisecow:wisecow /app

USER wisecow
EXPOSE 4499

HEALTHCHECK --interval=30s --timeout=3s --start-period=5s --retries=3 \
    CMD nc -z 127.0.0.1 4499 || exit 1

CMD ["./wisecow.sh"]
