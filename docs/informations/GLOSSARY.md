# Glossary

## Naughtian

Naughtian is actually came from the naming of a character in my saga. 
She is the goddess of "the end", "death", and titled with "God-mother of Destruction".

## Helvilette

Helvilette is the naming of a character in my saga, pronounced as 'hel-vih-let'.
Helvilette is Naught's cat (litterally. I have a black cat named "Helvilette the First" too!).
He is the god who control the cycle of life and death, a Psychopomp, usually take the shape of a black cat with blue eyes.
His Agents is operating in all Realms, which made he had to oganize them in a living-k8s-alike system.

## Helvilette Othela (Othela)

One of twelve long-term-operating Agents of Helvilette, acting as the API server for his living-k8s-alike system.

**Helvilette Othela** is the name of this repository (`https://github.com/AlexanderSlokov/helvilette-othela.git`).
Use the short name **Othela** to distinguish this repository from other Helvilette projects.

Inside this repository, the two components are:
- **Othela Agent** (`cmd/agent`): the standalone node agent.
- **Othela control plane** (`cmd/othela`): the optional control plane (frozen per ADR-0008), which originally included `helvilette-api-server`, `helvilette-exec-manager`, and `helvilette-controller-manager`.