# Glossary

## Naughtian

Naughtian is the name of a character in the author's saga.
She is the goddess of death and destruction.

## Helvilette

Helvilette (pronounced `hel-vih-let`) is the name of a character in the author's saga, and also the name of the author's black cat.
In the saga, Helvilette is a psychopomp who controls the cycle of life and death.
His agents operate across all realms in a system similar to Kubernetes.

## Helvilette Othela (Othela)

Othela is one of twelve long-term agents of Helvilette in the saga.

**Helvilette Othela** is the name of this repository (`https://github.com/AlexanderSlokov/helvilette-othela.git`).
Use the short name **Othela** to separate this repository from other Helvilette projects.

This repository contains two components that follow the **Portainer Edge** model ([HIP-0001](hips/HIP-0001.md), which amends [ADR-0008](adrs/ADR-0008.md)):

- **Othela Agent (`cmd/agent`)**: The autonomous edge node agent. It bootstraps once with `{serverURL, enrollToken}`, checks in with the control plane, caches its assignment and run state on disk, pulls Git directly, and reconciles the node locally. It continues to operate when the control plane is unreachable.
- **Othela control plane (`cmd/othela`)**: The thin management server (HTTP API, CLI, and SQLite). It stores **Inventory** (enrolled nodes and groups), **Assignment** (group-to-repository mappings and `proceed`/`wait`/`halt` directives), and **Status** (run reports). It does not clone Git repositories and does not copy Kubernetes topology.
