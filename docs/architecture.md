# Architecture

## Shape

The control host is a Google Cloud `e2-micro`: 1 GiB of memory, a fraction of a CPU and no nested virtualization. It coordinates and runs small sessions. It does not build.

- **Client to host:** OpenSSH over Tailscale. Boxes uses its pinned `ssh` and ignores the personal `ssh_config`, so behavior does not depend on the machine it runs from.
- **Sessions:** tmux on the host, so a session outlives its connection.
- **Heavy work:** goes straight from the client to a worker such as Threadripper. The control host never relays bulk data, because free outbound traffic is 1 GB a month.
- **State:** on the host. SQLite is the intended store. The pinned XSH runtime has no SQLite module, so the first lifecycle design must either call the `sqlite3` program or justify plain files.

## The host reaches the internet over IPv6 only

A public IPv4 address costs money, so the host has none. GitHub, its release downloads and `ghcr.io` publish no IPv6 addresses, so **nothing on the host can download from them**. Alpine packages, Tailscale and the fleet's own registry and mirror do work.

That is why the host runs an [image built elsewhere](rfc/BOX-1-alpine-image.md) with its tools already installed, rather than provisioning itself after boot. Later tools must arrive in a new image, from the mirror, or over the tailnet.

## Owners

| Responsibility | Owner |
| --- | --- |
| Tool pins, verified installs, task running | Buildlib |
| Alpine packages, services, tuning and dotfiles | `usr`, `host/alpine` |
| Agent configuration and execution | `usr` |
| Host inventory, deployment, rollback, backup | IaC, once it supports this host |
| Google Cloud resources | OpenTofu, in `infra/` |
| Virtual machines on workers | The fleet's VM tooling |
| Environments and sessions | Boxes |

## Infrastructure state

`infra/imports.tf` names every live resource, so the OpenTofu state file is a cache: with a missing state file, the next plan imports the resources instead of creating duplicates. `prevent_destroy` makes OpenTofu refuse any plan that would replace the instance.

## Budgets

Targets, not measurements:

| Budget | Target |
| --- | --- |
| Fixed hosting cost | $0 a month |
| Idle memory used by boxes on the host | 20 MiB or less |
| Idle CPU used by boxes on the host | 0.1% or less |
| Idle outbound traffic | 100 MB a month or less |
| Local command startup, p95 | 50 ms or less |
| Status from a reachable host, p95 | 300 ms or less |
| Attaching to a session, p95 | 500 ms or less |
| Network daemons owned by boxes | 0 |
