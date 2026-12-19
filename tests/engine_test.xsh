type Outcome = {code: Int, stdout: Str, stderr: Str}

proc data_directory(dir: Path) -> Result[Path, Error] {
  let data = dir / "data"
  data.mkdir()?
  (data / ".boxes-data").write("")?
  Ok(data)
}

proc boxes(data: Path, argv: List[Str]) -> Result[Outcome, Error] {
  let entry = fs.cwd()? / "bin/boxes"
  let out = env ({BOXES_DATA: data}) { run.capture --text $entry @argv }?
  Ok(Outcome(code: out.status.exit_code()?, stdout: out.stdout, stderr: out.stderr))
}

proc succeed(data: Path, argv: List[Str]) -> Result[Str, Error] {
  let out = boxes(data, argv)?
  if out.code != 0 { test.fail(f"boxes {argv.join(" ")} exited {out.code}: {out.stderr}") }
  Ok(out.stdout)
}

proc git(argv: List[Str]) -> Result[Unit, Error] {
  let program = fs.cwd()? / ".tools/bin/git"
  let words = ["-c", "user.name=t", "-c", "user.email=t@example.invalid", "-c", "init.defaultBranch=main", "-c", "commit.gpgsign=false"] + argv
  run $program @words
  Ok()
}

proc killed_after(action: Str, data: Path, step: Str) -> Result[Unit, Error] {
  let root = fs.cwd()?
  let xsh = root / ".tools/bin/xsh"
  let out = env ({XSH_MODULE_PATH: root / "lib"}) { run.capture --text $xsh tools/crash_change.xsh -- $action $data box $step }?
  if out.status.ok { test.fail(f"{action} was not killed after {step}") }
  if out.stderr != "" { test.fail(f"{action} failed before {step}: {out.stderr}") }
  Ok()
}

proc names(directory: Path) -> Result[List[Str], Error] {
  Ok(fs.children(directory)? |> map .name |> sort())
}

proc snapshot(directory: Path) -> Result[List[Str], Error] {
  Ok(fs.walk(directory, gitignore: false, hidden: true)? |> map { |entry| if entry.kind == "file" { f"{entry.path} {hash.sha256(entry.path.read_bytes()?).hex()}" } else { entry.path.display() } } |> sort())
}

test an_environment_is_made_used_and_removed {
  tempdir dir {
    let data = data_directory(dir)?
    let _ = succeed(data, ["new", "box", "--template", "native"])?
    assert succeed(data, ["ls"])? == "box  running  native\n"
    let _ = succeed(data, ["exec", "box", "--", "touch", "here"])?
    assert succeed(data, ["exec", "box", "--", "ls"])? == "here\n"
    let again = boxes(data, ["new", "box", "--template", "native"])?
    assert again.code == 1 and "already exists" in again.stderr
    let _ = succeed(data, ["rm", "box", "--discard"])?
    assert succeed(data, ["ls"])? == ""
    assert names(data / "environments")? == [] and names(data / "locks")? == []
  }
}

test a_killed_new_is_undone_or_complete {
  for step in ["recorded", "files", "uncommitted", "committed"] {
    tempdir dir {
      let data = data_directory(dir)?
      killed_after("new", data, step)?
      let repeated = boxes(data, ["new", "box", "--template", "native"])?
      assert repeated.code == (if step == "committed" { 1 } else { 0 })
      assert succeed(data, ["ls"])? == "box  running  native\n"
      assert names(data / "environments")?.len() == 1
      let _ = succeed(data, ["exec", "box", "--", "true"])?
    }
  }
}

test a_killed_rm_is_finished_by_repeating_it {
  for step in ["recorded", "files"] {
    tempdir dir {
      let data = data_directory(dir)?
      let _ = succeed(data, ["new", "box", "--template", "native"])?
      let _ = succeed(data, ["exec", "box", "--", "touch", "work"])?
      killed_after("rm", data, step)?
      assert succeed(data, ["ls"])? == "box  running  native  (rm interrupted)\n"
      assert boxes(data, ["exec", "box", "--", "true"])?.code == 125
      let _ = succeed(data, ["rm", "box"])?
      assert succeed(data, ["ls"])? == "" and names(data / "environments")? == []
    }
  }
}

test a_finished_rm_killed_before_it_exits_leaves_nothing_to_settle {
  tempdir dir {
    let data = data_directory(dir)?
    let _ = succeed(data, ["new", "box", "--template", "native"])?
    killed_after("rm", data, "committed")?
    assert succeed(data, ["ls"])? == ""
    let _ = succeed(data, ["new", "box", "--template", "native"])?
    assert names(data / "environments")?.len() == 1 and names(data / "locks")? == []
  }
}

test exec_blames_boxes_when_the_workspace_is_gone {
  tempdir dir {
    let data = data_directory(dir)?
    let _ = succeed(data, ["new", "box", "--template", "native"])?
    Path(succeed(data, ["exec", "box", "--", "pwd", "-P"])?.trim()).remove()?
    assert boxes(data, ["exec", "box", "--", "true"])?.code == 125
  }
}

