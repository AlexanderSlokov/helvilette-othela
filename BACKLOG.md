# Helvilette Othela Backlog

Official task plan for maintainers and AI agents working on **Helvilette Othela** (**Othela**).

All tasks derive from [ROADMAP.md](ROADMAP.md) and [HIP-0001](docs/reference/hips/HIP-0001.md).
Per [AGENTS.md](AGENTS.md), tasks are grouped by the artifact they modify. Each task states its target files, task dependencies, GitHub issue (when one exists), and goal condition.

Archived pre-overhaul backlog: [backlog_v0_othela_first.md](docs/reference/archive/plans/backlog_v0_othela_first.md).
Formal state-machine specifications verified in Phase 0.5: [specs/README.md](specs/README.md).

---

## Artifact Group 1: Git & Shared Types (`pkg/git`, `pkg/types`) — Target `v0.3.0` & `v0.4.0`

### `TASK-GIT-01`: Fix repository clone log message and clean untracked checkout files
- **Status:** `[ ]` Pending
- **Files:** `pkg/git/clone.go`, `pkg/git/clone_test.go`
- **Depends on:** None
- **Issue:** [#43](https://github.com/AlexanderSlokov/helvilette-othela/issues/43)
- **Goal condition:** `EnsureRepo` logs `"repository cloned"` instead of `"fleet cache cloned"`, removes untracked files on reset so a deleted `helvilette.yml` cannot persist, and passes `go test -race ./pkg/git/...`.

### `TASK-GIT-02`: SSH commit signature verification helper
- **Status:** `[ ]` Pending
- **Files:** `pkg/git/verify.go`, `pkg/git/verify_test.go`
- **Depends on:** None
- **Issue:** [#43](https://github.com/AlexanderSlokov/helvilette-othela/issues/43)
- **Goal condition:** `VerifyCommitSSH(repoDir, allowedSignersFile string)` counts non-comment signer entries (rejecting files with fewer than 2 keys) and verifies `HEAD` using `git -c gpg.format=ssh -c gpg.ssh.allowedSignersFile=<path> verify-commit HEAD`. Unit tests cover valid signature, untrusted key, unsigned commit, and fewer than 2 allowed signers.

### `TASK-TYPES-01`: Preserve interrupted run record in `NodeStatus`
- **Status:** `[ ]` Pending
- **Files:** `pkg/types/types.go`
- **Depends on:** None
- **Issue:** [#43](https://github.com/AlexanderSlokov/helvilette-othela/issues/43)
- **Goal condition:** `types.NodeStatus` includes `AnsibleVersion string` (`json:"ansible_version,omitempty"`) and `PreviousInterrupted *NodeStatus` (`json:"previous_interrupted,omitempty"`) so re-running after a crash does not erase the `Failed (Interrupted)` record.

### `TASK-TYPES-02`: Replace `types.Job` with HIP-0001 enrollment and checkin wire types
- **Status:** `[ ]` Pending
- **Files:** `pkg/types/types.go`
- **Depends on:** `TASK-TYPES-01`
- **Issue:** None ([HIP-0001](docs/reference/hips/HIP-0001.md))
- **Goal condition:** Remove `types.Job`; define `Directive` (`proceed`, `wait`, `halt`), `EnrollRequest`, `EnrollResponse`, `CheckinRequest`, and `CheckinResponse` (including `MaxConcurrent int` so the agent caches whether the group is canary-gated) matching HIP-0001 Section 3.2.

---

## Artifact Group 2: Othela Agent (`cmd/agent`, `build/agent`) — Target `v0.3.0` & `v0.4.0`

### `TASK-AGENT-01`: Run `--check --diff` before every `apply: auto` playbook
- **Status:** `[ ]` Pending
- **Files:** `cmd/agent/executor.go`, `cmd/agent/executor_test.go`, `cmd/agent/cycle_test.go`
- **Depends on:** None
- **Issue:** [#43](https://github.com/AlexanderSlokov/helvilette-othela/issues/43)
- **Goal condition:** When `mode == manifest.ApplyAuto`, `ansibleRunner.Run` executes `--check --diff` first and runs the mutating apply pass only if check exits 0. On check failure, the host is untouched, check output is saved to `<workspace>/runs/<name>.json`, and unit tests verify both passes.

### `TASK-AGENT-02`: Keep interrupted run evidence across crash recovery
- **Status:** `[ ]` Pending
- **Files:** `cmd/agent/agent.go`, `cmd/agent/cycle.go`, `cmd/agent/agent_test.go`
- **Depends on:** `TASK-TYPES-01`
- **Issue:** [#43](https://github.com/AlexanderSlokov/helvilette-othela/issues/43)
- **Goal condition:** When `recoverInterruptedRun` detects `InProgress`, the subsequent recovery run attaches the `Failed (Interrupted)` snapshot to `NodeStatus.PreviousInterrupted` in `last_run_summary.json`.

### `TASK-AGENT-03`: Sticky local `halt.json` and `agent halt` / `agent resume` subcommands
- **Status:** `[ ]` Pending
- **Files:** `cmd/agent/halt.go`, `cmd/agent/halt_test.go`, `cmd/agent/cycle.go`, `cmd/agent/main.go`
- **Depends on:** None
- **Issue:** None ([HIP-0001](docs/reference/hips/HIP-0001.md))
- **Goal condition:** `agent halt --category=<maintenance|incident|infra|experiment|other> --reason=<text>` writes `<workspace>/halt.json` atomically (`0600`); `agent resume` removes it. While `halt.json` exists, `runCycle()` logs a `WARN` entry to journald naming the reason and timestamp and executes no playbooks.

### `TASK-AGENT-04`: Enforce SSH commit signing for `apply: auto`
- **Status:** `[ ]` Pending
- **Files:** `cmd/agent/config.go`, `cmd/agent/config_layers.go`, `cmd/agent/config_test.go`, `cmd/agent/cycle.go`, `cmd/agent/cycle_test.go`
- **Depends on:** `TASK-GIT-02`
- **Issue:** [#43](https://github.com/AlexanderSlokov/helvilette-othela/issues/43)
- **Goal condition:** Add `allowedSignersFile` (`ALLOWED_SIGNERS_FILE` / `--allowed-signers-file`). Before running any `apply: auto` selection, verify the commit with `pkg/git.VerifyCommitSSH`. Reject unsigned/untrusted commits or signer files with `< 2` keys, keep previous host state, and record the rejected SHA and reason in `last_run_summary.json`.

### `TASK-AGENT-05`: Fallback playbook selection without `helvilette.yml` and pinned Ansible version reporting
- **Status:** `[ ]` Pending
- **Files:** `cmd/agent/cycle.go`, `cmd/agent/cycle_test.go`, `cmd/agent/executor.go`, `build/agent/Dockerfile`
- **Depends on:** `TASK-TYPES-01`
- **Issue:** [#43](https://github.com/AlexanderSlokov/helvilette-othela/issues/43)
- **Goal condition:** When root `helvilette.yml` does not exist, select the first existing file among `<fqdn>.yml`, `<hostname>.yml`, and `local.yml` in `plan` (`--check --diff`) mode. Pin the Ansible version in `build/agent/Dockerfile` and populate `NodeStatus.AnsibleVersion` on every run.

### `TASK-AGENT-06`: Edge enrollment, `/v1/checkin` client, and MiG-21 fail-open disk cache
- **Status:** `[ ]` Pending
- **Files:** `cmd/agent/checkin.go`, `cmd/agent/checkin_test.go`, `cmd/agent/config.go`, `cmd/agent/config_layers.go`, `cmd/agent/cycle.go`, `cmd/agent/executor.go`
- **Depends on:** `TASK-TYPES-02`, `TASK-AGENT-03`, `TASK-CP-02`
- **Issue:** None ([HIP-0001](docs/reference/hips/HIP-0001.md))
- **Goal condition:** Add `serverURL`, `enrollToken`, and `applyTimeout` (strictly less than `serverSlotLeaseTTL`) to `configSettings`; accept `repoURL`, `serverURL`, or cached `<workspace>/assignment_cache.json` at startup. Enroll once when `node_credentials.json` is absent; call `POST /v1/checkin` (`5s` timeout) each cycle; persist `halt` directives to `halt.json`; on timeout/5xx, fail open on new signed commits when cached `max_concurrent == 0`, and hold new unapproved commits while continuing drift checks on the last approved commit when `max_concurrent > 0` (proven in `specs/othela_edge_checkin.hcl`).

---

## Artifact Group 3: Storage Layer (`pkg/storage`) — Target `v0.4.0`

### `TASK-STORE-01`: Extend `SQLiteStore` and `MemoryStore` for Inventory, Assignment, Leases, and Token Hashes
- **Status:** `[ ]` Pending
- **Files:** `pkg/storage/storage.go`, `pkg/storage/sqlite.go`, `pkg/storage/sqlite_test.go`, `pkg/storage/memory.go`, `pkg/storage/memory_test.go`
- **Depends on:** `TASK-TYPES-02`
- **Issue:** None ([HIP-0001](docs/reference/hips/HIP-0001.md))
- **Goal condition:** Add SQLite tables and store methods for `enroll_tokens` (SHA-256 hash, target group, usage audit), `groups` (`group_name`, `repo_url`, `branch`, `max_concurrent`, `halted`, `halt_reason`), and node token hashes, halt state, and `lease_expires_at` on `nodes`. Count active canary slots directly from unexpired `lease_expires_at` rows (never store a separate free-slot counter) and clear existing leases when `max_concurrent` changes (proven in `specs/othela_edge_checkin.hcl`). Plaintext tokens are never persisted. All unit tests pass with `-race`.

---

## Artifact Group 4: Othela Control Plane & Unused `v0` Packages (`cmd/othela`, `pkg/playbook`, `pkg/manifest`) — Target `v0.4.0`

### `TASK-CP-01`: Delete `v0` fleet-sync, `pkg/playbook`, and `v1alpha1` server matching code
- **Status:** `[ ]` Pending
- **Files:** `cmd/othela/fleetsync.go` (delete), `cmd/othela/fleetsync_test.go` (delete), `pkg/playbook/*` (delete), `pkg/manifest/parser.go` (delete if unused), `pkg/manifest/validation.go` (delete if unused), `tests/fixtures/fleet/*` (delete)
- **Depends on:** `TASK-STORE-01`
- **Issue:** None ([HIP-0001](docs/reference/hips/HIP-0001.md))
- **Goal condition:** Control plane has zero dependency on `pkg/git` or `go-git`, `--fleet-repo` / `--fleet-branch` / `--fleet-sync-interval` are removed, and `v1alpha2` remains the single manifest parser in `pkg/manifest`.

### `TASK-CP-02`: Implement `POST /v1/enroll` and `POST /v1/checkin` HTTP server
- **Status:** `[ ]` Pending
- **Files:** `cmd/othela/server.go`, `cmd/othela/server_test.go`, `cmd/othela/main.go`, `cmd/othela/flags_test.go`
- **Depends on:** `TASK-CP-01`, `TASK-STORE-01`
- **Issue:** None ([HIP-0001](docs/reference/hips/HIP-0001.md))
- **Goal condition:** Public HTTP server exposes only `POST /v1/enroll`, `POST /v1/checkin`, `GET /healthz`, and `GET /readyz`. Evaluates node/group/fleet halt and `max_concurrent` rollout gates accurately under concurrent requests (`go test -race ./cmd/othela/...`).

### `TASK-CP-03`: Implement Unix socket Admin HTTP API and `othela` operator CLI subcommands
- **Status:** `[ ]` Pending
- **Files:** `cmd/othela/admin.go`, `cmd/othela/admin_test.go`, `cmd/othela/cli.go`, `cmd/othela/main.go`
- **Depends on:** `TASK-CP-02`
- **Issue:** None ([HIP-0001](docs/reference/hips/HIP-0001.md))
- **Goal condition:** Serve admin `http.Handler` on `/var/lib/helvilette/othela/admin.sock` (`0600`) and provide CLI subcommands: `othela token create`, `othela group set`, `othela node list`, `othela halt`, and `othela resume`.

---

## Artifact Group 5: End-to-End & Fault-Injection Suite (`tests/e2e`, `e2e.compose.yml`) — Target `v0.4.0`

### `TASK-E2E-01`: Rewrite systemd E2E suite for Portainer-Edge flow and 4 chaos scenarios
- **Status:** `[ ]` Pending
- **Files:** `e2e.compose.yml`, `tests/images/node/helvilette-othela.service`, `tests/images/node/helvilette-agent.service`, `tests/images/gitserver/bake-repos.sh`, `tests/e2e/gitops_test.go`
- **Depends on:** `TASK-AGENT-04`, `TASK-AGENT-06`, `TASK-CP-03`
- **Issue:** None ([HIP-0001](docs/reference/hips/HIP-0001.md))
- **Goal condition:** `make e2e` passes all four chaos scenarios on systemd containers:
  1. Zero-SSH `{serverURL, enrollToken}` bootstrap and Day-2 group reassignment via `othela group set`.
  2. `systemctl stop helvilette-othela` + new signed commit → agent fails open and applies cached repo.
  3. `othela halt --all` → agent persists `halt.json` → `systemctl stop helvilette-othela` → new signed commit is NOT applied.
  4. `kill -9` mid-apply recovers cleanly with `PreviousInterrupted` preserved, and an unsigned commit to an `apply: auto` playbook is rejected.

---

## Artifact Group 6: Phase 2 Backlog Items (`v1.0.0-beta.1`, Deferred Until `v0.4.0` VM Gate Passes)

- **`TASK-CLI-01` (`cmd/agent`):** Local operator commands (`status`, `plan`, `config`, `explain <playbook>`, `footprint`, `logs <run>`, `uninstall`).
- **`TASK-PROBE-01` (`pkg/manifest`, `cmd/agent`):** `probes` section in `helvilette.yml` (`v1alpha2`), systemd HTTP/TCP/exec liveness probes, bounded backoff, and signed opt-in remediation playbooks.
- **`TASK-REC-01` (`cmd/agent`):** Versioned run record format v1, Ansible JSON-line task callback, managed-file marker comments, and SSH login banner.
- **`TASK-DOCS-01` (`docs/`):** Populate Diátaxis `docs/tutorials/`, `docs/how-to/` (2 a.m. halt/rescue guide, key rotation, Molecule testing), and `docs/reference/` (`helvilette.yml` directive cards and `ansible-pull` scouting table).

---

## Open Technical Debt

- **`TASK-DEBT-01` (`cmd/othela`, `pkg/log`, `pkg/storage`, `Makefile`, `tests/images/node/*.service`):** Remove remaining internal ADR/issue citations from code comments and unit files so comments explain their reasoning in place per `AGENTS.md`.
- **`TASK-DEBT-02` (`Makefile`, `.github/workflows`):** Add `-race` to `make test` and configure CI layer caching and `timeout-minutes` for `make e2e` (Issue #24).
- **`TASK-DEBT-03` (`pkg/git`, `cmd/agent`):** Support private Git repository credentials (deploy key or token file on node).
