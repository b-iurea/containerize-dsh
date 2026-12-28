# Containerizzazione DSH Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [x]`) syntax for tracking.

**Goal:** Build a reproducible DSH image from source and run its Web profile with persistent configuration, agents, and plugins across container recreation.

**Architecture:** A multi-stage Dockerfile builds the pinned upstream checkout and copies the built workspace into a non-root runtime. Compose supplies named volumes for DSH state and a writable host workspace; the entrypoint prepares volume ownership, drops privileges, and starts the Web profile on a concrete container IP.

**Tech Stack:** Docker, Docker Compose, Node.js `24.22.3`, pnpm `11.28.5`, DSH source commit `a27af8b2726eccfcbdbffc1c79b5100248bb81bc`.

**Spec:** `docs/superpowers/specs/2026-12-28-containerize-dsh-design.md`

## Global Constraints

- Build from commit `a27af8b2726eccfcbdbffc1c79b5100248bb81bc`; do not follow a moving branch.
- Use Node `24.22.3` and pnpm `11.28.5`; run `pnpm install --frozen-lockfile` and `pnpm run build` in the builder.
- Keep `DSH_HOME=/var/lib/dsh` and `DSH_AGENTS_HOME=/var/lib/dsh-agents` on separate named volumes.
- Mount `/home/biurea/progetti/containerize-dsh` at `/workspace` in write mode; allow the host path to be overridden.
- Default runtime UID/GID is `1000:1000`; the DSH process must not remain root.
- Never use `--host 0.0.0.0`; use a concrete non-loopback container IPv4 address.
- Do not embed API keys, tokens, or other secrets. Do not commit: this workspace is not a Git repository.

## Review Focus

- Empty named volumes on first boot must initialize without interactive onboarding.
- LAN browser Host headers must be accepted through configurable `DSH_TRUSTED_HOST`.
- UID/GID and volume ownership must allow plugin writes without leaving the DSH process as root.
- Profile `package.json`, lockfile, `node_modules`, and patch files must survive `docker compose down` followed by `up`.
- Local secrets and host state must not enter the Docker build context.

---

### Task 1: Source build image

**Files:**
- Create: `Dockerfile`
- Create: `.dockerignore`

**Interfaces:**
- Produces Docker targets `builder` and `runtime`.
- Runtime working directory is `/opt/dsh`; the CLI is invoked through `pnpm dsh`.

- [x] **Step 1: Add build-context exclusions**

Create `.dockerignore` excluding `.git`, `node_modules`, `.dsh`, `.agents`, local logs, and other host state. Keep the Dockerfile and source build inputs available.

- [x] **Step 2: Create the multi-stage Dockerfile**

Use `node:24.22.3-bookworm-slim` for both stages. In `builder`, install git, enable pnpm `11.28.5` through Corepack, clone the pinned commit, run the frozen install and production build. In `runtime`, install `gosu`, copy the built workspace to `/opt/dsh`, set `DSH_HOME` and `DSH_AGENTS_HOME`, and declare `/entrypoint.sh` as the entrypoint. Do not copy host configuration or secrets.

- [x] **Step 3: Verify the builder stage**

Run: `docker build --target builder -t dsh-containerize-builder .`

Expected: build succeeds and the pinned commit and pnpm version are visible in the build log.

- [x] **Step 4: Verify host state is excluded**

Run: `docker run --rm dsh-containerize-builder sh -c 'test ! -e /app/.dsh && test ! -e /app/.superpowers'`

Expected: the command succeeds; host-only DSH and plan-state directories are absent. The upstream checkout's tracked `.agents` directory is not treated as host state.

### Task 2: Runtime entrypoint and Compose

**Files:**
- Create: `entrypoint.sh`
- Create: `docker-compose.yml`

**Interfaces:**
- Consumes the runtime image from Task 1.
- Produces a Compose service named `dsh` with named volumes `dsh-data` and `dsh-agents`.
- Accepts `WORKSPACE_PATH`, `DSH_UID`, `DSH_GID`, `DSH_TRUSTED_HOST`, `DSH_PUBLIC_URL`, and `DSH_HOST_PORT` environment/configuration values.

- [x] **Step 1: Create the entrypoint**

