##! The boxes resources in Google Cloud: where each is, how it is declared, and what to disregard.

use cloud_diff

const REGION = "us-west1"
const ZONE = "us-west1-b"

## What the declaration takes from this checkout and the live project.
export type Inputs = {project: Str, user_data: Str, ssh_key: Str}

## The address of each resource, in the order `expected` describes them.
export pure urls(project: Str) -> List[Str] {
  let compute = f"https://compute.googleapis.com/compute/v1/projects/{project}"
  [
    f"{compute}/global/networks/boxes-vpc",
    f"{compute}/regions/{REGION}/subnetworks/boxes-subnet",
    f"{compute}/global/firewalls/boxes-ssh",
    f"{compute}/zones/{ZONE}/instances/boxes",
    f"{compute}/zones/{ZONE}/disks/boxes",
    f"https://iam.googleapis.com/v1/projects/{project}/serviceAccounts/boxes-compute@{project}.iam.gserviceaccount.com",
  ]
}

## A response as `compare` takes it.
export pure observed(response: Any) -> Map[Str]? {
  if response == null { return null }
  var flat = cloud_diff.flatten(response, "")
  # Metadata is a list of key and value pairs whose order means nothing.
  for index in range(flat.len()) {
    let name = cloud_diff.value_at(flat, f"metadata.items.{index}.key")
    if name == null { break }
    flat = flat.set(f"metadata.{name}", flat.get(f"metadata.items.{index}.value") ?? "")
    flat = flat.remove(f"metadata.items.{index}.key").remove(f"metadata.items.{index}.value")
  }
  flat
}

const COMMON = ["kind", "id", "creationTimestamp", "selfLink", "fingerprint"]

