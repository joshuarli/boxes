# boxes

Personal remote development environments: one small always-on control host, reached over SSH and Tailscale, with larger builds sent to machines that can do them.

Today `boxes` makes, uses and removes environments on the machine you are using, runs jobs in them that outlive your terminal, and copies them. Remote environments are [planned](docs/roadmap.md).

## Set up

You need macOS on Apple silicon or Linux, with `sh`, `make`, `curl` and `sha256sum`.

```sh
make setup
bin/boxes doctor
```

`make setup` downloads every other tool through [Buildlib](https://github.com/laputa-systems/buildlib), checks each against the committed locks, caches it by digest and links it into `.tools/bin`. It installs nothing system-wide and a repeat run uses no network. `gcloud` is pinned for macOS only, so infrastructure is administered from a Mac.

## Use

```sh
bin/boxes new demo --template native
bin/boxes exec demo -- git clone https://github.com/joshuarli/boxes .
bin/boxes ls
bin/boxes rm demo
```

An environment is a named workspace. The `native` template, the only one so far, separates nothing: commands run as you, directly on your machine. `rm` refuses when it finds work that is not committed and pushed, or cannot tell, unless you pass `--discard`. It does not count files that Git ignores. An interrupted command needs no repair: Ctrl-C undoes a half-made environment or copy, and repeating an interrupted `rm` finishes it.

For work that should outlive your terminal, run a job or open a session:

```sh
bin/boxes exec --detach demo -- make test   # prints the job's number
bin/boxes jobs logs demo 1 -f               # ends when the job does
bin/boxes jobs wait demo 1                  # exits with the job's status
bin/boxes connect demo                      # a tmux session that survives a lost connection
bin/boxes stop demo                         # ends its jobs and its session, keeps its files
```

To try several approaches from one starting point, copy an environment or save it:

```sh
bin/boxes fork demo --count 3                     # demo-1, demo-2 and demo-3, or none
bin/boxes snapshot save demo --name before-rewrite
bin/boxes new again --snapshot before-rewrite     # works even after demo is removed
```

A copy shares unchanged data with its source, so it takes little space. That needs a filesystem that can clone files, such as APFS on a Mac. Elsewhere the command says so, and `--full-copy` copies every byte. Copying refuses while a job or the session runs, or if a file changes meanwhile.

Environments live in `~/.local/share/boxes`. Set `BOXES_DATA` to use another directory.

`bin/boxes -h` prints every command. Commands that report something take `--json`. Exit status is 0 on success, 1 on failure, 2 on a usage error and 130 after Ctrl-C. `exec` returns the command's own status, or 125 if boxes failed first, 126 if the command could not be run and 127 if it was not found.

## Read more

- [Charter](docs/charter.md): what boxes owns and refuses
- [Architecture](docs/architecture.md): parts, owners and budgets
- [Roadmap](docs/roadmap.md): parallel lanes, milestones and status
- [Runbook](runbook/README.md): signing in, adopting the live VM, costs and recovery
- [Development](docs/development.md): checks and commands for changing this repository
