##! Read-only checks of what boxes needs on this machine and on the control host.

const SCHEMA = 1
const CONNECT_SECONDS = 5
const PROBE_LIMIT = 15s

## One finding. `hint` says how to repair a failed check and is empty otherwise.
export type Check = {name: Str, ok: Bool, detail: Str, hint: Str}

## Every finding, in check order. `ok` is false when any check failed.
export type Report = {schema: Int, ok: Bool, checks: List[Check]}

pure passed(name: Str, detail: Str) -> Check {
  Check(name:, ok: true, detail:, hint: "")
}

pure failed(name: Str, detail: Str, hint: Str) -> Check {
  Check(name:, ok: false, detail:, hint:)
}

proc ssh_check(ssh: Path) [process] -> Check {
  match try run.capture --text --timeout=PROBE_LIMIT $ssh -V {
    Ok(out) if out.status.ok => passed("ssh", (out.stdout + out.stderr).trim())
    else => failed("ssh", f"{ssh} does not run", "make setup")
  }
}

# The pinned ssh refuses options that other builds accept, so the personal ssh_config is not read.
# OpenSSH exits 255 for its own failures and otherwise with the remote command's status.
proc host_checks(ssh: Path, host: Str) [process] -> List[Check] {
  let connect_limit = f"ConnectTimeout={CONNECT_SECONDS}"
  match try run.capture --text --timeout=PROBE_LIMIT $ssh -F none -o BatchMode=yes -o $connect_limit -- $host "tmux -V" {
    Ok(out) => {
      if out.status.ok {
        return [passed("control-host", f"{host} answers"), passed("tmux", out.stdout.trim())]
      }
      if (out.status.exit_code() ?? 255) == 255 {
        return [failed("control-host", out.stderr.trim(), "check tailscale status, or set BOXES_HOST")]
      }
      [passed("control-host", f"{host} answers"), failed("tmux", f"tmux does not run on {host}", "install tmux in the host image")]
    }
    Err(_) => [failed("control-host", f"{host} did not answer within {PROBE_LIMIT}", "check tailscale status, or set BOXES_HOST")]
  }
}

## Run every check. A null `host` skips the ones that need the network.
export proc examine(ssh: Path, host: Str?) [process] -> Report {
  var checks = [ssh_check(ssh)]
  if host != null and checks[0].ok { checks += host_checks(ssh, host) }
  Report(schema: SCHEMA, ok: checks |> all { .ok }, checks:)
}

## The report as text, one line per check.
export pure render(report: Report) -> Str {
  [
    if check.ok { f"ok    {check.name}: {check.detail}" } else { f"FAIL  {check.name}: {check.detail} (fix: {check.hint})" }
    for check in report.checks
  ].join("\n")
}
