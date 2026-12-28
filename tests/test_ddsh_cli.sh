#!/bin/sh
set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
TMP=${TMPDIR:-/tmp}/ddsh-cli-test.$$
trap 'rm -rf "$TMP"' EXIT HUP INT TERM
mkdir -p "$TMP/bin"

cat > "$TMP/bin/docker" <<'EOF'
#!/bin/sh
printf '%s\n' "$*" >> "$DOCKER_LOG"
case "$*" in
  *" ps -q dsh"*)
    printf '%s\n' "${FAKE_CONTAINER_ID:-fake-container}"
    ;;
  *"inspect --format {{.State.StartedAt}} "*)
    printf '%s\n' "${FAKE_STARTED_AT:-2026-12-28T00:00:00Z}"
    ;;
  *"logs --no-log-prefix --since "*)
    if [ "${FAKE_LOGS_FAIL:-0}" = 1 ]; then exit 42; fi
    if [ -n "${FAKE_LOG_STREAM:-}" ]; then
      printf '%s\n' "$FAKE_LOG_STREAM" | awk -F'|' '$1 == "CURRENT" { sub(/^[^|]*\|/, ""); print }'
    else
      printf '%s\n' "${FAKE_CURRENT_LOGS:-}"
    fi
    ;;
  *"logs --no-log-prefix dsh"*)
    if [ "${FAKE_LOGS_FAIL:-0}" = 1 ]; then exit 42; fi
    if [ -n "${FAKE_LOG_STREAM:-}" ]; then
      printf '%s\n' "$FAKE_LOG_STREAM" | awk '{ sub(/^[^|]*\|/, ""); print }'
    else
      printf '%s\n' "${FAKE_OLD_LOGS:-}"
    fi
    ;;
esac
EOF
chmod +x "$TMP/bin/docker"
export DOCKER_LOG="$TMP/docker.log"
export PATH="$TMP/bin:$PATH"
: > "$DOCKER_LOG"

fail() {
  printf 'FAIL: %s\n' "$1" >&2
  exit 1
}

assert_last() {
  expected=$1
  actual=$(tail -n 1 "$DOCKER_LOG")
  [ "$actual" = "$expected" ] || fail "expected [$expected], got [$actual]"
}

assert_no_docker() {
  [ ! -s "$DOCKER_LOG" ] || fail 'Docker was invoked unexpectedly'
}

assert_line() {
  line_number=$1
  expected=$2
  actual=$(sed -n "${line_number}p" "$DOCKER_LOG")
  [ "$actual" = "$expected" ] || fail "line $line_number: expected [$expected], got [$actual]"
}

"$ROOT/ddsh" help > "$TMP/help.out"
grep -q 'Usage' "$TMP/help.out" || fail 'help does not show usage'
assert_no_docker

"$ROOT/ddsh" status >/dev/null
assert_last "compose --project-directory $ROOT -f $ROOT/docker-compose.yml ps dsh"

ln -s "$ROOT/ddsh" "$TMP/ddsh-link"
"$TMP/ddsh-link" status >/dev/null
assert_last "compose --project-directory $ROOT -f $ROOT/docker-compose.yml ps dsh"

"$ROOT/ddsh" up >/dev/null
assert_last "compose --project-directory $ROOT -f $ROOT/docker-compose.yml up -d"

"$ROOT/ddsh" down >/dev/null
assert_last "compose --project-directory $ROOT -f $ROOT/docker-compose.yml down"

"$ROOT/ddsh" restart >/dev/null
assert_last "compose --project-directory $ROOT -f $ROOT/docker-compose.yml restart dsh"

"$ROOT/ddsh" build >/dev/null
assert_last "compose --project-directory $ROOT -f $ROOT/docker-compose.yml build"

"$ROOT/ddsh" logs >/dev/null
assert_last "compose --project-directory $ROOT -f $ROOT/docker-compose.yml logs --no-log-prefix dsh"

DSH_UID=1234 DSH_GID=5678 "$ROOT/ddsh" shell >/dev/null
assert_last "compose --project-directory $ROOT -f $ROOT/docker-compose.yml exec --user 1234:5678 dsh sh"

: > "$DOCKER_LOG"
if "$ROOT/ddsh" > "$TMP/missing.out" 2>&1; then
  fail 'missing command succeeded'
fi
grep -q 'Usage' "$TMP/missing.out" || fail 'missing command did not show usage'
assert_no_docker

if "$ROOT/ddsh" unknown > "$TMP/unknown.out" 2>&1; then
  fail 'unknown command succeeded'
fi
grep -q 'Usage' "$TMP/unknown.out" || fail 'unknown command did not show usage'
assert_no_docker

