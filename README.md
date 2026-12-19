# boxes

Personal remote development environments: one small always-on control host, reached over SSH and Tailscale, with larger builds sent to machines that can do them.

This repository is at the foundation stage. The `boxes` command can check its own setup; creating and using environments is [planned](docs/roadmap.md).

## Set up

You need macOS on Apple silicon or Linux, with `sh`, `make`, `curl` and `sha256sum`.

```sh
make setup
bin/boxes doctor
```

`make setup` downloads every other tool through [Buildlib](https://github.com/laputa-systems/buildlib), checks each against the committed locks, caches it by digest and links it into `.tools/bin`. It installs nothing system-wide and a repeat run uses no network. `gcloud` is pinned for macOS only, so infrastructure is administered from a Mac.

## Use

`bin/boxes -h` prints every command. Commands that report something take `--json`. Exit status is 0 on success, 1 on failure and 2 on a usage error.

## Develop

| Command | Does |
| --- | --- |
| `make check` | Type-checks and tests the XSH code and checks the OpenTofu formatting, offline |
| `make infra-plan` | Previews infrastructure changes and saves the plan; changes nothing in Google Cloud |
| `make infra-apply` | Shows the plan saved by `infra-plan`, asks, then applies exactly that |

## Read more

- [Charter](docs/charter.md): what boxes owns and refuses
- [Architecture](docs/architecture.md): parts, owners and budgets
- [Roadmap](docs/roadmap.md): parallel lanes, milestones and status
- [Runbook](runbook/README.md): signing in, adopting the live VM, costs and recovery
