# Helvilette Othela Roadmap

This document defines the capability roadmap for **Helvilette Othela** (**Othela**).
Per [AGENTS.md](AGENTS.md), every ratified RFC or HIP enters `ROADMAP.md` first with a phase and a target version, then moves into artifact-grouped tasks in [BACKLOG.md](BACKLOG.md).

Active architecture specification: [HIP-0001](docs/reference/hips/HIP-0001.md) (Portainer Edge Architecture, Two-Layer Trust, and Verification Gates).

---

## Phase Overview

| Phase | Target Version | Capability | Source | Exit Gate |
|---|---|---|---|---|
| **Phase 0.5** | `v0.2.0-spec` *(Completed)* | Governance setup (`HIP-0001`, `ROADMAP.md`, `BACKLOG.md`, Diátaxis `docs/`) and formal verification of the Agent ↔ Control Plane state machine in `specs/` | [HIP-0001](docs/reference/hips/HIP-0001.md) | `edda check` verifies all distributed safety invariants (`84` + `666` states across 3 nodes, 0 violations) |
| **Phase 1** | `v0.3.0` | Standalone Agent safety core: `--check --diff` before apply, sticky local `halt` on disk, SSH commit signature check (`allowedSigners`), interrupted-run preservation, `<hostname>.yml` fallback, and pinned Ansible matrix | [ADR-0008](docs/reference/adrs/ADR-0008.md), [HIP-0001](docs/reference/hips/HIP-0001.md) | `make test`, `go test -race`, and systemd container E2E safety specs pass |
| **Phase 1.5** | `v0.4.0` | Portainer-Edge thin Control Plane: remove `v0` `fleetsync` and `types.Job` dispatch; add SQLite Inventory, Assignment, and Status; add `POST /v1/enroll` and `POST /v1/checkin`; add local Unix socket operator CLI; add MiG-21 fail-open disk cache on Agent | [HIP-0001](docs/reference/hips/HIP-0001.md) | Tier 1 unit/contract tests + Tier 2 chaos E2E + Tier 3 owner validation on 2 to 3 real VMs |
| **Phase 2** | `v1.0.0-beta.1` | Node introspection CLI (`status`, `plan`, `config`, `explain`, `footprint`, `logs`, `uninstall`), systemd health probes with opt-in remediation, structured run records v1, and complete Diátaxis tutorials/how-to/reference cards | [ADR-0008](docs/reference/adrs/ADR-0008.md), [HIP-0001](docs/reference/hips/HIP-0001.md) | An external operator installs, uses, and recovers Othela without author help |
| **Phase 3** | `v1.1.0+` | Multi-node ordered workflows, remote admin authentication middleware, and optional Web UI built with Naughtian's Aurora System (Edition 1: Lapis Lazuli) | [HIP-0001](docs/reference/hips/HIP-0001.md) | `k3s-ansible` fleet rollout and 74-minute Concorde high-load test pass |

---

## Capability Details by Version

### `v0.2.0-spec` — Phase 0.5: Formal Verification & Documentation Governance *(Completed)*

1. **Ratify HIP-0001 and Diátaxis documentation structure:** Organized `docs/` into `tutorials/`, `how-to/`, `reference/`, and `explanation/`.
2. **Formal state-machine verification ([specs/](specs/)):** Verified `othela_agent_safety.hcl` (`84` states) and 3-node `othela_edge_checkin.hcl` (`666` states) with `naughtian-edda` (TLC), surfacing and fixing canary fail-open and stale-lease reclamation edge cases before Phase 1.5 implementation.

### `v0.3.0` — Phase 1: Agent Safety Core

1. **Check before apply:** Run `ansible-playbook --check --diff` before every `apply: auto` execution; abort before host mutation if check fails.
2. **Interrupted-run record preservation:** Retain the `Failed (Interrupted)` summary when re-running a commit after a crash or power loss.
3. **Sticky local halt (`halt.json`):** Add `agent halt --category --reason` and `agent resume` commands backed by an atomic disk record that never expires automatically.
4. **SSH commit signature verification:** Require an `allowedSignersFile` with at least two SSH public keys before executing any `apply: auto` playbook.
5. **Playbook fallback and Ansible compatibility floor:** Support `<fqdn>.yml`, `<hostname>.yml`, and `local.yml` in `plan` mode when `helvilette.yml` is absent; pin Ansible in distributable artifacts and record the executed Ansible version.

### `v0.4.0` — Phase 1.5: Portainer-Edge Thin Control Plane

1. **Remove `v0` Kubernetes-clone server code:** Delete `fleetsync.go`, `pkg/playbook/`, `v1alpha1` server matching, `--fleet-repo`, and `types.Job` endpoints.
2. **SQLite Inventory, Assignment, and Status store:** Store hashed enroll tokens, hashed node tokens, groups (`repo_url`, `branch`, `max_concurrent`, `halted`), and node status reports in `state.db`.
3. **Agent enrollment and check-in API:** Expose `POST /v1/enroll` and `POST /v1/checkin` (`proceed`, `wait`, `halt`).
4. **Unix socket Admin API and operator CLI:** Expose operator commands (`token create`, `group set`, `node list`, `halt`, `resume`) over `/var/lib/helvilette/othela/admin.sock` (`0600`) using standard HTTP handlers so Phase 3 Web UI can attach without handler rewrites.
5. **Agent Edge Check-in and MiG-21 disk cache:** Add optional `serverURL` and `enrollToken` to the agent, cache assignments atomically on disk, fail open on control plane timeout, and persist received `halt` directives to `halt.json`.
6. **Chaos E2E and Real-VM verification:** Automated systemd container fault-injection tests plus manual validation on 2 to 3 real virtual machines.

### `v1.0.0-beta.1` — Phase 2: Operator Introspection, Probes, and Public Beta

1. **Local operator CLI:** `status`, `plan`, `config`, `explain <playbook>`, `footprint`, `logs <run>`, and `uninstall`.
2. **Health probes and opt-in remediation:** Systemd service liveness probes (HTTP, TCP, exec) with bounded backoff and signed opt-in remediation playbooks.
3. **Run record v1 and safeguards:** Versioned JSON run records, managed-file marker lines, login banner, and `ansible-pull` scouting comparison matrix.
4. **Public Beta documentation:** Complete Diátaxis tutorials, 2 a.m. incident rescue how-to guides, and `helvilette.yml` reference cards.

### `v1.1.0+` — Phase 3: Multi-Node Orchestration and Aurora Web UI

1. **Ordered multi-node rollouts:** Rolling update gate conditions across node groups and NAT-friendly coordination.
2. **Remote Admin Auth & Web UI:** Wrap the existing Admin `http.Handler` with authentication middleware and attach a Web UI built with Naughtian's Aurora System (Edition 1: Lapis Lazuli).

---

## Free and Paid Boundary

Rule: Any feature that a lone operator needs to survive an incident stays free under Apache-2.0 forever.

| Free Forever (Apache-2.0) | Commercial Enterprise Scope (Separate Repository) |
|---|---|
| Complete Othela Agent and all local node commands | Multi-team RBAC |
| Thin Othela control plane (Inventory, Assignment, Status, fleet map, and fleet halt) | SSO, LDAP, and enterprise OIDC directories |
| Rollback, sticky halt with reasons, and local immutable audit records | Third-party audit certification packs (FIPS 140, SOC 2, ISO 27001) |
| Open API and full data export | Multi-site / multi-tenant federation |
