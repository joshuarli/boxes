Prefix: BOX
Next: 29

# TODO

### BOX-1 · P2 · Build the control host's Alpine image

- **Area:** Infrastructure / image
- **Where:** image/; docs/rfc/BOX-1-alpine-image.md
- **Problem:** The image is built from a lock with boxes on it and qualified offline, but Google's import, its IPv4 and IPv6 leases and its MTU have never been tried. An image without a working network locks everybody out, because no account has a password.
- **Recommendation:** Import the image and boot it on a throwaway instance, log in with the real key over IPv6, run boxes there, and delete the instance and the image. This costs money, so Joshua approves it first. Do not touch the live VM in this ticket.
- **Fix with:** none
- **Effort:** M
- **Design:** docs/rfc/BOX-1-alpine-image.md

### BOX-3 · P2 · Replace the Ubuntu VM with the Alpine image

- **Area:** Infrastructure
- **Where:** infra/main.tf; infra/cloud-init.yaml; runbook/README.md
- **Problem:** Moving to the new image replaces the instance and deletes its 30 GB boot disk. prevent_destroy blocks that until it is lifted on purpose. Whether the disk holds anything worth keeping is unknown.
- **Recommendation:** Back up the old disk and prove the restore as the RFC describes; until then the VM and its disk stay protected. Roll by attaching a new boot disk to the same instance if the trial in the IaC roadmap shows that Google allows it, because nothing is then deleted; otherwise replace the instance. Then add the protected data disk, enroll Tailscale, close public SSH, delete cloud-init.yaml and delete the uploaded image. Make the change with the cloud engine of IaC if its steps CE-2 and CE-3 are proven by then, and otherwise with OpenTofu.
- **Fix with:** none
- **Effort:** M
- **Blocked by:** BOX-1, owner: approve deleting the Ubuntu disk after seeing the verified backup

### BOX-4 · P2 · Bring the host under IaC

- **Area:** Infrastructure / ownership
- **Where:** infra/; ~/repos/iac inventory/hosts.toml
- **Problem:** IaC does not list the host, so its observation, deployment, rollback and backup do not cover it. IaC manages only OpenRC hosts today.
- **Recommendation:** After the host runs Alpine, add it to the IaC inventory, observe it and prove one deployment and rollback. Decide there whether infra/ moves.
- **Fix with:** none
- **Effort:** M
- **Blocked by:** BOX-3

### BOX-27 · P2 · Bound what exec carries, and end all it started

- **Area:** Core product / reliability
- **Where:** lib/containers.xsh (command, inside); lib/options.xsh (exec)
- **Problem:** usr's swarm runs every agent tool call through `boxes exec`. A container engine holds output that its reader has not taken, without limit (joshuarli/ctrs#134), so one command that prints fast can fill the host's memory; on 2026-12-20 that stopped the engine and every container on Threadripper. swarm now cuts output inside the environment and ends what a command started by a variable in /proc, but a process that leaves its session and drops its variables survives, and code that takes over the tool's own process can still send more than the cut.
- **Recommendation:** Add `boxes exec --timeout SECONDS --max-output BYTES`: run the command in a cgroup of its own inside the container, end the whole cgroup at the limit, and stop reading once the limit is reached, before the engine carries more. Then let swarm use it instead of its own cut and /proc search.
- **Fix with:** none
- **Effort:** M

### BOX-10 · P3 · Turn Secure Boot back on

- **Area:** Infrastructure / security
- **Where:** infra/main.tf; docs/rfc/BOX-1-alpine-image.md
- **Problem:** The first Alpine image may need Secure Boot off, because its boot loader is not signed by a key Google's firmware trusts.
- **Recommendation:** Sign the boot loader and kernel with our own key, enroll that key when the Google Cloud image is created, and qualify a roll with Secure Boot on. Close this unused if the first image boots with it on.
- **Fix with:** none
- **Effort:** M
- **Blocked by:** BOX-3

### BOX-11 · P3 · Move the toolchain installer into Buildlib

- **Area:** Toolchain
- **Where:** tools/setup.xsh; ~/repos/laputa-systems/buildlib src/buildlib/xsh
- **Problem:** tools/setup.xsh fetches locked upstream archives, extracts them into a digest-named cache and links programs atomically. None of that is specific to boxes.
- **Recommendation:** Find a second consumer, since Buildlib adds an abstraction only when two need it. Then move fetch, extract and link into a Buildlib module and leave only the tool list here.
- **Fix with:** none
- **Effort:** M

### BOX-23 · P3 · Flush copies with symbolic links without a system-wide sync

- **Area:** Core product / reliability
- **Where:** lib/engine.xsh (flush_copies); lib/copies.xsh (can_fsync)
- **Problem:** A fork or snapshot of more than 64 entries, or with any symbolic link or FIFO, still ends in sync(), which waits for what every other program has yet to write. While a virtual machine wrote 5 GB on Threadripper, a_fork_has_the_same_files_and_its_own_identity ran into the 120 s limit of a test.
- **Recommendation:** Find out whether an fsync of its directory also saves a new symbolic link on ext4, XFS, btrfs and APFS, from their documentation or a test that cuts the power of a virtual machine. If so, let can_fsync accept links. For large copies, compare syncfs with sync() on a busy disk.
- **Fix with:** none
- **Effort:** S

### BOX-26 · P3 · Let commands read the record while another writes

- **Area:** Core product / reliability
- **Where:** lib/engine.xsh (begin, upgrade, open_to_read)
- **Problem:** A command waits up to 60 s to begin a change, but SQLite's 5 s limit still applies to reading and to committing. With the database locked exclusively for 7.5 s, ls, rm and exec failed with "database is locked", and a reader that held on for 7.5 s made new fail and undo its work. Only a disk that stalls for seconds does this, and nothing is lost.
- **Recommendation:** Measure SQLite's WAL mode, in which readers and the writer do not wait for each other, against retrying each read and commit. Check that WAL keeps a commit through a power cut, and that docs about copying the data directory name its extra files.
- **Fix with:** none
- **Effort:** S

### BOX-28 · P3 · Qualify swarm on a Linux host with real boxes

- **Area:** Core product / agents
- **Where:** ~/usr tools/swarm; docs/swarm.md
- **Problem:** usr's swarm and its attack test have run only on a Mac, with a copy of boxes adapted to the Mac's engine and a scripted model. Nothing has run on Linux, with unmodified boxes, or with a real model.
- **Recommendation:** After BOX-27 or after joshuarli/ctrs#134 is fixed, run `sh tools/swarm/tests/test.sh attacks HOST` and one small real swarm against a container environment on the control host or Threadripper, watching the engine's memory.
- **Fix with:** none
- **Effort:** S

