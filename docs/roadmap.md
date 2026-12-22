# Roadmap

This is the single plan for this repository: all current and future work, and the handoff for resuming it. Campaigns are sections below, and their items interleave in **Sequence**. "Resume the roadmap" means continue from **Status**.

## Status

**resumed 2026-12-22.** The owner wants the control host doing real XSH work, not only running. Threadripper is the only cloud controller.
- Last accepted: `main` at `6f1c1da`. `make check` is green on the Mac (110 passed, 3 skipped) and on Threadripper (113 passed).
- Threadripper holds the only cloud state: IaC's engine state in `~/.local/state/iac/cloud/boxes` (an encrypted copy saved after every change to `~/iac-state/boxes`) and OpenTofu's `infra/terraform.tfstate`. The Mac's copies are retired. Threadripper has the Google sign-ins and `~/.ssh/boxes`; a read-only plan of the real state there shows nothing to change. OpenTofu cannot run there, because gcloud is pinned for macOS only. Using it as the fallback for BOX-3 means moving `infra/terraform.tfstate` back to the Mac for that one operation.
- Lane A, next BOX-3, approved: swap the boot disk on the same instance through IaC's engine. Delete the Ubuntu disk only once Alpine is qualified and a rollback by reattaching it has been shown. IaC's drill and account adoption are done; it waits for the engine to accept boxes' resource names, then runs as CE-5. Afterwards the host is enrolled in IaC and Tailscale, public SSH is closed, and one small XSH project is worked on there, with memory, CPU, disk, traffic and finished tasks measured before a second lane is considered.
- Lane B, next BOX-28, approved together with its model spend: first deploy ctrs at or after `e29b67a8` (bounded output) to Threadripper, then run a six-lane real-model swarm there and measure it.
- Lane C: BOX-11. Parked branch: `experiment/cloud-read`, the 2026-12-19 cloud read experiment, which IaC's engine (CE-1) superseded. It is kept for reference only; delete it once nobody needs it.
- First command: `cd ~/repos/boxes && git pull && TMPDIR=$HOME/.s/boxes make check`.

Four lanes run in parallel. Nothing in lanes B, C or D waits for the control host or touches live infrastructure.

| Lane | Goal | Now | Then |
| --- | --- | --- | --- |
| A Infrastructure | The control host runs our own Alpine image, with proven deployment and recovery | BOX-3 | BOX-4, BOX-10 |
| B Core product | Environments, jobs and copies work on a local machine, then over SSH | BOX-28 | |
| C Fleet compliance | Fleet policy and CI check every change | BOX-11 | |
| D Compute research | Evidence for choosing a VM backend. Storage is [measured](rfc/BOX-5-lifecycle.md#snapshots-and-forks) | Waits for the fleet's microVM comparison | VM backend |

OpenTofu and `gcloud` leave once IaC's own engine changes the resources in `infra/`; that work is the cloud engine campaign in [IaC's roadmap](https://github.com/joshuarli/iac/blob/master/docs/roadmap.md#campaign-cloud-engine). Until then, do not improve how either of them is installed.

## Milestones

| Milestone | Done when |
| --- | --- |
| Foundations | Done: pinned toolchain, one command, offline tests, live infrastructure under OpenTofu |
| Local core | Done: an environment survives every injected interruption, on Linux and macOS |
| Own host | The control host runs our image, and a second image has been rolled without losing the data disk |
| Remote core | The same commands work on the control host, and a dropped connection loses nothing |
| Agents | `usr` runs agents in environments, including a swarm over forks: [written and tested on a Mac](https://github.com/joshuarli/usr/blob/main/docs/swarm.md), not yet on Linux with a real model |
| Workers | Heavy environments run on Threadripper or Niceforge |
| Qualification | A month of daily use, plus recovery drills, within the [budgets](architecture.md#budgets) |

## Later, or not at all

- **Depends on a backend:** suspending idle environments and waking them.
- **Evaluate through fleet infrastructure:** giving environments credentials through a proxy instead of copying them.
- **Deferred:** public HTTPS access, shared network volumes.
- **Not needed yet:** MCP, an HTTP API, SDKs.
- **Refused:** desktop streaming. Agent skills belong to `usr`.
