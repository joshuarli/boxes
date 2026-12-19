use doctor

proc fake_ssh(dir: Path, remote: Str) -> Result[Path, Error] {
  let tool = dir / "ssh"
  tool.write(f"#!/bin/sh\n[ \"$1\" = -V ] && {{ echo OpenSSH_fake >&2; exit 0; }}\n{remote}\n")?
  tool.chmod(0o755)?
  Ok(tool)
}

pure outcomes(report: doctor.Report) -> List[Str] {
  [if check.ok { f"{check.name} ok" } else { f"{check.name} failed" } for check in report.checks]
}

test a_healthy_host_passes_every_check {
  tempdir dir {
    let report = doctor.examine(fake_ssh(dir, "[ \"$1 $2\" = '-F none' ] || exit 255; echo 'tmux 3.6'")?, "boxes")
    assert report.ok
    assert outcomes(report) == ["ssh ok", "control-host ok", "tmux ok"]
  }
}

test an_unreachable_host_is_not_reported_as_missing_tmux {
  tempdir dir {
    let report = doctor.examine(fake_ssh(dir, "echo 'no route to host' >&2; exit 255")?, "boxes")
    assert !report.ok
    assert outcomes(report) == ["ssh ok", "control-host failed"]
    assert report.checks[1].detail == "no route to host"
  }
}

test a_host_without_tmux_is_reachable_but_unhealthy {
  tempdir dir {
    let report = doctor.examine(fake_ssh(dir, "exit 127")?, "boxes")
    assert !report.ok
    assert outcomes(report) == ["ssh ok", "control-host ok", "tmux failed"]
  }
}

test a_local_check_never_contacts_a_host {
  tempdir dir {
    let contacted = dir / "contacted"
    let report = doctor.examine(fake_ssh(dir, f"touch {contacted}")?, null)
    assert report.ok and outcomes(report) == ["ssh ok"]
    assert !contacted.exists()?
  }
}

test a_missing_ssh_stops_before_the_host_checks {
  tempdir dir {
    let report = doctor.examine(dir / "absent", "boxes")
    assert !report.ok and outcomes(report) == ["ssh failed"]
    assert "make setup" in doctor.render(report)
  }
}