: > "$DOCKER_LOG"
DSH_UID=1234 DSH_GID=5678 "$ROOT/ddsh" add plugin @example/plugin >/dev/null
assert_line 1 "compose --project-directory $ROOT -f $ROOT/docker-compose.yml exec --user 1234:5678 dsh pnpm --config.verify-deps-before-run=false dsh plugin --profile web add @example/plugin"
assert_last "compose --project-directory $ROOT -f $ROOT/docker-compose.yml restart dsh"
[ "$(wc -l < "$DOCKER_LOG")" -eq 2 ] || fail 'add plugin did not restart exactly once'

: > "$DOCKER_LOG"
DSH_UID=1234 DSH_GID=5678 "$ROOT/ddsh" remove plugin @example/plugin >/dev/null
assert_line 1 "compose --project-directory $ROOT -f $ROOT/docker-compose.yml exec --user 1234:5678 dsh pnpm --config.verify-deps-before-run=false dsh plugin --profile web remove @example/plugin"
assert_last "compose --project-directory $ROOT -f $ROOT/docker-compose.yml restart dsh"
[ "$(wc -l < "$DOCKER_LOG")" -eq 2 ] || fail 'remove plugin did not restart exactly once'

: > "$DOCKER_LOG"
DSH_UID=1234 DSH_GID=5678 "$ROOT/ddsh" list plugins >/dev/null
assert_last "compose --project-directory $ROOT -f $ROOT/docker-compose.yml exec --user 1234:5678 dsh pnpm --config.verify-deps-before-run=false dsh plugin --profile web list --depth=0"

: > "$DOCKER_LOG"
"$ROOT/ddsh" add plugin "$ROOT/tests/fixtures/dsh-bundle" >/dev/null
assert_line 1 "compose --project-directory $ROOT -f $ROOT/docker-compose.yml exec --user 1000:1000 dsh pnpm --config.verify-deps-before-run=false dsh plugin --profile web add /workspace/tests/fixtures/dsh-bundle"
assert_last "compose --project-directory $ROOT -f $ROOT/docker-compose.yml restart dsh"

: > "$DOCKER_LOG"
(
  cd "$ROOT"
  "$ROOT/ddsh" add plugin tests/fixtures/dsh-bundle >/dev/null
)
assert_line 1 "compose --project-directory $ROOT -f $ROOT/docker-compose.yml exec --user 1000:1000 dsh pnpm --config.verify-deps-before-run=false dsh plugin --profile web add /workspace/tests/fixtures/dsh-bundle"
assert_last "compose --project-directory $ROOT -f $ROOT/docker-compose.yml restart dsh"

: > "$DOCKER_LOG"
(
  cd "$ROOT/tests"
  "$ROOT/ddsh" add plugin ./fixtures/dsh-bundle >/dev/null
)
assert_line 1 "compose --project-directory $ROOT -f $ROOT/docker-compose.yml exec --user 1000:1000 dsh pnpm --config.verify-deps-before-run=false dsh plugin --profile web add /workspace/tests/fixtures/dsh-bundle"
assert_last "compose --project-directory $ROOT -f $ROOT/docker-compose.yml restart dsh"

mkdir -p "$TMP/env-project" "$TMP/workspace/plugin"
cp "$ROOT/ddsh" "$TMP/env-project/ddsh"
cp "$ROOT/docker-compose.yml" "$TMP/env-project/docker-compose.yml"
chmod +x "$TMP/env-project/ddsh"
cat > "$TMP/env-project/.env" <<EOF
DSH_UID=1111
DSH_UID = "2222" # last wins
export DSH_GID = '3333' # comment
WORKSPACE_PATH="$TMP/workspace"
EOF
: > "$DOCKER_LOG"
(
  unset DSH_UID DSH_GID WORKSPACE_PATH
  cd "$TMP/workspace"
  "$TMP/env-project/ddsh" add plugin plugin >/dev/null
)
assert_line 1 "compose --project-directory $TMP/env-project -f $TMP/env-project/docker-compose.yml exec --user 2222:3333 dsh pnpm --config.verify-deps-before-run=false dsh plugin --profile web add /workspace/plugin"
assert_last "compose --project-directory $TMP/env-project -f $TMP/env-project/docker-compose.yml restart dsh"

mkdir -p "$TMP/outside"
: > "$DOCKER_LOG"
if (
  cd "$TMP"
  "$ROOT/ddsh" add plugin outside > "$TMP/outside-path.out" 2>&1
); then
  fail 'outside-workspace plugin path succeeded'
fi
grep -q 'workspace' "$TMP/outside-path.out" || fail 'outside-workspace path did not explain the workspace requirement'
assert_no_docker

: > "$DOCKER_LOG"
if "$ROOT/ddsh" add plugin > "$TMP/plugin-missing.out" 2>&1; then
  fail 'add plugin without a package succeeded'
fi
grep -q 'Usage' "$TMP/plugin-missing.out" || fail 'add plugin missing argument did not show usage'
assert_no_docker

