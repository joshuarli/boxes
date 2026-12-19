##! Run one lifecycle change and kill this process, without cleanup, after a named step.
##! For tests. Usage: crash_change.xsh new|rm DATA NAME STEP

use engine
use templates

proc die_at(step: Str) -> Result[Unit, Error] {
  if step == args[3] { process.kill(process.current_pid()?, "KILL")? }
  Ok()
}

cli main(action: Str, directory: Path, name: Str, _step: Str) {
  let data = engine.DataDirectory(path: directory, explicit: true)
  let root = process.script_path()?.resolve()?.parent().parent()
  if action == "new" {
    engine.create(data, name, templates.load(root / "templates", "native")?, die_at)?
  } else {
    engine.remove(data, name, true, root / ".tools/bin/git", die_at)?
  }
}
