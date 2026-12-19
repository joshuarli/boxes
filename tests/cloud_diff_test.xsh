use cloud_boxes
use cloud_diff
use cloud_get

const NAMES = ["network", "subnetwork", "firewall", "instance", "disk", "service-account"]

# One edit to a recording, and the field it must be reported at.
type Alteration = {recording: Str, old: Str, new: Str, path: Str}

const ALTERATIONS: List[Alteration] = [
  Alteration(recording: "firewall", old: "\"::/0\"", new: "\"0.0.0.0/0\"", path: "sourceRanges"),
  Alteration(recording: "firewall", old: "\"22\"", new: "\"22\", \"80\"", path: "allowed.0.ports"),
  Alteration(recording: "firewall", old: "\"allowed\": [", new: "\"allowed\": [{\"IPProtocol\": \"tcp\", \"ports\": [\"22\"]}, ", path: "allowed.1.IPProtocol"),
  Alteration(recording: "firewall", old: "\"disabled\": false", new: "\"disabled\": true", path: "disabled"),
  Alteration(recording: "firewall", old: "\"priority\": 1000", new: "\"priority\": 10", path: "priority"),
  Alteration(recording: "instance", old: "\"name\": \"nic0\",", new: "\"name\": \"nic0\", \"accessConfigs\": [{\"natIP\": \"203.0.113.7\"}],", path: "networkInterfaces.0.accessConfigs.0.natIP"),
  Alteration(recording: "instance", old: "\"enableSecureBoot\": true", new: "\"enableSecureBoot\": false", path: "shieldedInstanceConfig.enableSecureBoot"),
  Alteration(recording: "instance", old: "machineTypes/e2-micro", new: "machineTypes/e2-small", path: "machineType"),
  Alteration(recording: "instance", old: "\"managed-by\": \"opentofu\"", new: "\"managed-by\": \"hand\"", path: "labels.managed-by"),
  Alteration(recording: "instance", old: "\"managed-by\": \"opentofu\"", new: "\"managed-by\": \"opentofu\", \"owner\": \"hand\"", path: "labels.owner"),
  Alteration(recording: "instance", old: "\"key\": \"enable-oslogin\",", new: "\"key\": \"serial-port-enable\", \"value\": \"TRUE\"}, {\"key\": \"enable-oslogin\",", path: "metadata.serial-port-enable"),
  Alteration(recording: "instance", old: "\"value\": \"FALSE\"", new: "\"value\": \"TRUE\"", path: "metadata.enable-oslogin"),
  Alteration(recording: "instance", old: "auth/cloud-platform", new: "auth/devstorage.read_only", path: "serviceAccounts.0.scopes"),
  Alteration(recording: "instance", old: "\"deletionProtection\": false", new: "\"deletionProtection\": true", path: "deletionProtection"),
  Alteration(recording: "instance", old: "\"canIpForward\": false", new: "\"canIpForward\": true", path: "canIpForward"),
  Alteration(recording: "instance", old: "\"boxes-ssh\"", new: "\"http-server\", \"boxes-ssh\"", path: "tags.items"),
  Alteration(recording: "instance", old: "\"status\": \"RUNNING\"", new: "\"status\": \"TERMINATED\"", path: "status"),
  Alteration(recording: "instance", old: "\"autoDelete\": true", new: "\"autoDelete\": false", path: "disks.0.autoDelete"),
  Alteration(recording: "disk", old: "\"sizeGb\": \"30\"", new: "\"sizeGb\": \"50\"", path: "sizeGb"),
  Alteration(recording: "disk", old: "images/ubuntu-2604-resolute-amd64-v20261021", new: "images/debian-13-trixie-v20261001", path: "sourceImage"),
  Alteration(recording: "subnetwork", old: "\"privateIpGoogleAccess\": true", new: "\"privateIpGoogleAccess\": false", path: "privateIpGoogleAccess"),
  Alteration(recording: "subnetwork", old: "\"stackType\": \"IPV4_IPV6\"", new: "\"stackType\": \"IPV4_ONLY\"", path: "stackType"),
  Alteration(recording: "subnetwork", old: "\"enable\": false", new: "\"enable\": true", path: "logConfig.enable"),
  Alteration(recording: "network", old: "\"routingMode\": \"REGIONAL\"", new: "\"routingMode\": \"GLOBAL\"", path: "routingConfig.routingMode"),
  Alteration(recording: "network", old: "\"autoCreateSubnetworks\": false", new: "\"autoCreateSubnetworks\": true", path: "autoCreateSubnetworks"),
  Alteration(recording: "service-account", old: "Unprivileged boxes VM", new: "Other", path: "displayName"),
  Alteration(recording: "service-account", old: "\"displayName\"", new: "\"disabled\": true, \"displayName\"", path: "disabled"),
]

proc recording(name: Str) [fs, error] -> Result[Str, Error] {
  fp"tests/fixtures/cloud/{name}.json".read_text()
}

pure declaration(name: Str) -> cloud_diff.Expected {
  let all = cloud_boxes.expected(cloud_boxes.Inputs(
    project: "example-project",
    user_data: "#cloud-config\npackages: [curl]\n",
    ssh_key: "ssh-ed25519 AAAAEXAMPLE example",
  ))
  var found = all[0]
  for index, candidate in NAMES { if candidate == name { found = all[index] } }
  found
}

proc differences(name: Str, body: Str) -> Result[List[cloud_diff.Difference], Error] {
  Ok(cloud_diff.compare(declaration(name), cloud_boxes.observed(json.decode(body)?)))
}

pure paths(found: List[cloud_diff.Difference]) -> Str {
  [item.path for item in found].join(", ")
}

test the_recorded_resources_match_their_declaration {
  for name in NAMES {
    let found = differences(name, recording(name)?)?
    assert found.is_empty(), f"{name}: {paths(found)}"
  }
}

test every_alteration_is_reported_at_its_own_field {
  for change in ALTERATIONS {
    let original = recording(change.recording)?
    assert original.split(change.old).len() == 2, f"{change.path}: the edit must match once"
    let found = differences(change.recording, original.replace(change.old, with: change.new))?
    assert change.path in [item.path for item in found], f"{change.path} was not reported"
    assert found.len() <= 2, f"{change.path}: {paths(found)}"
  }
}

test a_second_disk_is_reported {
  let whole = recording("instance")?
  let found = differences("instance", whole.replace("\"disks\": [", with: "\"disks\": [{\"source\": \"other\"}, "))?
  assert "disks.1.source" in [item.path for item in found]
}

test a_missing_resource_is_one_difference {
  let found = cloud_diff.compare(declaration("instance"), cloud_boxes.observed(null))
  assert found == [cloud_diff.Difference(address: "instance", path: "", declared: "exists", observed: null)]
}

test a_read_outside_the_two_google_hosts_is_refused {
  match cloud_get.fetch("token", ["https://compute.googleapis.com.example.org/"]) {
    Err(cloud_get.ReadError.Refused {..}) => {}
    else => { assert false, "the token would have been sent to another host" }
  }
}
