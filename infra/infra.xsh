##! Operate the Google Cloud resources in this directory with the pinned tofu and gcloud.

const ACCOUNT = "joshua.r.li.98@gmail.com"
const PLAN_FILE = "reviewed.tfplan"

enum Operation { Login, Plan, Apply, Output }
enum Request { Help, Perform(Operation), Misuse(Str) }
type InfraCommand = {name: Str, operation: Operation, summary: Str}

const COMMANDS: List[InfraCommand] = [
  InfraCommand(name: "login", operation: Login, summary: "sign in to Google Cloud as the personal account, in its own gcloud configuration"),
  InfraCommand(name: "plan", operation: Plan, summary: "show what would change and save that exact plan; changes nothing in Google Cloud"),
  InfraCommand(name: "apply", operation: Apply, summary: "show the saved plan again, ask, then carry out that plan and nothing else"),
  InfraCommand(name: "output", operation: Output, summary: "print the recorded addresses"),
]

error InfraError = Failed

pure reference() -> Str {
  let names = [command.name for command in COMMANDS].join(" | ")
  (
    [f"usage: make infra-COMMAND, where COMMAND is {names}", ""]
      + [f"  {command.name}: {command.summary}" for command in COMMANDS]
      + ["", "Example: make infra-plan", "Exit status: 0 success, 1 failure, 2 usage error. See runbook/README.md."]
  ).join("\n")
}

pure parse_request(words: List[Str]) -> Request {
  if words.is_empty() or "-h" in words or "--help" in words { return Help }
  for command in COMMANDS {
    if command.name == words[0] {
      if words.len() > 1 { return Misuse(f"{command.name}: unexpected argument {words[1]}") }
      return Perform(command.operation)
    }
  }
  Misuse(f"unknown command {words[0]}")
}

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

# OpenTofu itself refuses a saved plan when the state has changed since it was made.
proc confirm_saved_plan(tofu_path: Path, chdir: Str) -> Result[Unit, Error] {
  run $tofu_path $chdir show $PLAN_FILE
  eprint "Apply exactly this plan? Type yes: "
  if (io.stdin_line()? ?? "").trim() != "yes" {
    return Err(InfraError.Failed("not applied"))
  }
  Ok()
}

proc tofu(bin: Path, gcloud: Path, here: Path, operation: Operation) -> Result[Unit, Error] {
  let tofu_path = bin / "tofu"
  let chdir = f"-chdir={here}"
  let saved = here / PLAN_FILE
  if operation == Apply and !saved.exists()? {
    return Err(InfraError.Failed("there is no saved plan to apply; run: make infra-plan"))
  }
  env ({GOOGLE_OAUTH_ACCESS_TOKEN: access_token(gcloud)?}) {
    run $tofu_path $chdir init -input=false -lockfile=readonly
    let argv = match operation {
      Plan => {
        saved.remove(missing_ok: true)?
        ["plan", "-input=false", f"-out={PLAN_FILE}"]
      }
      Apply => {
        confirm_saved_plan(tofu_path, chdir)?
        ["apply", "-input=false", PLAN_FILE]
      }
      else => ["output"]
    }
    replace_process(tofu_path, [chdir] + argv)?
  }?
  Ok()
}

proc perform(operation: Operation) -> Result[Unit, Error] {
  let here = process.script_path()?.resolve()?.parent()
  let bin = here.parent() / ".tools/bin"
  let gcloud = bin / "gcloud"
  if !gcloud.exists()? {
    return Err(InfraError.Failed("gcloud is not installed; run: make setup (gcloud is pinned for macOS arm64 only)"))
  }
  let home = env.get_or("HOME", "")?
  if home == "" { return Err(InfraError.Failed("HOME is not set")) }
  env ({
    CLOUDSDK_CONFIG: f"{home}/.config/gcloud-boxes",
    CLOUDSDK_PYTHON: (bin / "gcloud-python").display(),
    CLOUDSDK_CORE_ACCOUNT: ACCOUNT,
    CLOUDSDK_CORE_DISABLE_USAGE_REPORTING: "true",
  }) {
    match operation {
      Login => replace_process(gcloud, ["auth", "login", ACCOUNT])?
      else => tofu(bin, gcloud, here, operation)?
    }
  }?
  Ok()
}

match parse_request(args) {
  Help => print (reference())
  Misuse(message) => {
    eprint f"infra: {message}"
    eprint "Run 'make infra-plan' to preview changes, or see runbook/README.md."
    exit 2
  }
  Perform(operation) => {
    match perform(operation) {
      Ok(_) => {}
      Err(failure) => {
        eprint f"infra: {failure.message}"
        exit 1
      }
    }
  }
}
