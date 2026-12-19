##! Operate the Google Cloud resources in this directory with the pinned tofu and gcloud.

const ACCOUNT = "joshua.r.li.98@gmail.com"
const PROJECT = "default-512823"
const USAGE = """usage: infra.xsh login | plan | apply | output
login   sign in to Google Cloud as the personal account, in its own gcloud configuration
plan    show what apply would change; changes nothing in Google Cloud
apply   show the plan, ask, then apply it
output  print the recorded addresses"""

error InfraError = Failed

proc replace_process(program: Path, argv: List[Str]) -> Result[Unit, Error] {
  unix.exec(process.command_argv(program, [program.display()] + argv))
}

proc access_token(gcloud: Path) -> Result[Str, Error] {
  let out = run.capture --text $gcloud auth print-access-token f"--account={ACCOUNT}"
  if !out.status.ok {
    return Err(InfraError.Failed(f"no usable credential for {ACCOUNT}; run: make infra-login"))
  }
  Ok(out.stdout.trim())
}

proc tofu(bin: Path, gcloud: Path, here: Path, argv: List[Str]) -> Result[Unit, Error] {
  let tofu_path = bin / "tofu"
  let chdir = f"-chdir={here}"
  env ({GOOGLE_OAUTH_ACCESS_TOKEN: access_token(gcloud)?, TF_VAR_project_id: PROJECT}) {
    run $tofu_path $chdir init -input=false -lockfile=readonly
    replace_process(tofu_path, [chdir] + argv)?
  }?
  Ok()
}

proc perform(command: Str) -> Result[Unit, Error] {
  let here = process.script_path()?.resolve()?.parent()
  let bin = here.parent() / ".tools/bin"
  let gcloud = bin / "gcloud"
  if !gcloud.exists()? {
    return Err(InfraError.Failed("gcloud is not installed; run: make setup (gcloud is pinned for macOS arm64 only)"))
  }
  let home = env.get_or("HOME", "")?
  env ({
    CLOUDSDK_CONFIG: f"{home}/.config/gcloud-boxes",
    CLOUDSDK_PYTHON: (bin / "gcloud-python").display(),
    CLOUDSDK_CORE_ACCOUNT: ACCOUNT,
    CLOUDSDK_CORE_PROJECT: PROJECT,
    CLOUDSDK_CORE_DISABLE_USAGE_REPORTING: "true",
  }) {
    match command {
      "login" => replace_process(gcloud, ["auth", "login", ACCOUNT])?
      "plan" => tofu(bin, gcloud, here, ["plan", "-input=false"])?
      "apply" => tofu(bin, gcloud, here, ["apply"])?
      else => tofu(bin, gcloud, here, ["output"])?
    }
  }?
  Ok()
}

if args in [["-h"], ["--help"]] {
  print $USAGE
  exit 0
}
if args.len() != 1 or args[0] not in ["login", "plan", "apply", "output"] {
  eprint $USAGE
  exit 2
}
match perform(args[0]) {
  Ok(_) => {}
  Err(failure) => {
    eprint f"infra: {failure.message}"
    exit 1
  }
}
