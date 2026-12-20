##! Run the boxes command against a disposable data directory.

## How a command ended.
export type Outcome = {code: Int, stdout: Str, stderr: Str}

## An empty data directory, configured explicitly.
export proc data_directory(dir: Path) -> Result[Path, Error] {
  let data = dir / "data"
  data.mkdir()?
  (data / ".boxes-data").write("")?
  Ok(data)
}

## Run boxes and report how it ended.
export proc boxes(data: Path, argv: List[Str]) -> Result[Outcome, Error] {
  let entry = fs.cwd()? / "bin/boxes"
  let out = env ({BOXES_DATA: data}) { run.capture --text $entry @argv }?
  Ok(Outcome(code: out.status.exit_code()?, stdout: out.stdout, stderr: out.stderr))
}

## Run boxes, fail the test unless it succeeds, and return its output.
export proc succeed(data: Path, argv: List[Str]) -> Result[Str, Error] {
  let out = boxes(data, argv)?
  if out.code != 0 { test.fail(f"boxes {argv.join(" ")} exited {out.code}: {out.stderr}") }
  Ok(out.stdout)
}

## Run one change of the environment `box` and kill it after a step.
export proc killed_after(action: Str, data: Path, step: Str) -> Result[Unit, Error] {
  signalled_after(action, data, step, "KILL")
}

## Run one change of the environment `box` and send it a signal after a step.
export proc signalled_after(action: Str, data: Path, step: Str, signal: Str) -> Result[Unit, Error] {
  let root = fs.cwd()?
  let xsh = root / ".tools/bin/xsh"
  let out = env ({XSH_MODULE_PATH: root / "lib"}) { run.capture --text $xsh tools/crash_change.xsh -- $action $data box $step $signal }?
  if out.status.ok { test.fail(f"{action} was not killed after {step}") }
  if out.stderr != "" { test.fail(f"{action} failed before {step}: {out.stderr}") }
  Ok()
}

## The flags a copy needs here: none where the filesystem can clone, as on APFS, and `--full-copy` elsewhere.
export proc copy_flags(dir: Path) -> Result[List[Str], Error] {
  (dir / "probe").write("x")?
  match fs.copy_file(dir / "probe", dir / "clone", reflink: "always") {
    Ok(_) => Ok([])
    Err(_) => Ok(["--full-copy"])
  }
}

## Wait for a file that another process writes.
export proc appears(target: Path) -> Result[Unit, Error] {
  for _i in range(200) {
    if target.exists()? { return Ok() }
    time.sleep(50ms)?
  }
  test.fail(f"{target} did not appear")
  Ok()
}

## The names in a directory.
export proc names(directory: Path) -> Result[List[Str], Error] {
  Ok(fs.children(directory)? |> map .name |> sort())
}
