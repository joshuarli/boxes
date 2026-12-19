##! Report where the live Google Cloud resources differ from how they are declared. Changes nothing.

use cloud_boxes
use cloud_diff
use cloud_get

const ACCOUNT = "joshua.r.li.98@gmail.com"
const PROJECT = "default-512823"

cli main() {
  let root = process.script_path()?.resolve()?.parent().parent()
  let gcloud = root / ".tools/bin/gcloud"
  let overlay = {
    CLOUDSDK_CONFIG: f"{env.get("HOME")?}/.config/gcloud-boxes",
    CLOUDSDK_PYTHON: (root / ".tools/bin/gcloud-python").display(),
    CLOUDSDK_CORE_DISABLE_USAGE_REPORTING: "true",
  }
  let token = (env (overlay) { run.text $gcloud auth print-access-token f"--account={ACCOUNT}" }?).trim()
  let started = time.now()
  let responses = cloud_get.fetch(token, cloud_boxes.urls(PROJECT))?
  let fetched = time.now()
  let expected = cloud_boxes.expected(cloud_boxes.Inputs(
    project: PROJECT,
    user_data: (root / "infra/cloud-init.yaml").read_text()?,
    ssh_key: (root / "infra/boxes.pub").read_text()?.trim(),
  ))
  var found: List[cloud_diff.Difference] = []
  for index, response in responses { found += cloud_diff.compare(expected[index], cloud_boxes.observed(response)) }
  for item in found { print f"{item.address}: {item.path}: declared {item.declared ?? "nothing"}, observed {item.observed ?? "nothing"}" }
  print f"{responses.len()} resources read, {found.len()} differences"
  eprint f"reads {fetched - started} ms, comparison {time.now() - fetched} ms"
  exit 2 unless found.is_empty()
}
