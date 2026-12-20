Prefix: BOX
Next: 23

# TODO

### BOX-1 · P2 · Build the control host's Alpine image

- **Area:** Infrastructure / image
- **Where:** docs/rfc/BOX-1-alpine-image.md; image/ (new)
- **Problem:** The host runs Google's Ubuntu image, and provisioning cannot run on it because GitHub has no IPv6 addresses.
- **Recommendation:** Follow the accepted RFC with the disk that usr's host/alpine/disk.sh builds: pass it a finishing script for what only Google Cloud needs, and keep the lock here and the store on Threadripper. The builder already verifies a boot on new firmware and removes host keys, machine ID, random seed, Tailscale state, logs and passwords; still check the finished image for them. Put the authorized key in with the finishing script, since no account has a password. Do not touch the live VM in this ticket.
- **Fix with:** none
- **Effort:** L
- **Design:** docs/rfc/BOX-1-alpine-image.md
- **Blocked by:** BOX-9

### BOX-3 · P2 · Replace the Ubuntu VM with the Alpine image

- **Area:** Infrastructure
- **Where:** infra/main.tf; infra/cloud-init.yaml; runbook/README.md
- **Problem:** Moving to the new image replaces the instance and deletes its 30 GB boot disk. prevent_destroy blocks that until it is lifted on purpose. Whether the disk holds anything worth keeping is unknown.
- **Recommendation:** Back up the old disk and prove the restore as the RFC describes; until then the VM and its disk stay protected. Then add the protected data disk, roll to the image, enroll Tailscale, close public SSH, delete cloud-init.yaml and delete the uploaded image. Make the change with iac's cloud engine if its steps CE-2 and CE-3 are proven by then, and otherwise with OpenTofu.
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
### BOX-9 · P2 · Extract the server disk builder and control-plane profile into usr

- **Area:** Infrastructure / image
- **Where:** ~/usr host/alpine/disk.sh, host/alpine/vm, host/alpine/packages-control-plane.txt
- **Problem:** The code that installs and provisions an Alpine disk exists only inside the usr VM test, and the smallest usr profile includes a full clang toolchain and a container engine.
- **Recommendation:** Built, and proven on Threadripper: a control-plane mode, and a command that builds a server disk from a package lock. Close this when joshuarli/usr#252 is merged.
- **Fix with:** none
- **Effort:** L
- **Blocked by:** joshuarli/usr#252

### BOX-12 · P2 · Measure copy-on-write storage and VM forks

- **Area:** Compute research
- **Where:** docs/rfc/BOX-5-lifecycle.md; stuff docs/vm-foundation.md
- **Problem:** Forks need a filesystem that can clone and a VM backend, and neither is chosen. Threadripper's root is ext4, which cannot clone. The fleet has paused SmolVM changes and plans its own microVM comparison.
- **Recommendation:** On a disposable XFS volume on Threadripper, measure cloning a real workspace against a full copy, and QCOW2 overlays for six VM forks: time, disk and memory. Give the results to the fleet comparison instead of choosing a backend separately.
- **Fix with:** make-it-fast
- **Effort:** M

### BOX-20 · P2 · Run a coding agent inside an environment

- **Area:** Core product / agents
- **Where:** templates/; docs/rfc/BOX-5-lifecycle.md; ~/usr
- **Problem:** No agent has worked in an environment yet. An agent in a container gets none of the machine's configuration or credentials, and nobody has tried what it then lacks.
- **Recommendation:** Do one real fleet task with a usr agent in a native environment, then one in a container, both as detached jobs on Threadripper. Record what was missing, and fix that before designing `usr swarm --boxes`. Never copy a credential into an environment silently.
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

### BOX-21 · P3 · Offer a small container template and try arm64

- **Area:** Core product / containers
- **Where:** templates/container.toml; lib/containers.xsh
- **Problem:** The only container template downloads a 660 MB image with a full C toolchain, also for work that needs none. No container has been run on arm64.
- **Recommendation:** Add a template on the fleet's pinned plain Alpine image if its tools are enough for a real task, and run both templates once on arm64 through ctrs on a Mac.
- **Fix with:** none
- **Effort:** S

### BOX-22 · P3 · Keep the tests within their time limit on a busy disk

- **Area:** Tests
- **Where:** tools/tasks.xsh; tests/
- **Problem:** On Threadripper, 13 of 84 tests ran into xsht's 120 s limit while other work kept the disk busy and the kernel was slow to flush it. They passed in the next run. xsht runs up to 32 tests at once there. A failure that means a busy machine hides one that means a defect.
- **Recommendation:** Measure the suite there with fewer jobs and with the disk kept busy. Then set the number of jobs or lessen the waiting on the disk, whichever the measurement supports. Do not only raise the limit.
- **Fix with:** none
- **Effort:** S

### BOX-7 · P4 · Run gcloud on the owned CPython

- **Area:** Toolchain
- **Where:** sources.lock.json; infra/infra.xsh
- **Problem:** gcloud needs a separate upstream CPython 3.14 because the owned CPython 3.15.1 raises NotImplementedError (RTLS cannot apply SSL option changes 0x4000) when gcloud sets SSLContext.options.
- **Recommendation:** File the gap in python-build. When a release accepts that option and gcloud supports its Python version, drop the gcloud-python pin for the Buildlib cpython tool.
- **Fix with:** none
- **Effort:** S

