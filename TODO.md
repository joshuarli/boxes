Prefix: BOX
Next: 20

# TODO

### BOX-1 · P2 · Build the control host's Alpine image

- **Area:** Infrastructure / image
- **Where:** docs/rfc/BOX-1-alpine-image.md; image/ (new)
- **Problem:** The host runs Google's Ubuntu image, and provisioning cannot run on it because GitHub has no IPv6 addresses.
- **Recommendation:** Follow the accepted RFC: lock the packages, adapt, seal, export and qualify the image on Threadripper. Do not touch the live VM in this ticket.
- **Fix with:** none
- **Effort:** L
- **Design:** docs/rfc/BOX-1-alpine-image.md
- **Blocked by:** BOX-9

### BOX-3 · P2 · Replace the Ubuntu VM with the Alpine image

- **Area:** Infrastructure
- **Where:** infra/main.tf; infra/cloud-init.yaml; runbook/README.md
- **Problem:** Moving to the new image replaces the instance and deletes its 30 GB boot disk. prevent_destroy blocks that until it is lifted on purpose. Whether the disk holds anything worth keeping is unknown.
- **Recommendation:** Back up the old disk and prove the restore as the RFC describes. Then add the protected data disk, roll to the image, enroll Tailscale, close public SSH, delete cloud-init.yaml and delete the uploaded image.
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
- **Where:** ~/usr host/alpine/tests/vm.sh, host/alpine; stuff docs/vm-foundation.md
- **Problem:** The code that installs and provisions an Alpine disk exists only inside the usr VM test, and the smallest usr profile includes a full clang toolchain and a container engine.
- **Recommendation:** In usr, after its VM test moves to Buildlib vm.xsh, add a command that builds a provisioned server disk from a package lock, and a minimal control-plane profile. Coordinate with the fleet virtualization campaign, which is changing the same files.
- **Fix with:** none
- **Effort:** L
- **Blocked by:** external: usr adopts vm.xsh in the fleet virtualization campaign

### BOX-12 · P2 · Measure copy-on-write storage and VM forks

- **Area:** Compute research
- **Where:** docs/rfc/BOX-5-lifecycle.md; stuff docs/vm-foundation.md
- **Problem:** Forks need a filesystem that can clone and a VM backend, and neither is chosen. Threadripper's root is ext4, which cannot clone. The fleet has paused SmolVM changes and plans its own microVM comparison.
- **Recommendation:** On a disposable XFS volume on Threadripper, measure cloning a real workspace against a full copy, and QCOW2 overlays for six VM forks: time, disk and memory. Give the results to the fleet comparison instead of choosing a backend separately.
- **Fix with:** make-it-fast
- **Effort:** M

### BOX-19 · P2 · Give containers an image to develop in

- **Area:** CLI / templates
- **Where:** templates/container.toml; docs/rfc/BOX-5-lifecycle.md
- **Problem:** The container template names the plain Alpine image, which has no Git, compiler or agent. Commands never run as root inside, so none of these can be installed there either, and real work needs an image that has them.
- **Recommendation:** Build one development image from the package profile that BOX-1 and usr already maintain, publish it to the fleet's registry, and pin its digest in the template. Give it a user and group entry for the owner's ID, because programs such as ssh refuse an ID without a name. Accept it when a fleet repository can be cloned, built and tested in a container.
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

### BOX-18 · P3 · End a host's log followers when the client disappears

- **Area:** CLI / remote
- **Where:** bin/boxes.xsh pause; lib/remote.xsh
- **Problem:** Tailscale's SSH server keeps a command's output pipe open after the client is gone, so jobs logs -f and jobs wait on the host poll until the job ends. Each uses about 16 MiB, which matters on the 1 GiB control host.
- **Recommendation:** Let the client ask for a bounded wait and ask again, so an abandoned one ends by itself within a minute. Check first whether a newer Tailscale closes the pipe.
- **Fix with:** none
- **Effort:** S

### BOX-7 · P4 · Run gcloud on the owned CPython

- **Area:** Toolchain
- **Where:** sources.lock.json; infra/infra.xsh
- **Problem:** gcloud needs a separate upstream CPython 3.14 because the owned CPython 3.15.1 raises NotImplementedError (RTLS cannot apply SSL option changes 0x4000) when gcloud sets SSLContext.options.
- **Recommendation:** File the gap in python-build. When a release accepts that option and gcloud supports its Python version, drop the gcloud-python pin for the Buildlib cpython tool.
- **Fix with:** none
- **Effort:** S
