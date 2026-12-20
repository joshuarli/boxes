##! Run one lifecycle change and send this process a signal after a named step. KILL allows no cleanup.
##! For tests. Usage: crash_change.xsh ACTION DATA NAME STEP SIGNAL
##! Copies are made of and from NAME: the snapshot `saved`, the environment `restored` and six forks.

use engine
use templates

proc die_at(step: Str) -> Result[Unit, Error] {
  if step == args[3] { process.kill(process.current_pid()?, args[4])? }
  Ok()
}

cli main(action: Str, directory: Path, name: Str, _step: Str, _signal: Str) {
  let data = engine.DataDirectory(path: directory, explicit: true)
  let root = process.script_path()?.resolve()?.parent().parent()
  let programs = engine.Programs(git: root / ".tools/bin/git", tmux: root / ".tools/bin/tmux")
  match action {
    "new" => engine.create(data, name, templates.load(root / "templates", "native")?, programs, die_at)?
    "fork" => { let _ = engine.fork(data, name, engine.Numbered(6), true, programs, die_at)? }
    "save" => engine.save(data, name, "saved", true, programs, die_at)?
    "restore" => engine.restore(data, "restored", "saved", true, programs, die_at)?
    "forget" => engine.forget(data, "saved", programs, die_at)?
    "stop" => engine.stop(data, name, programs, die_at)?
    else => engine.remove(data, name, true, programs, die_at)?
  }
}
