# SDD ledger — plan: docs/superpowers/plans/2026-12-28-ddsh-cli.md

Setup: Ruling: the project is not a Git repository and the approved plan forbids commits — use the current project directory as the execution workspace and this manual ledger; no worktree or commit is possible — cost if wrong: review history is less structured, but no source history is lost.

Pre-flight: Task 1 produces compose/run_dsh/restart_service consumed by Tasks 2 and 3; Task 2 consumes those helpers and Task 3 consumes compose. Interfaces are consistent with the plan; no conflicting producer/consumer signatures found.

Task 1: complete (no commits; non-Git workspace). Tests: `sh tests/test_container_config.sh && sh -n ddsh && sh tests/test_ddsh_cli.sh` → PASS. RED was `ddsh: not found` (exit 127); GREEN passed all fake-Docker assertions.

Task 2: complete (no commits; non-Git workspace). Tests: `sh tests/test_container_config.sh && sh -n ddsh && sh tests/test_ddsh_cli.sh` → PASS. RED was usage/exit 2 for missing plugin dispatch; GREEN passed package, local-path, restart, list, UID/GID, and missing-argument assertions.

Task 3: complete (no commits; non-Git workspace). Tests: `sh tests/test_container_config.sh && sh -n ddsh && sh tests/test_ddsh_cli.sh` → PASS. RED was usage/exit 2 for missing view dispatch; GREEN passed current-start filtering, latest fake token/URL, and no-stale-fallback assertions. Test-harness ruling: fake Docker patterns must account for Compose global arguments; production extraction remains based on `ps -q`, `State.StartedAt`, and `logs --since`.

Final review: fresh subagent 85717e92-b62a-478b-8e3b-4ed783760049; no Critical findings. Important findings: symlink resolution, caller-relative/workspace-aware plugin paths, dotenv UID/GID parsing, masked log failures, and logs credential policy. Verification evidence was not visible to the fresh reviewer; it will be recorded after the fix pass.

Final: Ruling: support the documented symlink on the Linux target using readlink and physical project-directory resolution — the README/spec promise it — cost if wrong: a non-Linux platform without readlink needs a fallback or removal of the claim.
Final: Ruling: resolve plugin paths against the caller cwd and map only paths inside the actual WORKSPACE_PATH to /workspace; reject outside paths instead of passing unusable host paths — cost if wrong: valid external plugin sources need an explicit mount.
Final: Ruling: parse the common dotenv forms (whitespace, export, quotes, inline comments, duplicate keys) with environment precedence; do not reject UID/GID 0 because the existing configuration explicitly permits custom IDs — cost if wrong: unusual dotenv syntax may need Compose-native parsing.
Final: Ruling: capture logs before parsing so Docker failures are not masked, and redact token values from ddsh logs to honor the credential constraint — cost if wrong: raw logs require a separate explicit operator command.
Final: minor (deferred): lifecycle commands currently ignore extra arguments; down -v is not forwarded, so there is no volume-deletion bug, but invalid-argument UX can be improved later.

Final: Ruling: the Linux x86_64 target may use the standard utilities already required by the script/tests (`dirname`, `readlink`, `awk`, `sed`, optional `realpath`) without adding packages; plan and spec wording was clarified — cost if wrong: a strictly builtin-only POSIX environment would need a different implementation.

Review fix pass: symlink RED was project dir `/tmp/ddsh-cli-test...` instead of the real root; GREEN passed. Bare-relative path RED passed the bare path to Docker; GREEN passed caller-relative and workspace mapping. Dotenv parser initially had an awk shell-quoting error (`unexpected newline or end of string`); fixed with `sprintf("%c", 39)` and GREEN passed quoted/export/whitespace/duplicate/comment cases. Log redaction RED was `logs did not redact the token`; GREEN passed. Docker log failure and mixed OLD/CURRENT stream tests passed after explicit status capture. Outside-workspace path RED lacked an explanatory error; GREEN passed with a workspace error and no Docker invocation.

Task 4 verification: `sh -n ddsh && sh tests/test_container_config.sh && sh tests/test_ddsh_cli.sh && docker compose config --quiet` → PASS. Real smoke: status/plugins/fixture/token/URL checks passed without printing credentials; after `ddsh restart`, fixture remained listed, a new token was nonempty, URL contained `token=`, and `ddsh logs` did not contain the current token. No `.out` or `.log` artifacts were found in the project.

Final review 2: one Important finding remained — without `realpath`, `canonical_path` returned a raw path and a `..` prefix could bypass the workspace boundary. Added a fake-Docker regression with `realpath` hidden; RED was `path traversal succeeded without realpath`. Changed the fallback to `return 1` (fail closed); existing directories still use `cd`/`pwd -P`. GREEN: `sh -n ddsh && sh tests/test_container_config.sh && sh tests/test_ddsh_cli.sh && docker compose config --quiet` → PASS. Plan/spec now document the fail-closed fallback.

Final real smoke after the no-realpath fix: `ddsh` is executable; `view token` returned nonempty output, `view url` contained `token=`, and `list plugins` still contained `@dsh-containerize/fixture`; no credential or URL was printed.

Final review 3: independent subagent 03369e02-0ba5-4fe4-8e12-6f40343f3afb confirmed the no-realpath bypass is fixed, found no Critical or Important issue in scope, and returned READY TO MERGE: yes. Fresh checks passed: `sh -n ddsh`, `sh tests/test_container_config.sh`, and `sh tests/test_ddsh_cli.sh`.

Task 4: complete. All plan steps checked. Git was initialized after the user's explicit request and linked to `https://github.com/b-iurea/containerize-dsh`; `.env` is excluded through `.gitignore`. Final verification is rerun after this ledger update.

Git update: the user later requested a commit to the existing GitHub repository and confirmed push to `main`; the local repository is linked to `origin`, and the staged change set excludes `.env`.
