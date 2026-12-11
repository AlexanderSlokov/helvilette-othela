# Helvilette Othela — Declarative Continuous Delivery for Ansible Playbooks

> **Repository name:** This repository is **Helvilette Othela** (short name: **Othela**). The short name separates this repository from other Helvilette projects.

> **Status: architecture realignment (Portainer Edge model, upcoming HIP-0001).**
> Removing and freezing the control plane in [ADR-0008](docs/reference/adrs/ADR-0008.md) was a design mistake.
> A standalone agent alone does not provide fleet visibility, multi-node rollout gates, or Day-2 group and repository changes without SSH and Ansible.
> At the same time, copying Kubernetes topology is unnecessary: Kubernetes provides the **reconciliation loop** that Ansible lacks, not a full cluster topology for bare-metal hosts.
> **Portainer Edge** is the reference model for Othela.
> Othela pairs a thin control plane (Inventory, Assignment, and Status in SQLite, with no Git cloning) with an autonomous Edge Agent (one-time `{serverURL, enrollToken}` bootstrap, local disk cache, MiG-21 fail-open operation, and Git commit signing for `apply: auto`).
> We verify this essential complexity with formal methods (such as TLA+ for state invariants), fault-injection E2E tests, and real-VM tests.
> Refer to [ROADMAP.md](ROADMAP.md), [BACKLOG.md](BACKLOG.md), and [HIP-0001](docs/reference/hips/HIP-0001.md) for the ratified architecture and roadmap.

Helvilette Othela (**Othela**) is a declarative GitOps continuous delivery tool for Ansible.
It uses your existing Ansible playbooks to keep the desired state on a fleet of nodes.
Othela provides a lightweight pull-based delivery model for bare-metal servers, virtual machines, and edge devices.

## Why Othela?

Infrastructure teams face two different environments:

- **Tier 1 (~20%):** Organizations that run Kubernetes, ArgoCD, and Flux. Kubernetes reconciliation loops correct configuration drift automatically.
- **Tier 2 (~80%):** Startups, SMBs, universities, government agencies, and homelabs that run 5 to 50 virtual machines on bare metal, Proxmox, or VPS providers. Configuration drift occurs daily, and without Kubernetes, no standard reconciliation loop corrects it.

For Tier 2 teams, a push-based CI/CD pipeline for Ansible creates operational risk and maintenance overhead:

```text
Playbook ready
    │
    ├─► Push to Git
    ├─► Configure GitHub Actions / GitLab CI
    ├─► Store SSH keys in CI secrets
    ├─► Open port 22 (or maintain a bastion host / VPN tunnel)
    ├─► Write CI pipeline YAML that calls ansible-playbook
    ├─► Debug SSH connection failures to target nodes
    │
    ▼
Server configuration state remains uncertain
```

Push-based delivery requires open SSH access and concentrates root SSH keys on laptops or CI runners.
If a laptop or CI server is compromised, an attacker gains access to the entire fleet.

**Othela replaces push-based delivery with a pull-based reconciliation loop:**

```text
Playbook ready
    │
    ├─► Push to Git repository
    ▼
Othela control plane assigns repository and rollout gate
    │
    ▼
Othela Agent checks in → clones Git → runs ansible-playbook → reports status
```

> *"Use SSH once to install Othela. After installation, do not use SSH to run Ansible."*

### Architecture

Othela uses the **Portainer Edge** model for bare-metal and edge fleets.
It keeps the **reconciliation loop** and manifest conventions from Kubernetes.