## Each resource as declared, with Google's defaults and output fields.
export pure expected(inputs: Inputs) -> List[cloud_diff.Expected] {
  let project = f"projects/{inputs.project}"
  let network = f"{project}/global/networks/boxes-vpc"
  let subnetwork = f"{project}/regions/{REGION}/subnetworks/boxes-subnet"
  let zone = f"{project}/zones/{ZONE}"
  let email = f"boxes-compute@{inputs.project}.iam.gserviceaccount.com"
  [
    cloud_diff.Expected(
      address: "network",
      declared: {name: "boxes-vpc", autoCreateSubnetworks: "false"},
      defaults: {
        "routingConfig.routingMode": "REGIONAL",
        "routingConfig.bgpBestPathSelectionMode": "LEGACY",
        networkFirewallPolicyEnforcementOrder: "AFTER_CLASSIC_FIREWALL",
      },
      output: COMMON + ["selfLinkWithId", "subnetworks"],
    ),
    cloud_diff.Expected(
      address: "subnetwork",
      declared: {
        name: "boxes-subnet",
        network: network,
        region: f"{project}/regions/{REGION}",
        ipCidrRange: "10.42.0.0/24",
        stackType: "IPV4_IPV6",
        ipv6AccessType: "EXTERNAL",
        privateIpGoogleAccess: "true",
      },
      defaults: {purpose: "PRIVATE", privateIpv6GoogleAccess: "DISABLE_GOOGLE_ACCESS", ipv6GceEndpoint: "VM_AND_FR"},
      # Google reports flow log settings even while flow logs are off, which `logConfig.enable` shows.
      output: COMMON + ["gatewayAddress", "externalIpv6Prefix", "logConfig.aggregationInterval", "logConfig.flowSampling", "logConfig.metadata"],
    ),
    cloud_diff.Expected(
      address: "firewall",
      declared: {
        name: "boxes-ssh",
        network: network,
        direction: "INGRESS",
        sourceRanges: "::/0",
        targetTags: "boxes-ssh",
        "allowed.0.IPProtocol": "tcp",
        "allowed.0.ports": "22",
      },
      defaults: {priority: "1000"},
      output: COMMON,
    ),
    cloud_diff.Expected(
      address: "instance",
      declared: {
        name: "boxes",
        machineType: f"{zone}/machineTypes/e2-micro",
        zone: zone,
        "tags.items": "boxes-ssh",
        "labels.managed-by": "opentofu",
        "labels.goog-terraform-provisioned": "true",
        "disks.0.boot": "true",
        "disks.0.autoDelete": "true",
        "disks.0.source": f"{zone}/disks/boxes",
        "networkInterfaces.0.network": network,
        "networkInterfaces.0.subnetwork": subnetwork,
        "networkInterfaces.0.stackType": "IPV4_IPV6",
        "networkInterfaces.0.ipv6AccessConfigs.0.networkTier": "PREMIUM",
        "metadata.user-data": inputs.user_data,
        "metadata.ssh-keys": f"ubuntu:{inputs.ssh_key}",
        "metadata.block-project-ssh-keys": "TRUE",
        "metadata.enable-oslogin": "FALSE",
        "serviceAccounts.0.email": email,
        "serviceAccounts.0.scopes": "https://www.googleapis.com/auth/cloud-platform",
        "shieldedInstanceConfig.enableSecureBoot": "true",
        "shieldedInstanceConfig.enableVtpm": "true",
        "shieldedInstanceConfig.enableIntegrityMonitoring": "true",
        "scheduling.preemptible": "false",
        "scheduling.automaticRestart": "true",
        "scheduling.onHostMaintenance": "MIGRATE",
      },
      defaults: {
        status: "RUNNING",
        "scheduling.provisioningModel": "STANDARD",
        "shieldedInstanceIntegrityPolicy.updateAutoLearnPolicy": "true",
        "disks.0.type": "PERSISTENT",
        "disks.0.mode": "READ_WRITE",
        "disks.0.interface": "SCSI",
        "disks.0.deviceName": "persistent-disk-0",
        "networkInterfaces.0.name": "nic0",
        "networkInterfaces.0.ipv6AccessType": "EXTERNAL",
        "networkInterfaces.0.ipv6AccessConfigs.0.type": "DIRECT_IPV6",
        "networkInterfaces.0.ipv6AccessConfigs.0.name": "external-ipv6",
      },
      output: COMMON + [
        "cpuPlatform", "labelFingerprint", "lastStartTimestamp", "resourceStatus", "satisfiesPzi",
        "tags.fingerprint", "metadata.kind", "metadata.fingerprint",
        "disks.0.kind", "disks.0.index", "disks.0.licenses", "disks.0.guestOsFeatures", "disks.0.diskSizeGb",
        "disks.0.architecture", "disks.0.shieldedInstanceInitialState",
        "networkInterfaces.0.kind", "networkInterfaces.0.fingerprint", "networkInterfaces.0.networkIP",
        "networkInterfaces.0.ipv6AccessConfigs.0.kind", "networkInterfaces.0.ipv6AccessConfigs.0.externalIpv6",
        "networkInterfaces.0.ipv6AccessConfigs.0.externalIpv6PrefixLength",
      ],
    ),
    cloud_diff.Expected(
      address: "boot disk",
      declared: {
        name: "boxes",
        sizeGb: "30",
        type: f"{zone}/diskTypes/pd-standard",
        sourceImage: "projects/ubuntu-os-cloud/global/images/ubuntu-2604-resolute-amd64-v20261021",
      },
      defaults: {status: "READY", zone: zone, physicalBlockSizeBytes: "4096"},
      output: COMMON + [
        "sourceImageId", "licenses", "licenseCodes", "guestOsFeatures", "lastAttachTimestamp", "users",
        "labelFingerprint", "satisfiesPzi", "architecture",
      ],
    ),
    cloud_diff.Expected(
      address: "service account",
      declared: {email: email, displayName: "Unprivileged boxes VM"},
      defaults: {name: f"{project}/serviceAccounts/{email}", projectId: inputs.project},
      output: ["uniqueId", "etag", "oauth2ClientId"],
    ),
  ]
}
