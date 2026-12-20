Prefix: BOX
Next: 26

# TODO

### BOX-1 · P2 · Build the control host's Alpine image

- **Area:** Infrastructure / image
- **Where:** image/; docs/rfc/BOX-1-alpine-image.md
- **Problem:** The image is built from a lock and qualified offline, but it is not ready to replace the host. `boxes` is not on it, so nothing sets BOXES_DATA to the data disk or refuses to run without it. Google's import, its IPv4 and IPv6 leases and its MTU have never been tried, and an image without a working network locks everybody out, because no account has a password.
- **Recommendation:** Put `boxes` and its pinned tools on the image, set BOXES_DATA to /var/lib/boxes, and add the refusal without a data disk to `make image-qualify`. Then import the image and boot it on a throwaway instance, log in with the real key over IPv6, and delete the instance and the image. Do not touch the live VM in this ticket.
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

### BOX-12 · P2 · Measure copy-on-write storage and VM forks

- **Area:** Compute research
- **Where:** docs/rfc/BOX-5-lifecycle.md; stuff docs/vm-foundation.md
- **Problem:** Forks need a filesystem that can clone and a VM backend, and neither is chosen. Threadripper's root is ext4, which cannot clone. The fleet has paused SmolVM changes and plans its own microVM comparison.
- **Recommendation:** On a disposable XFS volume on Threadripper, measure cloning a real workspace against a full copy, and QCOW2 overlays for six VM forks: time, disk and memory. Give the results to the fleet comparison instead of choosing a backend separately.
- **Fix with:** make-it-fast
- **Effort:** M

### BOX-24 · P2 · Let usr run a swarm over forks

- **Area:** Core product / agents
- **Where:** ~/usr tools/agent-run, tools/session; docs/rfc/BOX-5-lifecycle.md
- **Problem:** Agents have done real tasks in native and container environments, but each was started by hand. `usr swarm --boxes ENV` does not exist. An agent that works for a container from the host also still has file tools and a Git that act on the host, where code from the container can mislead them.
- **Recommendation:** Design it in usr, which owns agent execution: fork ENV once for each task with `boxes fork --count`, start each agent as a job, then collect each branch and status. Native environments first, because they need nothing new. For containers, first give the agent file and Git tools that go through `boxes exec`, and prove it with a planted Git hook and a planted symbolic link. Ask the agent for streamed output, so that its log shows progress.
- **Fix with:** none
- **Effort:** M
- **Design:** docs/rfc/BOX-5-lifecycle.md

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

### BOX-23 · P3 · Wait longer than a slow disk for the record's lock

- **Area:** Core product / reliability
- **Where:** lib/engine.xsh (prepare, open_to_read, open_existing, make)
- **Problem:** On Threadripper with its disk 99% busy, commands run at the same time sometimes fail with `sqlite.begin: database is locked`: each waits at most SQLite's default of 5 s, and one commit there can take seconds. The same load also fails some assertions in simultaneous_repetitions_act_once and a_session_survives_a_lost_connection, for reasons nobody has established.
- **Recommendation:** Record which transactions hold the lock and for how long on a busy disk. First drop those that change nothing: prepare and open_existing take the write lock on every command, only to find that no migration is needed. Then set the wait from what was measured. Find out why the two tests fail.
- **Fix with:** root-cause
- **Effort:** S

### BOX-25 · P4 · Drop the workarounds for usr's disk builder

- **Area:** Infrastructure / image
- **Where:** image/image.xsh (checkout_usr, places); image/guests.xsh (examine); ~/usr host/alpine/disk.sh
- **Problem:** Image building works around four things in usr's builder. It writes `.work/` into its own checkout and then refuses to run because of it. It cannot be given a short directory for QEMU's sockets. Its seal leaves /var/log/messages behind, which syslog writes again during shutdown, and does not give freed blocks back, so deleted host keys stay readable in the raw disk. The last two affect every disk usr builds.
- **Recommendation:** Fix these in usr, the seal first, then move USR_REVISION and delete the workarounds. Keep the examination here, because it checks the result from outside.
- **Fix with:** none
- **Effort:** S