- **Othela control plane (`cmd/othela`)** is a thin HTTP API, CLI, and SQLite server. It stores only three items: **Inventory** (enrolled nodes, groups, labels, and heartbeats), **Assignment** (group-to-repository mappings and `proceed`/`wait`/`halt` directives), and **Status** (run summaries and diagnostics). It does not clone Git repositories and does not dispatch imperative jobs.
- **Othela Agent (`cmd/agent`)** bootstraps once with `{serverURL, enrollToken}`. It checks in through one thin `POST /v1/checkin` endpoint, caches its assignment and run state on disk, pulls Git directly, and reconciles the host locally. If the control plane is unreachable, the agent continues to run on its cached assignment (MiG-21 fail-open). Any received `halt` command stays on disk until an operator removes it.
- **Two-layer trust boundary:** The control plane manages node identity, assignments, and brakes (`proceed`, `wait`, `halt`). To run `apply: auto` as root, the Git commit must pass signature verification (`allowedSigners` on the node). A compromised control plane cannot inject unverified playbooks.

| Portainer Edge / Kubernetes Concept | Othela Equivalent | Role |
|---|---|---|
| Portainer Server / Edge Groups | **Othela control plane** (`cmd/othela`) | Stores node inventory, group-to-repository assignments, rollout gates, and fleet status |
| Portainer Edge Agent / `kubelet` loop | **Othela Agent** (`cmd/agent`) | Runs on each node, checks in, pulls Git, reconciles locally, and reports status |
| OCI Image | **Ansible Playbook Repository** | Stores the execution logic |
| Container Registry | **Git Server** | Stores versioned playbook repositories |
| `Dockerfile` | **`playbook.yml` + `roles/`** | Defines the host tasks |
| `values.yaml` (Helm) | **`helvilette.yml`** | Defines declarative playbook selection and variables |
| Pod spec / `nodeSelector` | **`nodeGroup` / `nodeSelector`** | Matches playbooks to node labels |
| `livenessProbe` | **`livenessProbe`** | Checks the health of systemd services |
| Container runtime | **Ansible engine** | Executes playbooks on the local host |
| State store | **SQLite / local disk** | Stores control plane state and agent run records |

### Bootstrap Model

Install the Othela Agent once with cloud-init, Packer, or an initial Ansible bootstrap run.
After enrollment, Othela manages all subsequent playbook deliveries without inbound SSH access.

```text
One-time bootstrap:
┌──────────────────────────────────────────┐
│  Install Othela Agent with:              │
│  { serverURL, enrollToken }              │
│                                          │
│  → Agent enrolls with control plane      │
│  → systemd enables and starts the unit   │
│                                          │
│  Inbound SSH is no longer required.      │
└──────────────────────────────────────────┘
```

### Operating System Layer

Othela runs at the Linux and systemd layer, below container runtimes and Kubernetes:

```text
Layer 4:  ┌─ Kubernetes ───────────────────────────┐
          │  Pods, Deployments, Services           │
          │  Cannot self-heal its own host layer   │
Layer 3:  ├─ Container Runtime (containerd) ───────┤
          │  Cannot restart itself                 │
Layer 2:  ├─ systemd ──────────────────────────────┤
          │  kubelet.service, containerd.service   │
          │  etcd.service, kube-apiserver.service  │
Layer 1:  ├─ OS (Linux) ───────────────────────────┤
          │                                        │
          │  Othela Agent runs here as a systemd   │
          │  service and manages the layers above. │
          └────────────────────────────────────────┘
```

Because Othela runs as a systemd service, it can update `kubelet`, restart `kube-apiserver`, and recover host-level services that Kubernetes cannot repair.

### Key Features

- **Pull-based GitOps delivery:** Agents pull playbooks from Git. No inbound SSH access is necessary.
- **Desired-state reconciliation loop:** Continuous drift checks and local convergence at the OS and systemd layer.
- **Lightweight agent:** Single Go binary (~20 MB RAM) that runs on x86_64 and ARM64 devices such as Raspberry Pi.
- **Familiar manifest format:** `helvilette.yml` uses `apiVersion`, `kind`, `metadata`, `spec`, `nodeSelector`, and probe fields.
- **Label-based node targeting:** `nodeSelector` routes playbooks to nodes with matching labels.
- **No vendor lock-in:** Your playbooks stay standard Ansible playbooks in standard Git repositories.
- **Structured reporting:** Agents capture Ansible JSON output, store run records on disk, and report summaries to the control plane.

