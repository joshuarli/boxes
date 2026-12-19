# Roadmap

| Phase | Delivers | Status |
| --- | --- | --- |
| P0 Charter | Charter, provenance boundary, architecture | Done; fleet admission is BOX-6 |
| P1 Foundations | Buildlib toolchain, XSH command, source layout, offline tests | Done |
| P2 Infrastructure | Live resources adopted, host on our own Alpine image, IaC ownership | Next: BOX-1 to BOX-4 |
| P3 Core | Create, list, run, connect, attach and remove environments | BOX-5 |
| P4 Durability | Persistent workspaces, save and restore, interrupted-operation recovery | |
| P5 Agents | Remote agents through `usr`, resumable sessions, structured results | |
| P6 Placement | Threadripper and Niceforge as workers | |
| P7 Optimization | Benchmarks and gates for the [budgets](architecture.md#budgets) | |
| P8 Qualification | Sustained use, failure injection, recovery drills | |

P2 comes before P3 because environments live on the host, and replacing its Ubuntu disk after they exist would mean migrating them.
