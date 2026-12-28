# SDD ledger — plan: docs/superpowers/plans/2026-12-28-containerize-dsh.md

Spec: docs/superpowers/specs/2026-12-28-containerize-dsh-design.md

Pre-flight: Task 2 consumes Task 1's runtime image, `/opt/dsh`, and `pnpm dsh`; interfaces are compatible. Task 3 consumes Task 2's `dsh` Compose service and named volumes; interfaces are compatible.

Ruling: use a local ledger and no worktree/commit because `/home/biurea/progetti/containerize-dsh` is not a Git repository — preserves the approved deliverable without inventing Git history — cost: no commit-based review range or automatic rollback.

Ruling: configuration tasks use shell/Docker verification written before implementation — satisfies the plan's verification gate without treating configuration as production code — cost: Docker verification requires daemon and network access.

Task 1: Ruling: install `build-essential` only in the builder because `native/system/scripts/build.ts` invokes `cc` for the glibc Node-API addon — fixes `spawnSync cc ENOENT` at the root cause — cost: a larger builder layer, while the runtime remains slim.

Task 1: Ruling: the upstream checkout tracks `.agents`; the host-state test now checks `.dsh` and `.superpowers` instead — avoids a false failure caused by upstream content — cost: host `.agents` is excluded by `.dockerignore` but not directly asserted inside the cloned image.

Task 1: complete (tests: `sh tests/test_container_config.sh`; `docker build --target builder -t dsh-containerize-builder .`; corrected host-state Docker check → pass)

Task 2: Ruling: publish host port `3081` to container port `3080` by default because `127.0.0.1:3080` is already occupied by the current GUI — preserves the existing service and keeps the container listener unchanged — cost: the container Web URL uses host port `3081` unless `DSH_HOST_PORT` is overridden.

Task 2: Ruling: support `DSH_PUBLIC_URL` alongside `DSH_TRUSTED_HOST` because a non-loopback container listener must advertise a reachable browser authority for LAN login — cost: LAN users must set the host IP/hostname and published port explicitly.

Task 2: Ruling: set `COREPACK_HOME=/opt/dsh/.corepack` in the runtime image because the non-root runtime could not reuse root's Corepack cache and downloaded pnpm at startup — cost: the pnpm cache is stored in the image rather than relying on host home state.

Task 2: Ruling: DSH Web authentication uses a process-launch token printed by `dsh web`; an unauthenticated request returns `401`, while following the printed URL with a cookie jar returns `200` — cost: smoke tests must use the launch token without storing it in the image or `.env`.

Task 2: Ruling: `DSH_PUBLIC_URL` advertises the browser URL and `DSH_TRUSTED_HOST` separately authorizes the Host header; the LAN smoke test uses the real host IP in both — cost: LAN users must update `.env` when their address changes.

Task 2: complete (tests: `docker compose config --quiet`; image build; `docker top` shows DSH as UID/GID 1000; local and LAN authenticated HTTP 200; unauthenticated HTTP 401).

Task 3: Ruling: use `docker compose exec --user 1000:1000` for plugin/profile commands so profile files are not created root-owned — cost: the command must use the configured non-root UID/GID.

Task 3: complete (tests: `sh tests/test_container_config.sh`; fixture install; force recreation; fixture remains in profile `package.json`; workspace and DSH volumes writable as UID/GID 1000; `dsh --version` returns `0.4.0-rc.1`).

Task 3: Ruling: wait for the `dsh web: listening` log before HTTP smoke tests; an immediate request after `docker compose up` can return curl `000` during startup — cost: readiness is a separate check, not a configuration failure.

Task 3: final down/up verification passed (plugin and workspace checks; static/Compose checks; authenticated local and LAN HTTP 200; unauthenticated HTTP 401; DSH processes remain UID/GID 1000).

Task 3: Ruling: publish the final image as `dsh-containerize:latest` (the earlier `dsh-containerize-test:latest` tag remains only as an alias) — cost: no source rebuild was needed for the tag rename.

Task 3: final renamed-image verification passed (`docker compose up -d --force-recreate`; readiness log; plugin/workspace/volume checks; static/Compose checks; authenticated local and LAN HTTP 200; unauthenticated HTTP 401).
