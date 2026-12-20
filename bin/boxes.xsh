##! boxes: personal remote development environments.

use doctor
use engine
use options
use templates

const VERSION = "0.1.0"
const SCHEMA = 1
# The status env, nohup and container runtimes use for their own failure, as opposed to the command's.
const EXEC_FAILED = 125

const POLL = 200ms
const CHUNK = 65536
# The reader, such as head, has seen enough. 141 is what a shell reports for a program that SIGPIPE ended.
const EPIPE = 32

type Listing = {schema: Int, environments: List[engine.Environment]}
type SnapshotListing = {schema: Int, snapshots: List[engine.Snapshot]}
type JobListing = {schema: Int, jobs: List[engine.Job]}

proc tools_root() [fs, process, error] -> Result[Path, Error] {
  Ok(process.script_path()?.resolve()?.parent().parent())
}

proc data_directory() [env, error] -> Result[engine.DataDirectory, Error] {
  let configured = env.get_or("BOXES_DATA", "")?
  if configured != "" {
    if !configured.starts_with("/") { return Err(engine.LifecycleError.Refused("BOXES_DATA must be an absolute path")) }
    return Ok(engine.DataDirectory(path: Path(configured), explicit: true))
  }
  let home = env.get_or("HOME", "")?
  let data_home = env.get_or("XDG_DATA_HOME", if home == "" { "" } else { f"{home}/.local/share" })?
  if !data_home.starts_with("/") { return Err(engine.LifecycleError.Refused("set HOME or BOXES_DATA to an absolute path")) }
  Ok(engine.DataDirectory(path: Path(data_home) / "boxes", explicit: false))
}

proc programs() -> Result[engine.Programs, Error] {
  let bin = tools_root()? / ".tools/bin"
  Ok(engine.Programs(git: bin / "git", tmux: bin / "tmux"))
}

proc proceed(step: Str) -> Result[Unit, Error] {
  Ok()
}

proc run_doctor(selected: options.DoctorOptions) [env, fs, io, process, error] -> Result[Int, Error] {
  let host = env.get_or("BOXES_HOST", "boxes")?
  let report = doctor.examine(tools_root()? / ".tools/bin/ssh", if selected.local { null } else { host })
  if selected.json {
    print (json.encode(report)?)
  } else {
    print (doctor.render(report))
  }
  Ok(if report.ok { 0 } else { 1 })
}

proc run_new(selected: options.NewOptions) -> Result[Int, Error] {
  if selected.snapshot != "" {
    engine.restore(data_directory()?, selected.name, selected.snapshot, selected.full_copy, programs()?, proceed)?
    return Ok(0)
  }
  let chosen = templates.load(tools_root()? / "templates", selected.template)?
  engine.create(data_directory()?, selected.name, chosen, programs()?, proceed)?
  Ok(0)
}

proc run_list(as_json: Bool) -> Result[Int, Error] {
  let found = engine.environments(data_directory()?)?
  if as_json {
    print (json.encode(Listing(schema: SCHEMA, environments: found))?)
    return Ok(0)
  }
  for item in found {
    let unfinished = if item.operation == "" { "" } else { f"  ({item.operation})" }
    print f"{item.name}  {item.state}  {item.isolation}{unfinished}"
  }
  Ok(0)
}

proc run_inspect(selected: options.InspectOptions) -> Result[Int, Error] {
  let found = engine.environment(data_directory()?, selected.name)?
  if selected.json {
    print (json.encode({...found, schema: SCHEMA})?)
    return Ok(0)
  }
  print f"name       {found.name}"
  print f"id         {found.id}"
  print f"isolation  {found.isolation}"
  print f"state      {found.state}"
  print f"template   {found.template}"
  print f"created    {found.created}"
  print f"workspace  {found.workspace}"
  if found.operation != "" { print f"unfinished {found.operation}" }
  Ok(0)
}

