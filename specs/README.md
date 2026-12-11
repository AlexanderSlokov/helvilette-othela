# Formal Specifications (`specs/`)

This directory holds the formal state-machine specifications for **Helvilette Othela** ([HIP-0001](../docs/reference/hips/HIP-0001.md)), written in [Naughtian Edda](https://github.com/AlexanderSlokov/naughtian-edda) HCL and model-checked with TLC.

## Specifications

| File | Scope | Verified Invariants |
|---|---|---|
| [othela_agent_safety.hcl](othela_agent_safety.hcl) | Single-node Othela Agent lifecycle under `kill -9` crashes, unsigned commits, check failures, and sticky `halt.json` | 1. A halted agent does not apply playbooks.<br/>2. Auto-apply does not run before `--check --diff` passes.<br/>3. Auto-apply does not run an unsigned commit.<br/>4. An interrupted apply is recorded before a commit completes. |
| [othela_edge_checkin.hcl](othela_edge_checkin.hcl) | Multi-node Agent ↔ Control Plane protocol (`POST /v1/checkin`), server outages, sticky halt across server death, two-layer trust, and canary `max_concurrent` rollout gate | 1. At most one node applies a new commit when a canary gate is active.<br/>2. Nodes do not apply while halted on disk even when the server is down.<br/>3. Nodes do not auto-apply an unsigned commit assigned by the server. |

## Run Verification

Install `edda` and run `edda check` on each specification:

```bash
edda check specs/othela_agent_safety.hcl
edda check specs/othela_edge_checkin.hcl
```
