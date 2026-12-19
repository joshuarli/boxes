##! boxes: personal remote development environments.

use options
use doctor

const VERSION = "0.1.0"

proc run_doctor(selected: options.DoctorOptions) [env, fs, io, process, error] -> Result[Int, Error] {
  let root = process.script_path()?.resolve()?.parent().parent()
  let host = env.get_or("BOXES_HOST", "boxes")?
  let report = doctor.examine(root / ".tools/bin/ssh", if selected.local { null } else { host })
  if selected.json {
    print (json.encode(report)?)
  } else {
    print (doctor.render(report))
  }
  Ok(if report.ok { 0 } else { 1 })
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
  options.Doctor(selected) => { exit run_doctor(selected)? }
}
