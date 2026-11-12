# boxes

A single **Google Cloud Always Free** Ubuntu VPS, managed with **OpenTofu**, bootstrapped by cloud-init, with **Tailscale preinstalled**. Defaults to the existing GCP project `default-512823`.

## What it creates

- `e2-micro` (2 shared vCPUs, 1 GiB RAM), Ubuntu **26.04 LTS** in `us-west1-b` (Oregon).
- 30 GiB **pd-standard** boot disk (not SSD), persistent non-Spot VM.
- Custom VPC + dual-stack subnet, **external IPv6 only by default** (internal IPv4 is still present); no Cloud NAT or paid external IPv4.
- IPv6 SSH bootstrap rule, project SSH keys blocked; dedicated Ed25519 SSH key stored locally.
- Dedicated VM service account **with no project IAM roles**; Shielded VM secure boot, vTPM, integrity monitoring.
- Cloud-init installs Tailscale from its official Ubuntu 26.04 repository. **No auth keys or secrets in state or metadata.** Tailnet enrollment is manual.

The resources target Google's Always Free allowance, **not a guaranteed $0 bill**. Compute Engine includes one month of eligible `e2-micro` hours across `us-west1`, `us-central1`, or `us-east1`, 30 GB-months of standard persistent disk, and **1 GB/month of eligible outbound traffic**. Extra traffic, snapshots, IPv4, or other services can cost money. Billing budgets are alerts, not caps.

## Prerequisites

- macOS with [Homebrew](https://brew.sh/), `make`, `ssh-keygen`, and the [Google Cloud CLI](https://cloud.google.com/sdk/docs/install) (`brew install --cask google-cloud-sdk`).
- Project `default-512823` must exist, with permission to link billing, enable APIs, and create Compute Engine/IAM resources. `make` links billing automatically when exactly one OPEN billing account exists; with none, create one first at [Create a Google Cloud billing account](https://console.cloud.google.com/billing/create).
- Your laptop needs **working IPv6 internet access** to SSH to the default VM. Check with `curl -6 https://ifconfig.co`. If you do not have IPv6, see the IPv4 note below.

## Deploy

```sh
git clone git@github.com:joshuarli/boxes.git
cd boxes
make
```

The default `make` installs OpenTofu via Homebrew only if missing (never upgrades), authenticates with `gcloud` and application-default credentials if necessary, links the billing account (`make billing`), enables Compute Engine and IAM APIs, generates `~/.ssh/boxes_gce_ed25519` if absent, runs `tofu init`, formats and validates, then runs `tofu plan` without applying anything. Rerunning `make` is safe: it converges dependencies and reports planned changes. Run `make apply` for an **interactive** `tofu apply`.

Then:

```sh
make output            # prints the IPv6 address
make ssh               # IPv6 SSH, using the dedicated key
sudo cloud-init status --wait    # on the VM: inspect bootstrap result
sudo tailscale up      # on the VM: open the printed login URL to join your tailnet
tailscale ip -4        # on the VM: Tailscale IPv4 address (not a public IPv4)
```

Once your laptop can connect over Tailscale, you can close public inbound SSH by setting `allow_public_ssh = false` in `terraform.tfvars` and running `make apply`. Then use `ssh ubuntu@<tailscale-ip>` over Tailscale. Don't close bootstrap SSH until this path works.

## Everyday operations

```sh
make               # safe preview: setup + plan, changes nothing (same as make plan)
make plan          # preview infrastructure changes (default; applies nothing)
make apply         # setup + interactive apply (confirmation required)
make output        # show provisioned addresses
make ssh           # SSH via the current public IPv6
make destroy       # destroy with confirmation; deletes boot disk/data
make fmt
make validate
make upgrade       # install newest Homebrew OpenTofu, opt in to newest compatible 8.x Google provider
```

All setup (OpenTofu install, auth, APIs, SSH key, init, format, validate) runs automatically as part of `make` and `make apply`, so there are no separate setup commands. `make UPGRADE=1 apply` also upgrades the provider within the 8.x constraint.

Override the project with `make PROJECT_ID=other-project`; other settings belong in `terraform.tfvars` (see `terraform.tfvars.example`).

The OpenTofu state is **local** and intentionally ignored by Git. Back it up securely; losing state will prevent OpenTofu from managing the existing resources normally. Commit the generated `.terraform.lock.hcl` after the first successful `make`. Never commit SSH private keys, Tailscale auth keys or `*.tfstate`.

## Important limitations and cost controls

1. **IPv6-only internet reachability:** The VM has internal IPv4, but no external IPv4 or Cloud NAT. IPv4-only internet endpoints cannot be reached. This can also cause `apt` or Tailscale installation to fail if an upstream package mirror lacks IPv6. Check `sudo tail -n 100 /var/log/cloud-init-output.log` if cloud-init fails. Tailscale supports IPv6, but its connectivity still depends on external services being reachable over IPv6.
2. **Paid IPv4 fallback:** Set `public_ipv4 = true` in `terraform.tfvars` and `make apply` to obtain an ephemeral public IPv4 address (currently approximately $0.005/hour, **not Always Free**). Remove it afterward if you need only a one-time bootstrap. For IPv4 SSH access you must also explicitly add a restricted IPv4 CIDR to `ssh_source_ranges`; the default firewall allows only public IPv6 SSH.
3. **1 GB outbound allowance:** Updates and Tailscale traffic consume egress. Don't treat a free VM as a free high-bandwidth exit node.
4. **Cost protection:** Create a budget alert in Cloud Billing for this project, preferably near $1, but remember budgets do **not** shut down resources or cap charges. Check costs periodically.
5. **No CI apply:** Infrastructure is intentionally deployed only from your machine; no cloud credentials or state are placed in GitHub Actions.
6. **Upgrades:** Ubuntu image family is the current `ubuntu-2604-lts-amd64` family at VM creation; image updates and cloud-init user-data changes don't automatically repeat first-boot provisioning on an existing VM.

Sources: [Google Always Free](https://docs.cloud.google.com/free/docs/free-cloud-features), [Ubuntu GCE images](https://docs.cloud.google.com/compute/docs/images/os-details), [Google IPv6](https://docs.cloud.google.com/compute/docs/ip-addresses/configure-ipv6-address), [network pricing](https://cloud.google.com/vpc/network-pricing), [Tailscale Ubuntu repositories](https://pkgs.tailscale.com/stable/), [cloud-init GCE datasource](https://docs.cloud-init.io/en/latest/reference/datasources/gce.html).
