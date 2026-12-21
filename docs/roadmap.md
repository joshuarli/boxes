# Roadmap

This is the single plan for this repository: all current and future work, and the handoff for resuming it. Campaigns are sections below, and their items interleave in **Sequence**. "Resume the roadmap" means continue from **Status**.

## Status

**winding down** (2026-12-21). Nothing new starts.

Four lanes run in parallel. Nothing in lanes B, C or D waits for the control host or touches live infrastructure.

| Lane | Goal | Now | Then |
| --- | --- | --- | --- |
| A Infrastructure | The control host runs our own Alpine image, with proven deployment and recovery | BOX-3 | BOX-4, BOX-10 |
| B Core product | Environments, jobs and copies work on a local machine, then over SSH | BOX-28 | BOX-23 |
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
