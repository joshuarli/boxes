Prefix: BOX
Next: 8

# TODO
### BOX-1 · P2 · Build the control host's Alpine image

- **Area:** Infrastructure / image
- **Where:** docs/rfc/BOX-1-alpine-image.md; infra/main.tf; ~/usr host/alpine/tests/vm.sh
- **Problem:** The host runs Google's Ubuntu image. The owner wants an Alpine image built the way usr builds its servers, and the usr provisioner cannot run on the host because GitHub has no IPv6 addresses.
- **Recommendation:** Settle the RFC questions, then build, seal, export and boot-test the image on Threadripper. Do not touch the live VM in this ticket.
- **Fix with:** none
- **Effort:** L
- **Design:** docs/rfc/BOX-1-alpine-image.md
- **Blocked by:** owner: answer the open questions in the image RFC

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
- **Recommendation:** Inspect or snapshot the old disk, add the separate data disk, roll to the image, enroll Tailscale, close public SSH and delete cloud-init.yaml.
- **Fix with:** none
- **Effort:** M
- **Blocked by:** BOX-1, BOX-2, owner: approve deleting the Ubuntu disk

### BOX-4 · P2 · Bring the host under IaC

- **Area:** Infrastructure / ownership
- **Where:** infra/; ~/repos/iac inventory/hosts.toml
- **Problem:** IaC does not list the host, so its observation, deployment, rollback and backup do not cover it. IaC manages only OpenRC hosts today.
- **Recommendation:** After the host runs Alpine, add it to the IaC inventory, observe it and prove one deployment and rollback. Decide there whether infra/ moves.
- **Fix with:** none
- **Effort:** M
- **Blocked by:** BOX-3

### BOX-5 · P3 · Design the core environment commands

- **Area:** CLI / lifecycle
- **Where:** lib/options.xsh; docs/architecture.md; docs/charter.md
- **Problem:** There are no commands to create, list, run in, connect to, attach to or remove an environment. State storage is undecided: SQLite is intended, but the pinned XSH runtime has no SQLite module.
- **Recommendation:** Write an RFC for the state record, the failure and recovery rules from the charter, and the command contract. Deliver new, ls, exec and rm end to end first.
- **Fix with:** architect
- **Effort:** L

### BOX-6 · P3 · Admit boxes to the fleet catalog

- **Area:** Fleet compliance
- **Where:** ~/repos/laputa-systems/stuff fleet/catalog.toml; .github/workflows
- **Problem:** Boxes is not in the fleet catalog, so no fleet policy checks it, and it has no CI.
- **Recommendation:** Add it at tier 2, record its Buildlib disposition, and add a workflow that runs make setup and make check.
- **Fix with:** none
- **Effort:** S

### BOX-7 · P4 · Run gcloud on the owned CPython

- **Area:** Toolchain
- **Where:** sources.lock.json; infra/infra.xsh
- **Problem:** gcloud needs a separate upstream CPython 3.14 because the owned CPython 3.15.1 raises NotImplementedError (RTLS cannot apply SSL option changes 0x4000) when gcloud sets SSLContext.options.
- **Recommendation:** File the gap in python-build. When a release accepts that option and gcloud supports its Python version, drop the gcloud-python pin for the Buildlib cpython tool.
- **Fix with:** none
- **Effort:** S