Prepare `/var/lib/dsh` and `/var/lib/dsh-agents`, apply ownership for the configured UID/GID, then use `gosu` to run DSH as that user. Determine a concrete non-loopback container IPv4 address and start `pnpm dsh web` with `--no-open`, `--port 3080`, and `--host <container-ip>`. Add `--public-url "$DSH_PUBLIC_URL"` and `--trusted-host "$DSH_TRUSTED_HOST"` only when those variables are non-empty. Disable pnpm's automatic dependency verification for this runtime invocation so startup does not attempt an unexpected install; use the image's `COREPACK_HOME` cache for offline startup.

- [x] **Step 2: Create Compose configuration**

Define `dsh-data` and `dsh-agents` as named volumes. Mount `${WORKSPACE_PATH:-/home/biurea/progetti/containerize-dsh}:/workspace` in write mode. Publish `${DSH_HOST_PORT:-3081}:3080` for the approved host+LAN use case and pass through the UID/GID, public-URL, and trusted-host settings. Document that LAN publication is for trusted networks only.

- [x] **Step 3: Validate configuration and image**

Run: `docker compose config` and `docker build -t dsh-containerize .`

Expected: Compose renders the volumes, workspace mount, environment, and port mapping; the final image builds successfully.

- [x] **Step 4: Smoke-test first boot**

Run: `docker compose up -d`, then `docker compose exec --user 1000:1000 dsh pnpm --config.verify-deps-before-run=false dsh --version`. Open the launch URL printed by DSH with its token; an unauthenticated `curl http://127.0.0.1:3081/` is expected to return `401`.

Expected: the version command succeeds, the authenticated Web UI returns HTTP `200`, an unauthenticated request returns `401`, and the DSH process runs as UID/GID `1000:1000`.

- [x] **Step 5: Verify LAN access and trusted Host handling**

Set the real LAN IP in `.env` as `DSH_PUBLIC_URL=http://<LAN_IP>:3081` and `DSH_TRUSTED_HOST=<LAN_IP>`, then run `docker compose up -d --force-recreate`. Follow the printed launch URL with its token and a cookie jar.

Expected: the authenticated LAN URL returns HTTP `200` when `DSH_TRUSTED_HOST` matches the browser-visible host authority; an untrusted Host header is rejected.

### Task 3: Persistence verification and usage documentation

**Files:**
- Create: `README.md`
- Create: `tests/fixtures/dsh-bundle/` with the smallest valid local DSH bundle fixture required for the persistence test.

**Interfaces:**
- Uses the Compose service and volumes from Task 2.
- Installs the fixture through `dsh plugin --profile web add /workspace/tests/fixtures/dsh-bundle`.

- [x] **Step 1: Write the README**

Document build, first boot, host and LAN URLs, `DSH_TRUSTED_HOST`, workspace mounting, plugin installation, volume backup/restore, and recreation. Include the trusted-network warning and state that no secrets are stored in the image.

- [x] **Step 2: Install and verify a local plugin**

Run: `docker compose exec --user 1000:1000 dsh pnpm --config.verify-deps-before-run=false dsh plugin --profile web add /workspace/tests/fixtures/dsh-bundle`.

Expected: the profile `package.json`, lockfile, and `node_modules` contain the fixture and the Web profile restarts successfully.

- [x] **Step 3: Verify recreation persistence**

Run: `docker compose down`, `docker compose up -d`, then repeat the plugin/profile checks and follow the printed launch URL with its token and a cookie jar.

Expected: the fixture, profile patch/configuration, lockfile, and `node_modules` remain present after recreation; the authenticated UI is reachable.

- [x] **Step 4: Verify workspace access and permissions**

Run: `docker compose exec --user 1000:1000 dsh test -w /workspace` and `docker compose exec --user 1000:1000 dsh test -f /workspace/docs/superpowers/specs/2026-12-28-containerize-dsh-design.md`.

Expected: both commands succeed and the DSH process remains non-root.

- [x] **Step 5: Final review**

Check the final files against every spec section, confirm no secrets or host state were added, and run the complete smoke/persistence sequence once more.

Expected: all checks pass; any failure is fixed before handoff.