test a_name_is_reusable_after_an_interrupted_rm {
  tempdir dir {
    let data = data_directory(dir)?
    let _ = succeed(data, ["new", "box", "--template", "native"])?
    let _ = succeed(data, ["exec", "box", "--", "touch", "old"])?
    killed_after("rm", data, "recorded")?
    let _ = succeed(data, ["new", "box", "--template", "native"])?
    assert succeed(data, ["exec", "box", "--", "ls"])? == "" and names(data / "environments")?.len() == 1
  }
}

test simultaneous_new_commands_make_one_environment {
  tempdir dir {
    let data = data_directory(dir)?
    let codes = range(8) |> par-map(jobs: 8) { |_i| boxes(data, ["new", "box", "--template", "native"])?.code }
    assert (codes |> sort()) == [0, 1, 1, 1, 1, 1, 1, 1]
    assert names(data / "environments")?.len() == 1 and names(data / "locks")? == []
    let _ = succeed(data, ["exec", "box", "--", "true"])?
  }
}

test rm_refuses_every_kind_of_unsaved_work {
  tempdir dir {
    let data = data_directory(dir)?
    let origin = dir / "origin.git"
    git(["init", "--quiet", "--bare", origin.display()])?
    let _ = succeed(data, ["new", "box", "--template", "native"])?
    let work = succeed(data, ["exec", "box", "--", "pwd", "-P"])?.trim()
    let file = fp"{work}/file"
    file.write("1")?
    assert "not in a Git checkout" in boxes(data, ["rm", "box"])?.stderr
    git(["init", "--quiet", work])?
    assert "uncommitted" in boxes(data, ["rm", "box"])?.stderr
    git(["-C", work, "add", "file"])?
    git(["-C", work, "commit", "--quiet", "-m", "one"])?
    assert "not pushed" in boxes(data, ["rm", "box"])?.stderr
    git(["-C", work, "remote", "add", "origin", origin.display()])?
    git(["-C", work, "push", "--quiet", "origin", "main"])?
    file.write("2")?
    git(["-C", work, "stash", "--quiet"])?
    assert "stashed" in boxes(data, ["rm", "box"])?.stderr
    git(["-C", work, "stash", "drop", "--quiet"])?
    git(["-C", work, "checkout", "--quiet", "--detach"])?
    git(["-C", work, "commit", "--quiet", "--allow-empty", "-m", "detached"])?
    assert "not pushed" in boxes(data, ["rm", "box"])?.stderr
    git(["-C", work, "checkout", "--quiet", "main"])?
    assert file.read_text()? == "1"
    let _ = succeed(data, ["rm", "box"])?
  }
}

test rm_removes_directories_their_owner_cannot_write {
  tempdir dir {
    let data = data_directory(dir)?
    let _ = succeed(data, ["new", "box", "--template", "native"])?
    let _ = succeed(data, ["exec", "box", "--", "sh", "-c", "mkdir -p a/b && touch a/b/c && chmod 500 a/b a"])?
    let _ = succeed(data, ["rm", "box", "--discard"])?
    assert names(data / "environments")? == []
  }
}

test reading_changes_nothing {
  tempdir dir {
    let data = data_directory(dir)?
    assert succeed(data, ["ls"])? == "" and names(data)? == [".boxes-data"]
    let _ = succeed(data, ["new", "box", "--template", "native"])?
    killed_after("rm", data, "recorded")?
    let before = snapshot(data)?
    let _ = succeed(data, ["ls", "--json"])?
    let _ = succeed(data, ["inspect", "box"])?
    assert snapshot(data)? == before
  }
}

test an_unmounted_data_directory_stops_every_command {
  tempdir dir {
    for argv in [["new", "box", "--template", "native"], ["ls"], ["inspect", "box"], ["rm", "box", "--discard"], ["exec", "box", "--", "true"]] {
      let refused = boxes(dir, argv)?
      assert refused.code == (if argv[0] == "exec" { 125 } else { 1 }) and "may not be mounted" in refused.stderr
    }
    assert names(dir)? == []
  }
}

test exec_passes_through_status_input_and_arguments {
  tempdir dir {
    let data = data_directory(dir)?
    let _ = succeed(data, ["new", "box", "--template", "native"])?
    assert boxes(data, ["exec", "box", "--", "sh", "-c", "exit 7"])?.code == 7
    assert boxes(data, ["exec", "box", "--", "no-such-program"])?.code == 127
    assert boxes(data, ["exec", "box", "--", "/etc/hosts"])?.code == 126
    assert boxes(data, ["exec", "missing", "--", "true"])?.code == 125
    assert succeed(data, ["exec", "box", "--", "printf", "%s|", "-h", "--json", "a b", "--"])? == "-h|--json|a b|--|"
    assert succeed(data, ["exec", "box", "--", "sh", "-c", "echo $BOXES_ENVIRONMENT"])? == "box\n"
  }
}
