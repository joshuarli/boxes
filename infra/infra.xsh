##! Sign in to Google Cloud with the pinned gcloud.

const ACCOUNT = "joshua.r.li.98@gmail.com"

enum Request { Help, Login, Misuse(Str) }

error InfraError = Failed

pure reference() -> Str {
  ["usage: make infra-login", "", "  login: sign in to Google Cloud as the personal account, in its own gcloud configuration",
   "", "Exit status: 0 success, 1 failure, 2 usage error. See runbook/README.md."].join("\n")
}

pure parse_request(words: List[Str]) -> Request {
  if words.is_empty() or "-h" in words or "--help" in words { return Help }
  if words[0] == "login" {
    if words.len() > 1 { return Misuse(f"login: unexpected argument {words[1]}") }
    return Login
  }
  Misuse(f"unknown command {words[0]}")
}

proc replace_process(program: Path, argv: List[Str]) -> Result[Unit, Error] {
  unix.exec(process.command_argv(program, [program.display()] + argv))
}

proc perform() -> Result[Unit, Error] {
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
    replace_process(gcloud, ["auth", "login", ACCOUNT])?
  }?
  Ok()
}

match parse_request(args) {
  Help => print (reference())
  Misuse(message) => {
    eprint f"infra: {message}"
    eprint "Run 'make infra-login' to sign in, or see runbook/README.md."
    exit 2
  }
  Login => {
    match perform() {
      Ok(_) => {}
      Err(failure) => {
        eprint f"infra: {failure.message}"
        exit 1
      }
    }
  }
}
