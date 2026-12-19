# Roadmap

Four lanes run in parallel. Nothing in lanes B, C or D waits for the control host or touches live infrastructure.

| Lane | Goal | Now | Then |
| --- | --- | --- | --- |
| A Infrastructure | The control host runs our own Alpine image, with proven deployment and recovery | BOX-2, BOX-9 | BOX-1, BOX-3, BOX-4, BOX-10 |
| B Core product | Environments, jobs and copies work on a local machine, then over SSH | BOX-5, BOX-8 | Jobs, copies, remote use |
| C Fleet compliance | Fleet policy and CI check every change | BOX-6 | BOX-7, BOX-11, BOX-13 |
| D Compute research | Evidence for choosing a VM backend and a copy-on-write filesystem | BOX-12 | Container and VM backends |

## Milestones

| Milestone | Done when |
| --- | --- |
| Foundations | Done: pinned toolchain, one command, offline tests, infrastructure adopted in a plan |
| Local core | An environment survives every injected interruption, on Linux and macOS |
| Own host | The control host runs our image, and a second image has been rolled without losing the data disk |
| Remote core | The same commands work on the control host, and a dropped connection loses nothing |
| Agents | `usr` runs agents in environments, including `usr swarm --boxes ENV` over forks |
| Workers | Heavy environments run on Threadripper or Niceforge |
| Qualification | A month of daily use, plus recovery drills, within the [budgets](architecture.md#budgets) |

## Later, or not at all

- **Depends on a backend:** suspending idle environments and waking them.
- **Evaluate through fleet infrastructure:** giving environments credentials through a proxy instead of copying them.
- **Deferred:** public HTTPS access, shared network volumes.
- **Not needed yet:** MCP, an HTTP API, SDKs.
- **Refused:** desktop streaming. Agent skills belong to `usr`.
