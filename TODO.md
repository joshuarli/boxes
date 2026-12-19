Prefix: BOX
Next: 14

# TODO
### BOX-5 · P1 · Accept the lifecycle design

- **Area:** CLI / lifecycle
- **Where:** docs/rfc/BOX-5-lifecycle.md
- **Problem:** The design covers environments, templates, snapshots, jobs, operations, isolation classes and forks. Its recovery table, job wrapper, copy guarantee and data directory rule are proposals the owner has not seen.
- **Recommendation:** Accept or change those four parts, mark the RFC accepted and start BOX-8.
- **Fix with:** none
- **Effort:** S
- **Blocked by:** owner: accept the proposed parts of the lifecycle RFC

### BOX-6 · P1 · Admit boxes to the fleet catalog

- **Area:** Fleet compliance
- **Where:** ~/repos/laputa-systems/stuff fleet/catalog.toml, fleet/policy/buildlib.toml
- **Problem:** Boxes is not in the fleet catalog, so no fleet policy checks it. Hosted CI jobs do not start, because GitHub has a billing block on private repositories.
- **Recommendation:** Merge the stuff pull request that adds it at tier 2, run repomod topics apply for the tool and xsh topics, and keep repomod lint clean.
- **Fix with:** none
- **Effort:** S

### BOX-8 · P1 · Build the local lifecycle engine

- **Area:** CLI / lifecycle
- **Where:** lib/options.xsh; docs/rfc/BOX-5-lifecycle.md; templates/ (new)
- **Problem:** No command creates, lists, runs in or removes an environment.
- **Recommendation:** Deliver step 1 of the RFC on the native backend, against disposable local directories: new, ls, inspect, exec and rm, with operations and recovery. Meet the acceptance list in the RFC and measure each command against the startup budget.
- **Fix with:** none
- **Effort:** L
- **Blocked by:** BOX-5

### BOX-1 · P2 · Build the control host's Alpine image

- **Area:** Infrastructure / image
- **Where:** docs/rfc/BOX-1-alpine-image.md; image/ (new)
- **Problem:** The host runs Google's Ubuntu image, and provisioning cannot run on it because GitHub has no IPv6 addresses.
- **Recommendation:** Follow the accepted RFC: lock the packages, adapt, seal, export and qualify the image on Threadripper. Do not touch the live VM in this ticket.
- **Fix with:** none
- **Effort:** L
- **Design:** docs/rfc/BOX-1-alpine-image.md
- **Blocked by:** BOX-9

### BOX-2 · P2 · Adopt the live VM into OpenTofu state

- **Area:** Infrastructure
- **Where:** infra/imports.tf; runbook/README.md
- **Problem:** The state file for the VM created on 2026-10-28 is not on this Mac, m1-max or Threadripper. A read-only plan on 2026-12-19 reported 5 to import, 0 to add, 1 to change and 0 to destroy.
- **Recommendation:** Follow "Adopt the live VM" in the runbook, then confirm that a second plan reports no changes.
- **Fix with:** none
- **Effort:** S
- **Blocked by:** owner: approve the first infra-apply

### BOX-3 · P2 · Replace the Ubuntu VM with the Alpine image

- **Area:** Infrastructure
- **Where:** infra/main.tf; infra/cloud-init.yaml; runbook/README.md
- **Problem:** Moving to the new image replaces the instance and deletes its 30 GB boot disk. prevent_destroy blocks that until it is lifted on purpose. Whether the disk holds anything worth keeping is unknown.
- **Recommendation:** Back up the old disk and prove the restore as the RFC describes. Then add the protected data disk, roll to the image, enroll Tailscale, close public SSH, delete cloud-init.yaml and delete the uploaded image.
- **Fix with:** none
- **Effort:** M
- **Blocked by:** BOX-1, BOX-2, owner: approve deleting the Ubuntu disk after seeing the verified backup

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

### BOX-13 · P3 · Get tmux through Buildlib

- **Area:** Toolchain
- **Where:** tools.lock.json; tools/setup.xsh; docs/rfc/BOX-5-lifecycle.md
- **Problem:** Detached jobs and connect need tmux on every machine that holds environments. Buildlib has no tmux, so on macOS only a Homebrew copy would work, which the rules forbid. The control host gets it from its image.
- **Recommendation:** Add an owned static tmux for the three targets, or pin an upstream build in sources.lock.json. Needed for step 2 of the RFC, not step 1.
- **Fix with:** none
- **Effort:** M

### BOX-7 · P4 · Run gcloud on the owned CPython

- **Area:** Toolchain
- **Where:** sources.lock.json; infra/infra.xsh
- **Problem:** gcloud needs a separate upstream CPython 3.14 because the owned CPython 3.15.1 raises NotImplementedError (RTLS cannot apply SSL option changes 0x4000) when gcloud sets SSLContext.options.
- **Recommendation:** File the gap in python-build. When a release accepts that option and gcloud supports its Python version, drop the gcloud-python pin for the Buildlib cpython tool.
- **Fix with:** none
- **Effort:** S
