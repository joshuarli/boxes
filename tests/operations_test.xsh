use engine
use support

const ID = "0123456789abcdef"

proc once(data: Path, id: Str, argv: List[Str]) -> Result[Str, Error] {
  let first = support.succeed(data, ["--operation", id] + argv)?
  let second = support.succeed(data, ["--operation", id] + argv)?
  if first != second { test.fail(f"{argv.join(" ")} printed {first} and then {second}") }
  Ok(first)
}

test repeating_an_operation_returns_its_result_and_acts_once {
  tempdir dir {
    let data = support.data_directory(dir)?
    let full = support.copy_flags(dir)?
    let _ = once(data, "a000000000000001", ["new", "box", "--template", "native"])?
    assert once(data, "a000000000000002", ["fork", "box", "--count", "11"] + full)?.lines()[-1] == "box-11"
    assert support.names(data / "environments")?.len() == 12
    let _ = once(data, "a000000000000003", ["snapshot", "save", "box", "--name", "s"] + full)?
    let _ = once(data, "a000000000000004", ["new", "copy", "--snapshot", "s"] + full)?
    let _ = once(data, "a000000000000005", ["snapshot", "rm", "s"])?
    assert once(data, "a000000000000006", ["exec", "--detach", "box", "--", "sleep", "300"])? == "1\n"
    assert support.succeed(data, ["jobs", "ls", "box"])?.lines().len() == 1
    let _ = once(data, "a000000000000007", ["stop", "box"])?
    let _ = once(data, "a000000000000008", ["rm", "box"])?
    assert support.names(data / "locks")? == []
    # An ID used by mistake for another command does not make that command do nothing.
    let _ = support.succeed(data, ["--operation", "a000000000000008", "rm", "copy"])?
    assert "copy" not in support.succeed(data, ["ls"])?
  }
}

test a_killed_operation_is_carried_out_by_repeating_it {
  for step in ["recorded", "files", "uncommitted", "committed"] {
    tempdir dir {
      let data = support.data_directory(dir)?
      let _ = support.succeed(data, ["new", "box", "--template", "native"])?
      let command = ["fork", "box", "--count", "6"] + support.copy_flags(dir)?
      support.signalled_after("fork", data, step, "KILL", engine.operation_id(ID, command)?)?
      let repeated = support.succeed(data, ["--operation", ID] + command)?
      assert repeated.lines().len() == 6 and support.names(data / "environments")?.len() == 7
    }
  }
  for step in ["recorded", "files", "committed"] {
    tempdir dir {
      let data = support.data_directory(dir)?
      let _ = support.succeed(data, ["new", "box", "--template", "native"])?
      support.signalled_after("rm", data, step, "KILL", engine.operation_id(ID, ["rm", "box"])?)?
      let _ = support.succeed(data, ["--operation", ID, "rm", "box"])?
      assert support.names(data / "environments")? == []
    }
  }
}

test simultaneous_repetitions_act_once {
  tempdir dir {
    let data = support.data_directory(dir)?
    let full = support.copy_flags(dir)?
    let _ = support.succeed(data, ["new", "box", "--template", "native"])?
    let forks = range(6) |> par-map(jobs: 6) { |_i| support.succeed(data, ["--operation", "b000000000000001", "fork", "box", "--count", "2"] + full)? }
    assert forks == ["box-1\nbox-2\n" for _i in range(6)]
    let jobs = range(6) |> par-map(jobs: 6) { |_i| support.succeed(data, ["--operation", "b000000000000002", "exec", "--detach", "box", "--", "true"])? }
    assert jobs == ["1\n" for _i in range(6)]
    let removals = range(6) |> par-map(jobs: 6) { |_i| support.boxes(data, ["--operation", "b000000000000003", "rm", "box-1"])?.code }
    assert removals == [0 for _i in range(6)]
    assert support.names(data / "environments")?.len() == 2 and support.names(data / "locks")? == []
  }
}

test a_repetition_that_overtakes_the_first_attempt_gets_its_result {
  tempdir dir {
    let data = support.data_directory(dir)?
    let copied = support.client(dir)?
    # Slow, so that both attempts are past looking for an earlier one before either records itself.
    let git = copied / ".tools/bin/git"
    git.remove()?
    git.write("#!/bin/sh\nsleep 0.3\n")?
    git.chmod(0o755)?
    let _ = support.succeed(data, ["new", "box", "--template", "native"])?
    let _ = support.succeed(data, ["exec", "box", "--", "mkdir", ".git"])?
    let entry = copied / "bin/boxes"
    let codes = env ({BOXES_DATA: data}) {
      range(3) |> par-map(jobs: 3) { |_i|
        let out = run.capture --text $entry --operation $ID rm box
        out.status.exit_code()?
      }
    }?
    assert codes == [0, 0, 0] and support.names(data / "environments")? == []
  }
}

# Repeat the operation while the first one is between two steps, as a client does that lost the connection.
proc repeat_meanwhile(step: Str) -> Result[Unit, Error] {
  if step == "files" {
    let entry = fs.cwd()? / "bin/boxes"
    let out = Path(env.get("BOXES_DATA")?).parent() / "repeated"
    run sh -c r"""(: >"$2.part"; "$0" --operation "$1" fork box --count 2 >>"$2.part"; mv "$2.part" "$2") >/dev/null 2>&1 & """ $entry $ID $out
    support.appears(Path(f"{out}.part"))?
    time.sleep(500ms)?
    if out.exists()? { test.fail("the repeated command did not wait") }
  }
  Ok()
}

test repeating_a_running_operation_waits_for_its_result {
  tempdir dir {
    let data = support.data_directory(dir)?
    let _ = support.succeed(data, ["new", "box", "--template", "native"])?
    let root = fs.cwd()?
    let programs = engine.Programs(git: root / ".tools/bin/git", tmux: root / ".tools/bin/tmux")
    let directory = engine.DataDirectory(path: data, explicit: true)
    let names = env ({BOXES_DATA: data}) { engine.fork(directory, "box", engine.Numbered(2), true, programs, engine.operation_id(ID, ["fork", "box", "--count", "2"])?, repeat_meanwhile)? }?
    support.appears(dir / "repeated")?
    assert names == ["box-1", "box-2"] and (dir / "repeated").read_text()? == "box-1\nbox-2\n"
    assert support.names(data / "environments")?.len() == 3
  }
}
