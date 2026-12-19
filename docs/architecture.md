# Architecture

## Shape

The control host is a Google Cloud `e2-micro`: 1 GiB of memory, a fraction of a CPU and no nested virtualization. It coordinates and runs small sessions. It does not build.

- **Client to host:** OpenSSH over Tailscale. Boxes uses its pinned `ssh` and ignores the personal `ssh_config`, so behavior does not depend on the machine it runs from.
- **Sessions:** tmux on the host, so a session outlives its connection.
- **Heavy work:** goes straight from the client to a worker such as Threadripper. The control host never relays bulk data, because free outbound traffic is 1 GB a month.
- **State:** one SQLite file on each machine that holds environments, through XSH's `sqlite` module. The client keeps none. The [lifecycle design](rfc/BOX-5-lifecycle.md) has the details.

## The host reaches the internet over IPv6 only

A public IPv4 address costs money, so the host has none. GitHub, its release downloads and `ghcr.io` publish no IPv6 addresses, so **nothing on the host can download from them**. Alpine packages, Tailscale and the fleet's own registry and mirror do work.

That is why the host runs an [image built elsewhere](rfc/BOX-1-alpine-image.md) with its tools already installed, rather than provisioning itself after boot. Later tools must arrive in a new image, from the mirror, or over the tailnet.

## Owners

| Responsibility | Owner |
| --- | --- |
| Tool pins, verified installs, task running | Buildlib |
| Alpine packages, services, tuning and dotfiles | `usr`, `host/alpine` |
| Agent configuration, skills and execution | `usr` |
| Host inventory, deployment, rollback, backup | IaC, once it supports this host |
| Google Cloud resources | OpenTofu, in `infra/` |
| Starting, supervising and stopping virtual machines | The fleet's shared VM tooling, starting with Buildlib's `vm.xsh` |
| Environments and sessions | Boxes |

## Infrastructure state

`infra/imports.tf` names every live resource, so the OpenTofu state file is a cache: with a missing state file, the next plan imports the resources instead of creating duplicates. `prevent_destroy` makes OpenTofu refuse any plan that would replace the instance.

### Why not our own engine

A read-only checker written in XSH reads the live resources and compares them with a declaration. On 2026-12-19 it agreed with OpenTofu on all 60 field values both report. It also reported 28 of 28 deliberate changes, where OpenTofu reported 25. It took 0.7 s against 1.9 s, and half of its time is `gcloud` starting.

Boxes keeps OpenTofu. Listing what Google fills in by itself took 52 lines for these few resources, twice the comparison's 26, and grows with each kind of resource while the comparison does not. That part is what a provider maintains for us. The checker also cannot change anything: creating, updating, replacing, ordering and recovering are the larger part of the work. Reconsider if OpenTofu or its Google provider stops being maintained, or if boxes needs a resource they do not support.

## Budgets

| Budget | Target | Measured |
| --- | --- | --- |
| Fixed hosting cost | $0 a month | |
| Idle memory used by boxes on the host | 20 MiB or less | |
| Idle CPU used by boxes on the host | 0.1% or less | |
| Idle outbound traffic | 100 MB a month or less | |
| Local command startup, p95 | 50 ms or less | under 32 ms |
| Status from a reachable host, p95 | 300 ms or less | |
| Attaching to a session, p95 | 500 ms or less | |
| Network daemons owned by boxes | 0 | 0 |

Startup was measured on 2026-12-19 on an Apple silicon Mac that `perf-gate-ready` reported as quiet: 100 runs of `boxes --version` averaged 27 ms, took at most 32 ms and used 16 MiB. The XSH runtime alone takes 9 ms. `boxes doctor --local` averaged 36 ms, and a repeated `make setup` 223 ms. To repeat it, run `hyperfine -N -w 5 -r 100 'bin/boxes --version'`. The empty cells need the control host or commands that do not exist yet.
