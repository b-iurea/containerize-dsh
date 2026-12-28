#!/bin/sh
set -eu

test -f Dockerfile
test -f .dockerignore
grep -q 'a27af8b2726eccfcbdbffc1c79b5100248bb81bc' Dockerfile
grep -q 'node:24.22.3-bookworm-slim' Dockerfile
grep -q 'pnpm@11.28.5' Dockerfile
grep -q 'pnpm install --frozen-lockfile' Dockerfile
grep -q 'pnpm run build' Dockerfile
grep -q 'build-essential' Dockerfile

test -f entrypoint.sh
test -f docker-compose.yml
grep -q 'gosu' entrypoint.sh
grep -q -- '--host' entrypoint.sh
grep -q 'DSH_TRUSTED_HOST' entrypoint.sh
grep -q 'DSH_PUBLIC_URL' entrypoint.sh
grep -q 'COREPACK_HOME' Dockerfile
grep -q 'dsh-data' docker-compose.yml
grep -q 'dsh-agents' docker-compose.yml
grep -q 'DSH_HOST_PORT' docker-compose.yml
grep -q 'DSH_PUBLIC_URL' docker-compose.yml
grep -q ':3080' docker-compose.yml

test -f README.md
test -x ddsh
test -f tests/test_ddsh_cli.sh
test -f .env.example
grep -q '^\.env$' .dockerignore
grep -q '^\.dsh$' .dockerignore
grep -q '^\.superpowers$' .dockerignore
grep -q 'DSH_TRUSTED_HOST' docker-compose.yml
test -f tests/fixtures/dsh-bundle/package.json
test -f tests/fixtures/dsh-bundle/cordis.patch.yml