: > "$DOCKER_LOG"
if "$ROOT/ddsh" remove plugin > "$TMP/remove-missing.out" 2>&1; then
  fail 'remove plugin without a package succeeded'
fi
grep -q 'Usage' "$TMP/remove-missing.out" || fail 'remove plugin missing argument did not show usage'
assert_no_docker

export FAKE_CONTAINER_ID=fake-container
export FAKE_STARTED_AT=2026-12-28T00:00:00Z
export FAKE_OLD_LOGS='dsh web: http://old.example/?token=oldtoken'
export FAKE_CURRENT_LOGS='dsh web: http://current.example/?token=currenttoken
dsh web: http://current.example:3081/?token=latesttoken&foo=bar'

: > "$DOCKER_LOG"
token=$("$ROOT/ddsh" view token)
[ "$token" = latesttoken ] || fail "expected latest fake token, got [$token]"
assert_line 1 "compose --project-directory $ROOT -f $ROOT/docker-compose.yml ps -q dsh"
assert_line 2 "inspect --format {{.State.StartedAt}} fake-container"
assert_last "compose --project-directory $ROOT -f $ROOT/docker-compose.yml logs --no-log-prefix --since $FAKE_STARTED_AT dsh"

: > "$DOCKER_LOG"
url=$("$ROOT/ddsh" view url)
[ "$url" = 'http://current.example:3081/?token=latesttoken&foo=bar' ] || fail "expected complete fake URL, got [$url]"
assert_last "compose --project-directory $ROOT -f $ROOT/docker-compose.yml logs --no-log-prefix --since $FAKE_STARTED_AT dsh"

export FAKE_CURRENT_LOGS='dsh web: listening on 127.0.0.1'
export FAKE_OLD_LOGS='dsh web: http://old.example/?token=staletoken'
: > "$DOCKER_LOG"
if "$ROOT/ddsh" view token > "$TMP/no-current.out" 2>&1; then
  fail 'view token succeeded without a current startup entry'
fi
grep -q 'ddsh restart' "$TMP/no-current.out" || fail 'missing-token error does not suggest restart'
if grep -q 'staletoken' "$TMP/no-current.out"; then
  fail 'missing-token error leaked a stale token'
fi

export FAKE_OLD_LOGS='dsh web: http://logs.example/?token=fakelogtoken'
: > "$DOCKER_LOG"
"$ROOT/ddsh" logs > "$TMP/redacted-logs.out"
grep -q '<redacted>' "$TMP/redacted-logs.out" || fail 'logs did not redact the token'
if grep -q 'fakelogtoken' "$TMP/redacted-logs.out"; then
  fail 'logs leaked a fake token'
fi

export FAKE_LOGS_FAIL=1
: > "$DOCKER_LOG"
if "$ROOT/ddsh" view token > "$TMP/log-failure.out" 2>&1; then
  fail 'view token succeeded when Docker logs failed'
fi
grep -q 'Unable to read' "$TMP/log-failure.out" || fail 'Docker log failure was masked as a missing startup entry'
if "$ROOT/ddsh" logs > "$TMP/logs-failure.out" 2>&1; then
  fail 'logs succeeded when Docker logs failed'
fi
unset FAKE_LOGS_FAIL

export FAKE_LOG_STREAM='CURRENT|dsh web: http://current.example/?token=currenttoken
CURRENT|dsh web: http://current.example:3081/?token=latesttoken&foo=bar
OLD|dsh web: http://old.example/?token=oldtoken'
: > "$DOCKER_LOG"
token=$("$ROOT/ddsh" view token)
[ "$token" = latesttoken ] || fail "mixed log stream selected the wrong token: [$token]"
unset FAKE_LOG_STREAM

mkdir -p "$TMP/no-realpath-project" "$TMP/no-realpath-bin" "$TMP/outside"
cp "$ROOT/ddsh" "$TMP/no-realpath-project/ddsh"
cp "$ROOT/docker-compose.yml" "$TMP/no-realpath-project/docker-compose.yml"
chmod +x "$TMP/no-realpath-project/ddsh"
ln -s "$(command -v dirname)" "$TMP/no-realpath-bin/dirname"
cp "$TMP/bin/docker" "$TMP/no-realpath-bin/docker"
chmod +x "$TMP/no-realpath-bin/docker"
: > "$DOCKER_LOG"
if PATH="$TMP/no-realpath-bin" "$TMP/no-realpath-project/ddsh" add plugin "$TMP/no-realpath-project/../outside/plugin" > "$TMP/no-realpath.out" 2>&1; then
  fail 'path traversal succeeded without realpath'
fi
grep -q 'workspace' "$TMP/no-realpath.out" || fail 'no-realpath failure did not explain the workspace requirement'
assert_no_docker

printf 'PASS: ddsh CLI skeleton, plugin, and token tests\n'