### Comparison with Existing Tools

| Tool | Comparison with Othela |
|---|---|
| **Puppet** | Uses a pull-based agent model, but requires a custom DSL, Hiera, Facter, and PuppetDB. Othela uses YAML and standard Ansible playbooks. |
| **Ansible AWX / Semaphore UI** | Uses push-based SSH execution and stores SSH keys on a central server. It does not run a continuous local reconciliation loop. |
| **GitHub / GitLab Runner** | Runs imperative CI jobs. Othela maintains convergent desired state on target hosts. |
| **Kubernetes** | Manages containers. Othela manages Linux hosts and systemd services, including Kubernetes node components. |
| **SaltStack** | Replaces Ansible with its own state language. Othela runs your existing Ansible playbooks. |

## Getting Started

### Prerequisites

- **Go** 1.25 or later ([download](https://go.dev/dl/))
- **Ansible** installed on every host that runs the Othela Agent
- **Git** installed on every host that runs the Othela Agent
- **Docker** (optional, required for the E2E test suite and local stack)

### Quick Start: Build from Source

Run these commands to clone the repository and build both binaries:

```bash
# Clone the repository
git clone https://github.com/AlexanderSlokov/helvilette-othela.git
cd helvilette-othela

# Build both binaries
make build

# List the generated binaries in ./bin/
ls bin/
# othela  agent
```

### Declarative Configuration: `helvilette.yml`

Place `helvilette.yml` in your Ansible playbook repository.
The manifest uses Kubernetes-style API fields.

Example (`v1alpha1` legacy format; refer to [ADR-0009](docs/reference/adrs/ADR-0009.md) for the current `v1alpha2` format):

```yaml
apiVersion: helvilette.naughtian.org/v1alpha1
kind: PlaybookDeployment
metadata:
  name: "my-company-edge-proxy-fleet"
  labels:
    app: "nginx-collection"
    version: "1.0.0"

spec:
  repo: "http://git-server:3000/helvilette/nginx-collection.git"
  branch: "main"
  playbook: "playbook.yml"

  nodeGroups:
    - name: "standard-proxies"
      nodeSelector:
        role: "edge-proxy"
      ansible:
        extra_vars:
          nginx_http_port: "80"
          nginx_https_port: "443"
```

Agents with matching labels (for example, `role=edge-proxy`) pull and run the playbook.
Agents without matching labels do not run the playbook.

The loader validates the manifest when it reads the file:
- `apiVersion` and `kind` must match supported values.
- Missing required fields (`metadata.name`, `spec.repo`, `spec.playbook`, or a valid `spec.nodeGroups` entry) cause an error that names the invalid field.
- The loader logs rejected manifests and does not run them.

Refer to [ADR-0002](docs/reference/adrs/ADR-0002.md) for API group conventions.

> **Note:** `spec.vault` and `nodeGroups[].probes` appear in example manifests, but the parser does not enforce them yet. Refer to [BACKLOG.md](BACKLOG.md) for their status.

### Agent Configuration

The Othela Agent resolves configuration in this priority order:

**CLI flags > YAML config file > Environment variables > Defaults**

The YAML config file has higher priority than environment variables (matching `k3s`).
Because the config file is an explicit artifact, ambient environment variables from a systemd unit or container do not silently override it.
Refer to [ADR-0001](docs/reference/adrs/ADR-0001.md) for the full specification.

**Configure with CLI flags:**

```bash
./bin/agent \
  --repo-url=https://git.example.com/org/playbooks.git \
  --branch=main \
  --node-id=node-01 \
  --poll-interval=5s \
  --labels="role=edge-proxy,env=production"
```

**Configure with environment variables:**

```bash
export REPO_URL=https://git.example.com/org/playbooks.git
export REPO_BRANCH=main
export NODE_ID=node-01
export POLL_INTERVAL=5s
export AGENT_LABELS=role=edge-proxy,env=production
./bin/agent
```

**Configure with a YAML file:**

```yaml
# /var/lib/helvilette/agent.yaml
repoURL: "https://git.example.com/org/playbooks.git"
branch: "main"          # optional; empty uses the remote default branch
nodeID: "node-01"
pollInterval: "5s"
workspaceDir: "/var/lib/helvilette/workspace"
labels:
  role: "edge-proxy"
  env: "production"
```

The agent matches config keys strictly and rejects unknown keys at startup.
`othelaURL`, `OTHELA_URL`, and `--othela-url` were removed by [ADR-0008](docs/reference/adrs/ADR-0008.md); the agent rejects configs that set them.
`repoURL` is required in the current standalone build.
An invalid `pollInterval` from any source stops startup and names the source.

Start the agent with the YAML config file:

```bash
./bin/agent --config=/var/lib/helvilette/agent.yaml
```

**Inspect the effective configuration:**

Run `--print-config` to print the resolved values and their sources, then exit without starting the agent:

```console
$ ./bin/agent --config=/var/lib/helvilette/agent.yaml --print-config
repoURL      = https://git.example.com/org/playbooks.git  source=config-file
branch       = main                                       source=config-file
nodeID       = node-01                                    source=config-file
pollInterval = 5s                                         source=default
workspaceDir = /var/lib/helvilette/workspace              source=config-file
labels.owner = sre                                        source=env(AGENT_LABELS)
labels.role  = edge-proxy                                 source=config-file
```

The agent logs the same output at startup under the message `effective configuration`.
Set `HELVILETTE_DEV=1` to switch console logs to a human-readable format.

**Node identity:**

If no source sets `nodeID`, the agent uses the host name.
Set `nodeID` explicitly in production so host name changes do not alter node identity.
If the host name is unavailable, the agent uses `agent-unknown` and logs a warning.

### Current Agent Workflow

In the current build, the agent executes this loop every `pollInterval`:

1. Pull `repoURL` at `branch` into `<workspaceDir>/checkout`.
2. Stop the cycle if the current commit already ran.
3. Read `helvilette.yml` (`v1alpha2`, [ADR-0009](docs/reference/adrs/ADR-0009.md)) from the repository root and select all playbooks whose `nodeGroup` matches the agent labels.
4. Run the selected playbooks in file order with `ansible-playbook`, passing the matched group's `extra_vars` and `vault-password-file`. Playbooks with `apply: auto` change the host; all other playbooks run with `--check --diff`. The first failure stops the remaining playbooks.
5. Write the summary to `<workspaceDir>/last_run_summary.json` and each playbook output to `<workspaceDir>/runs/<name>.json`.

If a crash or power loss interrupts a run, the next startup marks that run as `Failed (Interrupted)` and runs the commit again from the start.
A repository without a root `helvilette.yml` runs nothing yet; fallback to `<hostname>.yml` is tracked in [BACKLOG.md](BACKLOG.md).

## Development Setup

### Method A: Manual Setup on Linux or WSL

Open two terminals to run the control plane and the agent locally.

#### Terminal 1: Othela control plane

Start the control plane on port 8080:

```bash
cd /mnt/e/helvilette-othela
/usr/local/go/bin/go run ./cmd/othela \
  --port=8080 \
  --fleet-repo=https://git.example.com/org/fleet.git \
  --fleet-branch=main \
  --fleet-sync-interval=1m \
  --state-dir=./data/othela \
  --log-level=info
```

In the current `v0` binary (before the Phase 1.5 Portainer Edge rewrite), the control plane clones the fleet repository on a timer:

| Flag | Description | Default |
| --- | --- | --- |
| `--fleet-repo` | Git repository that contains `helvilette.yml` manifests (required) | — |
| `--fleet-branch` | Branch, tag, or commit SHA to track | `main` |
| `--fleet-sync-interval` | Interval between repository syncs | `1m` |
| `--state-dir` | Directory for the SQLite database and fleet cache | `/var/lib/helvilette/othela` |
| `--log-level` | Log level: `debug`, `info`, `warn`, or `error` | `info` |

The fleet cache lives at `<state-dir>/fleet` and resets on every sync.
At `info` level, the server logs a line when the resolved commit changes:

```json
{"level":"info","component":"othela","fleet_commit":"9f2c...","previous_commit":"04ab...","playbook_count":2,"message":"fleet updated"}
```

Run with `--log-level=debug` to log every skipped path during manifest loading.
Refer to [ADR-0006](docs/reference/adrs/ADR-0006.md).

The default `--state-dir` requires root permissions.
For local development, point `--state-dir` to a writable directory.
If the directory is not writable, the server logs a warning and falls back to in-memory storage.

`--data-dir` and `--playbook-dir` are removed.
Refer to [ADR-0003](docs/reference/adrs/ADR-0003.md) and [ADR-0005](docs/reference/adrs/ADR-0005.md).

#### Terminal 2: Othela Agent

Start the agent with `make run-agent`.
This target stores state in `.agent-workspace/` so root permissions are not required:

```bash
REPO_URL=https://git.example.com/org/playbooks.git AGENT_LABELS=role=edge-proxy make run-agent
```

Expected behavior:
1. The agent pulls `REPO_URL` into `.agent-workspace/checkout`.
2. The agent reads the root `helvilette.yml` and selects playbooks that match `AGENT_LABELS`.
3. The agent runs each playbook with `ansible-playbook -i "localhost," -c local` and `ANSIBLE_STDOUT_CALLBACK=json`.
4. The agent writes `.agent-workspace/last_run_summary.json` and `.agent-workspace/runs/<name>.json`.

### Method B: Automated E2E Testing with Ginkgo and Testcontainers

Othela uses [Ginkgo](https://onsi.github.io/ginkgo/) and [Testcontainers-Go](https://golang.testcontainers.org/) for end-to-end (E2E) tests.

The E2E suite performs these steps automatically:
1. Builds a `git-daemon` container that serves test playbooks over `git://`.
2. Builds the `othela` (control plane) and `agent` container images from the local Dockerfiles.
3. Verifies the reconciliation loop state and outputs.
4. Removes all test containers and networks.

Install `ginkgo`:

```bash
go install github.com/onsi/ginkgo/v2/ginkgo@latest
```

Run the E2E suite:

```bash
make e2e
```

### Test Layers

Unit tests and E2E tests are separate.
Unit tests do not require Docker and finish in about one second.
The E2E suite requires Docker and takes several minutes.

```bash
make test        # Run unit tests (./cmd/... and ./pkg/...). No Docker required.
make fmt-check   # Check gofmt without modifying files. Matches CI.
make e2e         # Run the E2E suite. Requires Docker.
make images      # Build the control plane and Agent container images.
```

`make test` targets `./cmd/...` and `./pkg/...` instead of `./...` so it does not invoke the Docker-based E2E suite.

### The End-to-End Stack

`e2e.compose.yml` is the single definition of the E2E stack.
Both `make up` and `make e2e` run this file so local runs and CI stay identical.
Refer to [ADR-0007](docs/reference/adrs/ADR-0007.md).

| Service | Description |
| --- | --- |
| `git-server` | `git daemon` serving three repositories baked into the image: `fleet`, `nginx-collection`, and `baseline` |
| `othela` | Ubuntu 24.04 with systemd as PID 1, running `helvilette-othela.service` |
| `node-1` | Agent node with label `role=edge-proxy` |

The stack runs one agent node (`node-1`).
A second node (`node-2`, `role=baseline`) is disabled to reduce resource usage until multi-node coordination resumes.
To re-enable it, add the service back to `e2e.compose.yml` and list it in `agentNodes` in `tests/e2e/compose_test.go`.

The containers run systemd as PID 1 so tests can exercise `systemctl` and real systemd units.

```bash
make up                  # Build and start the stack; wait until all services are healthy
make journal             # Follow Othela units on the control plane
make journal NODE=node-1 # Follow Othela units on node-1
make down                # Stop and remove containers and volumes
```

Unit logs go to each container's journal.
`make logs` shows the systemd boot output, while `make journal` shows Othela logs.

### Querying Othela Logs on a Running Machine

Under systemd, Othela writes **native journald fields** instead of JSON lines inside one message field.
You can filter logs directly with `journalctl`:

```bash
journalctl -t 'helvilette*'              # All Othela logs
journalctl -u 'helvilette-*'             # All Othela systemd units
journalctl NODE_ID=node-1                # Logs for one node
journalctl COMPONENT=playbook-loader     # Logs for one component
journalctl JOB_ID=job-abc123 -o json     # One job with all fields
```

Messages are plain text for `journalctl -o cat`, while `-o json` outputs structured fields for log collectors such as Grafana Alloy and Netdata without extra parsing rules.
Refer to [ADR-0007](docs/reference/adrs/ADR-0007.md).

Outside systemd, Othela writes JSON to stdout.
Set `HELVILETTE_DEV=1` to write human-readable output to stdout.
Othela selects the output target automatically based on whether systemd owns stderr.

### Cleaning Up After E2E Runs

```bash
make clean-e2e   # Stop the stack and remove the built images
```

The E2E stack does not write into the source tree.
Test fixtures under `tests/fixtures/` are copied into the `git-server` image at build time, and runtime state stays inside container filesystems.

## Contributing
<!-- Template: https://github.com/cncf/project-template/blob/main/CONTRIBUTING.md -->

Contributions are welcome.
Refer to our [Contributor Guide](TODO: Link to CONTRIBUTING.md) to get started.

## Scope
<!-- If this section is too long, you might consider moving it to a SCOPE.md -->
<!-- More information about creating your scope with links to examples -->
<!-- https://contribute.cncf.io/maintainers/governance/charter/ -->

### In Scope

Helvilette Othela provides a pull-based delivery platform for Ansible:

* Desired-state reconciliation loop at the OS and systemd layer
* Pull-based GitOps model without inbound SSH access
* Thin Portainer-Edge-style control plane (Inventory, Assignment, and Status) with an autonomous Edge Agent
* Lightweight agent architecture for bare-metal servers, virtual machines, and edge devices

### Out of Scope

Othela does not include these capabilities:

* Container orchestration (use Kubernetes or Docker Swarm)
* General-purpose CI/CD pipelines (use GitHub Actions or GitLab CI)
* Core configuration management modules (Ansible provides these)
* Infrastructure provisioning (use Terraform or Pulumi)

## Communications

* User Mailing List:
* Developer Mailing List:
* Slack Channel:
* Public Meeting Schedule and Links:
* Social Media:
* Other Channel(s), If Any:

## Resources

* Documentation index (Diátaxis): [docs/README.md](docs/README.md)
* Roadmap: [ROADMAP.md](ROADMAP.md)
* Backlog: [BACKLOG.md](BACKLOG.md)
* Current architecture proposal: [HIP-0001](docs/reference/hips/HIP-0001.md) (amends [ADR-0008](docs/reference/adrs/ADR-0008.md))
* Architecture decisions: [docs/reference/adrs/](docs/reference/adrs/)

## License

This project is licensed under [Apache License Version 2.0](https://www.apache.org/licenses/LICENSE-2.0).

## Code of Conduct

We follow the CNCF Community Code of Conduct v1.3: [https://github.com/cncf/foundation/blob/main/code-of-conduct.md](https://github.com/cncf/foundation/blob/main/code-of-conduct.md).
