#!/bin/sh
set -eu

DSH_UID="${DSH_UID:-1000}"
DSH_GID="${DSH_GID:-1000}"

mkdir -p "$DSH_HOME" "$DSH_AGENTS_HOME" /workspace /home/dsh
chown -R "$DSH_UID:$DSH_GID" "$DSH_HOME" "$DSH_AGENTS_HOME" /home/dsh

CONTAINER_IP="$(hostname -i | awk '{print $1}')"
if [ -z "$CONTAINER_IP" ]; then
  echo "Unable to determine a concrete container IPv4 address" >&2
  exit 1
fi

set -- pnpm --config.verify-deps-before-run=false dsh web \
  --no-open \
  --port 3080 \
  --host "$CONTAINER_IP"

if [ -n "${DSH_PUBLIC_URL:-}" ]; then
  set -- "$@" --public-url "$DSH_PUBLIC_URL"
fi

if [ -n "${DSH_TRUSTED_HOST:-}" ]; then
  set -- "$@" --trusted-host "$DSH_TRUSTED_HOST"
fi

exec gosu "$DSH_UID:$DSH_GID" "$@"