# Replaces this process, so it returns only when the command could not be started.
proc start(argv: List[Str]) -> Int {
  match unix.exec(process.command_argv(argv[0], argv)) {
    Ok(_) => 0
    Err(failure) => {
      eprint f"boxes: exec: {argv[0]}: {failure.message}"
      if failure is NotFound { 127 } else { 126 }
    }
  }
}

proc run_exec(selected: options.ExecOptions) -> Result[Int, Error] {
  let found = engine.running_environment(data_directory()?, selected.name)?
  cd (Path(found.workspace)) {
    env ({BOXES_ENVIRONMENT: selected.name}) { start(selected.argv) }?
  }
}

proc run_detach(selected: options.ExecOptions) -> Result[Int, Error] {
  let number = engine.start_job(data_directory()?, programs()?.tmux, selected.name, selected.argv)?
  print f"{number}"
  Ok(0)
}

proc run_jobs_list(selected: options.InspectOptions) -> Result[Int, Error] {
  let found = engine.jobs(data_directory()?, programs()?.tmux, selected.name)?
  if selected.json {
    print (json.encode(JobListing(schema: SCHEMA, jobs: found))?)
    return Ok(0)
  }
  for item in found {
    let ended = if item.status == null { "" } else { f" {item.status}" }
    print f"{item.job}  {item.state}{ended}  {item.command.join(" ")}"
  }
  Ok(0)
}

proc copy_new(fd: Int) -> Result[Unit, Error] {
  while true {
    let piece = unix.read_fd(fd, CHUNK)?
    if piece.len() == 0 { break }
    io.write_stdout_bytes(piece)?
  }
  io.flush_stdout()
}

proc run_logs(selected: options.LogsOptions) -> Result[Int, Error] {
  let data = data_directory()?
  let tmux = programs()?.tmux
  var found = engine.job(data, tmux, selected.name, selected.job)?
  let log_file = engine.job_log(data, selected.name, selected.job)?
  while selected.follow and found.state == engine.Running and !log_file.exists()? {
    time.sleep(POLL)?
    found = engine.job(data, tmux, selected.name, selected.job)?
  }
  if !log_file.exists()? { return Ok(0) }
  let fd = unix.open_fd(log_file)?
  defer unix.close_fd(fd)
  copy_new(fd)?
  while selected.follow and found.state == engine.Running {
    time.sleep(POLL)?
    # Ask before copying, so that what the job wrote last is not missed.
    found = engine.job(data, tmux, selected.name, selected.job)?
    copy_new(fd)?
  }
  Ok(0)
}

proc run_wait(selected: options.JobOptions) -> Result[Int, Error] {
  let data = data_directory()?
  let tmux = programs()?.tmux
  var found = engine.job(data, tmux, selected.name, selected.job)?
  while found.state == engine.Running {
    time.sleep(POLL)?
    found = engine.job(data, tmux, selected.name, selected.job)?
  }
  let status = found.status
  if status == null {
    eprint f"boxes: job {selected.job} of {selected.name} was {found.state}; its status is not known"
    return Ok(EXEC_FAILED)
  }
  Ok(status)
}

proc run_kill(selected: options.JobOptions) -> Result[Int, Error] {
  engine.kill_job(data_directory()?, programs()?.tmux, selected.name, selected.job)?
  Ok(0)
}

proc run_connect(name: Str) -> Result[Int, Error] {
  if !unix.isatty(0) { return Err(engine.LifecycleError.Refused("connect needs a terminal")) }
  let data = data_directory()?
  let found = engine.running_environment(data, name)?
  (data.path / "tmux").mkdir(parents: true)?
  # tmux refuses to start a session inside another one that it can see.
  let argv = ["env", "-u", "TMUX", "-u", "TMUX_PANE", programs()?.tmux.display(), "-S", engine.session_socket(data, found.id).display(), "new-session", "-A", "-s", name]
  cd (Path(found.workspace)) {
    env ({BOXES_ENVIRONMENT: name}) { start(argv) }?
  }
}

proc run_stop(name: Str) -> Result[Int, Error] {
  engine.stop(data_directory()?, name, programs()?, proceed)?
  Ok(0)
}

