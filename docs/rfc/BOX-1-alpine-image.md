# BOX-1: Build the control host's Alpine image

Status: draft

## Summary

Build our own Alpine Linux disk image on Threadripper, test that it boots, and import it into Google Cloud as the control host's boot image. Google's Ubuntu image goes away. Workspaces move to a separate disk so that a new image never touches them.

## Motivation

The owner wants full control of the host's operating system: Alpine edge on musl, set up the way `usr` sets up every other Alpine server. IaC also manages only OpenRC hosts today, so Alpine removes the need for a systemd adapter.

The image must be built away from the host. The `usr` provisioner downloads from GitHub, and the host, which has only IPv6, cannot reach GitHub.

## Design

1. **Install and provision** in QEMU with KVM on Threadripper, which has IPv4. Use the same steps as `usr`'s `host/alpine/tests/vm.sh`: the checksummed Alpine ISO, `setup-alpine` with an XFS reflink root and `linux-stable`, then the `server` profile at a recorded `usr` commit.
2. **Adapt to Google Cloud.** Console on `ttyS0`. Storage and network drivers for virtio-scsi and virtio-net in the initramfs. An interface configuration that takes IPv4 from DHCP and IPv6 from DHCPv6. The root partition and filesystem grow on first boot.
3. **Seal.** Remove everything that must be unique or secret: SSH host keys, the GitHub key the provisioner creates, the machine ID, Tailscale state, passwords, logs and package caches. First boot regenerates the host keys. A check mounts the finished image read-only and fails if any of these remain.
4. **Export** `disk.raw` in a gzipped GNU tar, with a manifest recording the `usr` commit, ISO digest, package versions and image digest.
5. **Test** by booting the exported file in QEMU with virtio-scsi, 1 GiB of memory and IPv6-only internet. Require SSH, `verify.sh server`, tmux and a clean second boot.
6. **Roll** by uploading the archive, creating an image, and replacing the instance in one reviewed `make infra-apply`.

### Access

The image authorizes the public key in `infra/boxes.pub`. After first boot, connect over public IPv6, run `doas tailscale up --ssh`, then close public SSH with `allow_public_ssh = false`. No Tailscale key is stored in the image, in instance metadata or in OpenTofu state.

### Disks

Split the 30 GB free allowance into a 10 GB boot disk, replaced with each image, and a 20 GB data disk that is kept. Workspaces live only on the data disk.

## Alternatives considered

- **Install Alpine over the running Ubuntu.** No upload, but not repeatable, not testable before it runs, and a mistake leaves the host unreachable.
- **Provision a stock Alpine cloud image at first boot.** Fails because the host cannot reach GitHub, unless it pays for an IPv4 address.
- **Keep Ubuntu and add systemd support to IaC.** Leaves one host unlike all the others, permanently.

## Open questions

1. **Where does the builder live?** Recommended: `usr` exposes "install and provision a server disk" as a command, because that code is its VM test today, and `image/` here does only steps 2 to 6. The alternative is a copy of the QEMU driver in this repository.
2. **Secure Boot.** It is on today. Alpine's boot loader is not signed by a key Google's firmware trusts by default. Recommended: turn it off first and keep the virtual TPM and integrity monitoring; enrolling our own key can follow.
3. **Which tools does the host need?** The `server` profile includes a full clang toolchain and a container engine. Recommended: start with the unchanged profile, measure disk and idle memory, and trim in `usr` only if the 10 GB disk or 1 GiB of memory is a problem.
4. **Image storage cost.** Stored images may be billed outside the free tier. Check current pricing; if so, delete the Google Cloud image after each roll and keep the archive on Threadripper.

## Decision

Alpine on our own image: decided by the owner on 2026-12-19. The open questions await the owner.
