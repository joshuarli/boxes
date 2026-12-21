Prefix: BOX
Next: 30

# TODO

### BOX-3 · P2 · Replace the Ubuntu VM with the Alpine image

- **Area:** Infrastructure
- **Where:** infra/main.tf; infra/cloud-init.yaml; runbook/README.md
- **Problem:** Moving to the new image replaces the instance or its boot disk, and the 30 GB Ubuntu boot disk then goes. prevent_destroy blocks that until it is lifted on purpose. The disk's contents were backed up and restored elsewhere on 2026-12-21 (runbook: The Ubuntu disk's backup); it held almost nothing of its own.
- **Recommendation:** Approved by the owner on 2026-12-21: give the same instance a new Alpine boot disk through IaC's cloud engine. The drill has shown that Google allows it, and nothing is deleted. Keep the Ubuntu boot disk, protected, until Alpine is fully qualified and rolling back by reattaching it has been shown; only then delete it. Then add the protected data disk, enroll Tailscale, close public SSH, delete cloud-init.yaml and delete the uploaded image. If the engine is not ready, OpenTofu remains the fallback, but it runs only on a Mac (gcloud is pinned for macOS), so move infra/terraform.tfstate back to the Mac for that operation.
- **Fix with:** none
- **Effort:** M
- **Blocked by:** external: joshuarli/iac CE-2 needs one complete run of the instance drill (approved 2026-12-21)

### BOX-4 · P2 · Bring the host under IaC

- **Area:** Infrastructure / ownership
- **Where:** infra/; ~/repos/iac inventory/hosts.toml
- **Problem:** IaC does not list the host, so its observation, deployment, rollback and backup do not cover it. IaC manages only OpenRC hosts today.
- **Recommendation:** After the host runs Alpine, add it to the IaC inventory, observe it and prove one deployment and rollback. Decide there whether infra/ moves.
- **Fix with:** none
- **Effort:** M
- **Blocked by:** BOX-3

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
- **Recommendation:** Approved by the owner on 2026-12-21: real-model spend for this qualification, and deploying ctrs at or after e29b67a8 (bounded output) to Threadripper first. Deploy ctrs, then run `sh tools/swarm/tests/test.sh attacks HOST` and one six-lane real-model swarm against container environments on Threadripper, measuring wall time, the engine's memory and each lane's outcome.
- **Fix with:** none
- **Effort:** S

### BOX-29 · P4 · Prove on APFS that fsync of a directory writes a new symbolic link

- **Area:** Core product / reliability
- **Where:** lib/copies.xsh (fsyncs_links, sync_filesystem)
- **Problem:** On Linux, copies with symbolic links or FIFOs end in fsync of each directory, and larger copies in syncfs of the filesystem that holds them. Kernel code shows that ext4, XFS and btrfs write a new link with its directory; Apple documents nothing of APFS for it, so macOS still ends such copies in a system-wide sync(), which its manual says may return before the buffers are written. No measurement yet shows syncfs beating sync() on Linux: with one busy writer on the same filesystem both took the same time, and a busy writer on another filesystem needs a guest with its own disk.
- **Recommendation:** On the Mac, create a link and a FIFO in a directory, fsync only the directory in a disposable macOS virtual machine, cut its power, and see whether both survive. If they do, let fsyncs_links be true on macOS. Measure syncfs against sync() with a writer on a second filesystem in a disposable guest.
- **Fix with:** none
- **Effort:** S
- **Blocked by:** owner: connect the macOS laptop
