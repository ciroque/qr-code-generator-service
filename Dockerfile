# Build and runtime images must share the same Alpine release so the
# ERTS bundled in the release links against the same musl/OpenSSL.
ARG ELIXIR_VERSION=1.19.7
ARG OTP_VERSION=28.5.0.10
ARG ALPINE_VERSION=3.24.4

# ---------------------
# ---- Build Stage ----
FROM hexpm/elixir:${ELIXIR_VERSION}-erlang-${OTP_VERSION}-alpine-${ALPINE_VERSION} AS build

ENV MIX_ENV=prod \
    LANG=C.UTF-8

# Rust builds the resvg NIF in native/ (see QrCodeGenSvc.Render.Png.Native).
RUN apk add --no-cache build-base git rust cargo && \
    mix local.hex --force && \
    mix local.rebar --force

WORKDIR /app

# Fetch and compile deps first so they cache independently of app code
COPY mix.exs mix.lock ./
RUN mix deps.get --only prod
COPY config/config.exs config/prod.exs config/
RUN mix deps.compile

COPY priv priv
COPY native native
COPY lib lib
RUN mix compile

# runtime.exs is read at boot, so copying it late keeps the cache warm
COPY config/runtime.exs config/
RUN mix release

# -----------------------
# ---- Release Stage ----
FROM alpine:${ALPINE_VERSION} AS app

ARG VERSION="0.1.0"

RUN apk add --no-cache libstdc++ libgcc ncurses-libs openssl && \
    addgroup --system --gid 1001 app && \
    adduser --system --uid 1001 --ingroup app app

# SECRET_KEY_BASE is deliberately not set here: supply it at runtime
# (e.g. from a Kubernetes Secret) so it never lands in an image layer.
#
# RELEASE_DISTRIBUTION=none: the release cookie is baked into this public
# image, so a distributed node would accept a remote shell from anyone who
# can reach it. The service never clusters. This also means bin/<app>
# remote, rpc and pid don't work in the container.
ENV LANG=C.UTF-8 \
    MIX_ENV=prod \
    QCGS_PORT=7117 \
    RELEASE_DISTRIBUTION=none

WORKDIR /app
COPY --from=build --chown=app:app /app/_build/prod/rel/qr_code_gen_svc ./

USER app
EXPOSE 7117

# busybox wget ships with Alpine; curl is not installed in this image
HEALTHCHECK --interval=30s --timeout=3s --start-period=10s \
    CMD wget -q -O /dev/null "http://127.0.0.1:${QCGS_PORT}/api/probez/livez" || exit 1

LABEL org.opencontainers.image.title="qr_code_gen_svc" \
      org.opencontainers.image.description="QR Code Generation Service" \
      org.opencontainers.image.version="${VERSION}"

ENTRYPOINT ["./bin/qr_code_gen_svc"]
CMD ["start"]
