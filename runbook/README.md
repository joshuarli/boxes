# Runbook

## Sign in to Google Cloud

```sh
make infra-login
```

This signs in as `joshua.r.li.98@gmail.com` in `~/.config/gcloud-boxes`, a configuration separate from the default one. Every infrastructure command names that account explicitly. The project, `default-512823`, is set in `infra/variables.tf`. OpenTofu receives a short-lived access token through its environment; no application-default credentials are needed.

## Preview and apply changes

```sh
make infra-plan
make infra-apply
```

`infra-plan` changes nothing in Google Cloud. It saves the plan it shows in `infra/reviewed.tfplan`. `infra-apply` shows that saved plan again, waits for you to type `yes`, and carries out exactly that plan. OpenTofu refuses it if the state has changed since; then plan again. The saved plan can contain private details and stays out of Git. Read it before you agree: a plan that destroys or replaces `google_compute_instance.boxes` would delete the boot disk, and OpenTofu refuses it because of `prevent_destroy`.

## Recover a lost state file

The state file, `infra/terraform.tfstate`, is kept only on the machine that last applied, and stays out of Git. Since 2026-12-21 that is Threadripper, which holds the cloud engine's state too. It was first written on 2026-12-19 by importing the running VM. If it is lost, `infra/imports.tf` imports the resources again. With no state, that first plan read:

```text
Plan: 5 to import, 0 to add, 1 to change, 0 to destroy.
```

The one change recorded labels. If a recovery plan adds or destroys anything, stop. Otherwise run `make infra-apply`, then check that a second plan reports no changes.

## Reach the VM

The VM accepts the private half of `infra/boxes.pub` as user `ubuntu`, over public IPv6, from a network that has IPv6. That key is `~/.ssh/boxes`, made on 2026-12-19 on Joshua's Mac to replace one whose private half was lost. It has no passphrase and no other copy.

```sh
ssh -F none -i ~/.ssh/boxes ubuntu@2600:1900:4040:16d::
```

From a network without IPv6, go through a machine that has it. The key stays on the Mac:

```sh
ssh -F none -i ~/.ssh/boxes -o 'ProxyCommand=ssh -W [%h]:%p threadripper' ubuntu@2600:1900:4040:16d::
```

The VM accepts a changed key only after `make infra-apply`. If the private key is lost, put a new public key in `infra/boxes.pub` and apply. Google Cloud delivers it through instance metadata without a restart, provided the VM's guest agent is running.

## The Ubuntu disk's backup

BOX-3 replaces the Ubuntu boot disk, so its contents were backed up on 2026-12-21, following the [image design](../docs/rfc/BOX-1-alpine-image.md).

The disk held almost nothing of its own:

- `/home/ubuntu` was 28 KB, `/root` 20 KB and `/etc` 6.1 MB, with no modified configuration files from packages.
- There was no service data, `/srv` and `/opt` were empty, and the only crontab was the packaged `e2scrub_all`.
- Its 53 manually installed packages are the Ubuntu server set plus `tailscale`.
- The only state of note is Tailscale's node identity in `/var/lib/tailscale`. The Alpine host enrolls afresh.

The archive is `threadripper:backups/boxes-ubuntu/ubuntu-disk-2026-12-21.tar.age`, 3.6 MB, with SHA-256 `416773f5eb5637b0bae53f9eba958b7f0c4d0d2b6dbe7f8cbcc3edbf564ed942`.

- **Contents:** `/home`, `/root`, `/etc`, `/var/lib/tailscale`, `/var/spool/cron`, `/usr/local` and `/var/lib/cloud`, with numeric owners. Beside them are the lists of manual packages, package selections, snaps and enabled units, and `manifest.sha256`, which the host computed over every file.
- **Encryption:** it is encrypted to the iac state-backup key, because it holds credentials such as `/etc/shadow` and the Tailscale node key.
- **Check:** the copy fetched back from Threadripper was decrypted into an empty directory, and all 924 files matched the manifest.

To restore it, run this in an empty directory:

```sh
scp threadripper:backups/boxes-ubuntu/ubuntu-disk-2026-12-21.tar.age .
rage -d -i ~/.config/iac/state-backup.key ubuntu-disk-2026-12-21.tar.age | tar -xpf -
shasum -a 256 -c manifest.sha256
```

There is one copy, so the disk itself stays until the owner approves deleting it.

## Costs

The resources fit Google's Always Free allowance: one `e2-micro` in an eligible US region, 30 GB of standard disk and 1 GB of outbound traffic a month. That is not a billing guarantee. A public IPv4 address, snapshots, extra disks, stored images and further traffic can all cost money. Set a budget alert; it warns but does not cap spending.

## Update a pinned tool

- **Buildlib and its XSH runtime:** copy `bootstrap/buildlib-tasks` from the Buildlib commit and take the lock rows from that commit's release notes. Update the `xsh` and `xsht` entries in `sources.lock.json` to the same XSH revision; a test compares them.
- **Other upstream tools:** change the version, URL, size and SHA-256 in `sources.lock.json`. Take the digest from the publisher where one is published.
- **The Google provider:** run `.tools/bin/tofu -chdir=infra providers lock -platform=darwin_arm64 -platform=linux_amd64 -platform=linux_arm64`.

Then run `make setup check`.