proc run_start(name: Str) -> Result[Int, Error] {
  engine.start(data_directory()?, name, programs()?)?
  Ok(0)
}

proc run_remove(selected: options.RemoveOptions) -> Result[Int, Error] {
  engine.remove(data_directory()?, selected.name, selected.discard, programs()?, proceed)?
  Ok(0)
}

proc run_fork(selected: options.ForkOptions) -> Result[Int, Error] {
  let wanted = if selected.count == 0 { engine.Named(selected.new_name) } else { engine.Numbered(selected.count) }
  for name in engine.fork(data_directory()?, selected.name, wanted, selected.full_copy, programs()?, proceed)? { print (name) }
  Ok(0)
}

proc run_snapshot_save(selected: options.SaveOptions) -> Result[Int, Error] {
  engine.save(data_directory()?, selected.name, selected.snapshot, selected.full_copy, programs()?, proceed)?
  Ok(0)
}

proc run_snapshot_list(as_json: Bool) -> Result[Int, Error] {
  let found = engine.snapshots(data_directory()?)?
  if as_json {
    print (json.encode(SnapshotListing(schema: SCHEMA, snapshots: found))?)
    return Ok(0)
  }
  for item in found {
    let unfinished = if item.operation == "" { "" } else { f"  ({item.operation})" }
    print f"{item.name}  {item.environment}  {item.created}{unfinished}"
  }
  Ok(0)
}

proc run_snapshot_remove(name: Str) -> Result[Int, Error] {
  engine.forget(data_directory()?, name, programs()?, proceed)?
  Ok(0)
}

proc finish(outcome: Result[Int, Error], failure_status: Int) -> Result[Int, Error] {
  match outcome {
    Ok(status) => Ok(status)
    Err(failure) => {
      eprint f"boxes: {failure.message}"
      Ok(failure_status)
    }
  }
}

on SIGINT [io] {
  eprint "boxes: interrupted"
  exit 130
}

on SIGTERM [io] {
  eprint "boxes: terminated"
  exit 143
}

match options.parse_request(args) {
  options.Help => print (options.reference())
  options.CommandHelp(name) => print (options.command_help(name))
  options.Version => {
    print f"boxes {VERSION}"
    if unix.isatty(1) { print (options.FOOTER) }
  }
  options.Misuse(message) => {
    eprint f"boxes: {message}"
    eprint "Run 'boxes -h' for usage."
    exit 2
  }
  options.New(selected) => { exit finish(run_new(selected), 1)? }
  options.List(as_json) => { exit finish(run_list(as_json), 1)? }
  options.Inspect(selected) => { exit finish(run_inspect(selected), 1)? }
  options.Exec(selected) => { exit finish(run_exec(selected), EXEC_FAILED)? }
  options.Detach(selected) => { exit finish(run_detach(selected), EXEC_FAILED)? }
  options.JobsList(selected) => { exit finish(run_jobs_list(selected), 1)? }
  options.JobsLogs(selected) => {
    match run_logs(selected) {
      Err(failure) if failure.errno == EPIPE => { exit 141 }
      outcome => { exit finish(outcome, 1)? }
    }
  }
  options.JobsWait(selected) => { exit finish(run_wait(selected), EXEC_FAILED)? }
  options.JobsKill(selected) => { exit finish(run_kill(selected), 1)? }
  options.Connect(name) => { exit finish(run_connect(name), 1)? }
  options.Stop(name) => { exit finish(run_stop(name), 1)? }
  options.Start(name) => { exit finish(run_start(name), 1)? }
  options.Remove(selected) => { exit finish(run_remove(selected), 1)? }
  options.Fork(selected) => { exit finish(run_fork(selected), 1)? }
  options.SnapshotSave(selected) => { exit finish(run_snapshot_save(selected), 1)? }
  options.SnapshotList(as_json) => { exit finish(run_snapshot_list(as_json), 1)? }
  options.SnapshotRemove(name) => { exit finish(run_snapshot_remove(name), 1)? }
  options.Doctor(selected) => { exit finish(run_doctor(selected), 1)? }
}
