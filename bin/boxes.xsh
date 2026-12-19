##! boxes: personal remote development environments.

use doctor
use engine
use options
use templates

const VERSION = "0.1.0"
const SCHEMA = 1
# The status env, nohup and container runtimes use for their own failure, as opposed to the command's.
const EXEC_FAILED = 125

type Listing = {schema: Int, environments: List[engine.Environment]}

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
  let chosen = templates.load(tools_root()? / "templates", selected.template)?
  engine.create(data_directory()?, selected.name, chosen, proceed)?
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

proc replace_process(workspace: Path, selected: options.ExecOptions) -> Result[Unit, Error] {
  cd (workspace) {
    env ({BOXES_ENVIRONMENT: selected.name}) { unix.exec(process.command_argv(selected.argv[0], selected.argv))? }?
  }?
  Ok()
}

proc run_exec(selected: options.ExecOptions) -> Result[Int, Error] {
  let workspace = engine.usable_workspace(data_directory()?, selected.name)?
  match replace_process(workspace, selected) {
    Ok(_) => Ok(0)
    Err(failure) => {
      eprint f"boxes: exec: {selected.argv[0]}: {failure.message}"
      Ok(if failure is NotFound { 127 } else { 126 })
    }
  }
}

proc run_remove(selected: options.RemoveOptions) -> Result[Int, Error] {
  engine.remove(data_directory()?, selected.name, selected.discard, tools_root()? / ".tools/bin/git", proceed)?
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
  options.Remove(selected) => { exit finish(run_remove(selected), 1)? }
  options.Doctor(selected) => { exit finish(run_doctor(selected), 1)? }
}
