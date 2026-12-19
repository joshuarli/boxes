##! Run one lifecycle change and kill this process, without cleanup, after a named step.
##! For tests. Usage: crash_change.xsh new|rm|stop DATA NAME STEP

use engine
use templates

proc die_at(step: Str) -> Result[Unit, Error] {
  if step == args[3] { process.kill(process.current_pid()?, "KILL")? }
  Ok()
}

cli main(action: Str, directory: Path, name: Str, _step: Str) {
  let data = engine.DataDirectory(path: directory, explicit: true)
  let root = process.script_path()?.resolve()?.parent().parent()
  let programs = engine.Programs(git: root / ".tools/bin/git", tmux: root / ".tools/bin/tmux")
  match action {
    "new" => engine.create(data, name, templates.load(root / "templates", "native")?, programs, die_at)?
    "stop" => engine.stop(data, name, programs, die_at)?
    else => engine.remove(data, name, true, programs, die_at)?
  }
}
