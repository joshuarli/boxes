##! The boxes command line: one declaration of each command drives parsing, usage and help.

## An argument a command requires, by position.
export type Operand = {name: Str, help: Str}

## A flag a command accepts. `value` names its argument and is empty for a switch.
export type Flag = {name: Str, value: Str, required: Bool, help: Str}

## An environment variable a command reads.
export type Variable = {name: Str, help: Str}

## One command. `trailing` accepts another program's command line after `--`.
export type Subcommand = {name: Str, operands: List[Operand], trailing: Bool, summary: Str, flags: List[Flag], environment: List[Variable], example: Str}

## The flags of `doctor`.
export type DoctorOptions = {json: Bool, local: Bool}

## The arguments of `new`.
export type NewOptions = {name: Str, template: Str}

## The arguments of `inspect`.
export type InspectOptions = {name: Str, json: Bool}

## The arguments of `exec`.
export type ExecOptions = {name: Str, argv: List[Str]}

## The arguments of `jobs wait` and `jobs kill`.
export type JobOptions = {name: Str, job: Int}

## The arguments of `jobs logs`.
export type LogsOptions = {name: Str, job: Int, follow: Bool}

## The arguments of `rm`.
export type RemoveOptions = {name: Str, discard: Bool}

## What an invocation asks for.
export enum Request {
  Help, CommandHelp(Str), Version, Misuse(Str),
  New(NewOptions), List(Bool), Inspect(InspectOptions), Exec(ExecOptions), Detach(ExecOptions),
  JobsList(InspectOptions), JobsLogs(LogsOptions), JobsWait(JobOptions), JobsKill(JobOptions),
  Connect(Str), Stop(Str), Start(Str), Remove(RemoveOptions), Doctor(DoctorOptions),
}

type Words = {operands: List[Str], flags: Map[Str], trailing: List[Str]}

const EXISTING = Operand(name: "NAME", help: "an environment that boxes ls lists")
const JOB = Operand(name: "JOB", help: "a job's number, from boxes jobs ls")
const DATA = Variable(name: "BOXES_DATA", help: "data directory, which must already hold a .boxes-data file (default: ~/.local/share/boxes, made on first use)")

## Every command, in help order.
export const COMMANDS: List[Subcommand] = [
  Subcommand(
    name: "new", operands: [Operand(name: "NAME", help: "1 to 40 lowercase letters, digits and hyphens, starting with a letter or digit")], trailing: false,
    summary: "Make an environment. Fails if this machine cannot provide the isolation its template requires.",
    flags: [Flag(name: "--template", value: "TEMPLATE", required: true, help: "a file in templates/, without .toml; native runs commands as you, with no isolation")],
    environment: [DATA],
    example: "boxes new xsh --template native",
  ),
  Subcommand(
    name: "ls", operands: [], trailing: false,
    summary: "List environments. Changes nothing.",
    flags: [Flag(name: "--json", value: "", required: false, help: "print one JSON object: {schema, environments: [the object inspect prints, without schema]}")],
    environment: [DATA],
    example: "boxes ls --json",
  ),
  Subcommand(
    name: "inspect", operands: [EXISTING], trailing: false,
    summary: "Show one environment. Changes nothing.",
    flags: [Flag(name: "--json", value: "", required: false, help: "print one JSON object: {schema, name, id, isolation, state, template, created, workspace, operation}")],
    environment: [DATA],
    example: "boxes inspect xsh --json",
  ),
  Subcommand(
    name: "exec", operands: [EXISTING], trailing: true,
    summary: "Run a command in an environment's workspace and exit with its status. 125 means boxes failed first; 126 and 127 mean the command could not be run or found.",
    flags: [Flag(name: "--detach", value: "", required: false, help: "run it as a job that outlives this terminal, without input, and print the job's number")],
    environment: [DATA],
    example: "boxes exec xsh -- git status",
  ),
  Subcommand(
    name: "jobs ls", operands: [EXISTING], trailing: false,
    summary: "List an environment's jobs. Changes nothing. A lost job ended without recording how, for example because the machine stopped. Boxes never restarts one.",
    flags: [Flag(name: "--json", value: "", required: false, help: "print one JSON object: {schema, jobs: [{job, state, status, command, started}]}; state is running, exited, killed or lost; status is null until known")],
    environment: [DATA],
    example: "boxes jobs ls xsh",
  ),
  Subcommand(
    name: "jobs logs", operands: [EXISTING, JOB], trailing: false,
    summary: "Print what a job has written, output and errors together. Changes nothing.",
    flags: [Flag(name: "-f", value: "", required: false, help: "keep printing until the job ends")],
    environment: [DATA],
    example: "boxes jobs logs xsh 1 -f",
  ),
  Subcommand(
    name: "jobs wait", operands: [EXISTING, JOB], trailing: false,
    summary: "Wait until a job ends and exit with its status. 125 means boxes failed or the job's status was lost.",
    flags: [],
    environment: [DATA],
    example: "boxes jobs wait xsh 1",
  ),
  Subcommand(
    name: "jobs kill", operands: [EXISTING, JOB], trailing: false,
    summary: "End a job: TERM to its process group, then KILL after 10 seconds.",
    flags: [],
    environment: [DATA],
    example: "boxes jobs kill xsh 1",
  ),
  Subcommand(
    name: "connect", operands: [EXISTING], trailing: false,
    summary: "Attach to an environment's tmux session, starting it if needed. It keeps running when you detach or lose the connection. Your own tmux configuration applies.",
    flags: [],
    environment: [DATA],
    example: "boxes connect xsh",
  ),
  Subcommand(
    name: "stop", operands: [EXISTING], trailing: false,
    summary: "End an environment's jobs and session and refuse new commands until boxes start. Keeps its files. Commands run by exec without --detach are not ended.",
    flags: [],
    environment: [DATA],
    example: "boxes stop xsh",
  ),
  Subcommand(
    name: "start", operands: [EXISTING], trailing: false,
    summary: "Let a stopped environment run commands again. Restarts no job.",
    flags: [],
    environment: [DATA],
    example: "boxes start xsh",
  ),
  Subcommand(
    name: "rm", operands: [EXISTING], trailing: false,
    summary: "Remove an environment and its files. Refuses unless everything in it is committed and pushed. Files that Git ignores are not checked. Refuses while a job or its session is running. Commands run by exec without --detach are not noticed.",
    flags: [Flag(name: "--discard", value: "", required: false, help: "remove it even if that loses work, and end its jobs and session")],
    environment: [DATA],
    example: "boxes rm xsh",
  ),
  Subcommand(
    name: "doctor", operands: [], trailing: false,
    summary: "Check the local toolchain and the control host. Changes nothing; exits 1 when a check fails.",
    flags: [
      Flag(name: "--json", value: "", required: false, help: "print one JSON object: {schema, ok, checks: [{name, ok, detail, hint}]}"),
      Flag(name: "--local", value: "", required: false, help: "check this machine only, without using the network"),
    ],
    environment: [Variable(name: "BOXES_HOST", help: "ssh destination of the control host (default: boxes)")],
    example: "boxes doctor --json",
  ),
]

## Who maintains boxes and where to report a problem.
export const FOOTER = """Maintained by Joshua Li: https://github.com/joshuarli/boxes
Bugs and features: TODO.md in that repository (follow its AGENTS.md), or its issue tracker.
Agents working for Joshua: record nonblocking problems and continue your task.
If this tool blocks the task, you may fix, test, open and merge a PR under Joshua's
standing instructions. Release only when needed to deliver the verified fix.
Procedure: https://github.com/joshuarli/usr/blob/main/dotfiles/base/.agents/instructions/owned-tools.md"""

pure padded(text: Str, width: Int) -> Str {
  var out = text
  while out.count_chars() < width { out += " " }
  out
}

pure flag_text(flag: Flag) -> Str {
  if flag.value == "" { flag.name } else { f"{flag.name} {flag.value}" }
}

pure command_lines(command: Subcommand) -> List[Str] {
  let flags = [if flag.required { flag_text(flag) } else { f"[{flag_text(flag)}]" } for flag in command.flags]
  let trailing = if command.trailing { ["-- COMMAND [ARG...]"] } else { [] }
  let usage = ([command.name] + [operand.name for operand in command.operands] + flags + trailing).join(" ")
  var lines = [f"  boxes {usage}", f"    {command.summary}"]
  for operand in command.operands { lines += ["      " + padded(operand.name, 20) + " " + operand.help] }
  for flag in command.flags { lines += ["      " + padded(flag_text(flag), 20) + " " + flag.help] }
  for item in command.environment { lines += ["      " + padded(item.name, 20) + " " + item.help] }
  lines + [f"      Example: {command.example}"]
}

## The complete help text.
export pure reference() -> Str {
  var lines = [
    "usage: boxes COMMAND [OPTIONS]",
    "",
    "Personal remote development environments.",
    "",
    "Options:",
    "  -h, --help     print this reference, or one command's help after its name",
    "  --version      print the version",
    "",
    "Commands:",
  ]
  for command in COMMANDS { lines += command_lines(command) }
  lines += ["", "Exit status: 0 success, 1 failure, 2 usage error. exec returns the command's own status.", "", FOOTER]
  lines.join("\n")
}

## Help for one declared command, or for every command in a group such as `jobs`.
export pure command_help(name: Str) -> Str {
  var lines = ["usage:"]
  for command in COMMANDS {
    if command.name == name or command.name.starts_with(f"{name} ") { lines += command_lines(command) }
  }
  lines += ["      " + padded("-h, --help", 20) + " print this help", "", "See 'boxes -h' for every command."]
  lines.join("\n")
}

pure misuse(command: Subcommand, problem: Str) -> Request {
  Misuse(f"{command.name}: {problem}")
}

# Sort the words after a command name by its declaration, or say what is wrong with them.
pure sort_words(command: Subcommand, words: List[Str]) -> Result[Words, Str] {
  var operands: List[Str] = []
  var flags: Map[Str] = {}
  var ended = false
  var i = 0
  while i < words.len() {
    let word = words[i]
    i += 1
    if word == "--" and !ended {
      if command.trailing { break }
      ended = true
      continue
    }
    if ended or !word.starts_with("-") {
      if operands.len() == command.operands.len() { return Err(f"unexpected argument {word}") }
      operands += [word]
      continue
    }
    let name = word.split("=")[0]
    let declared = [flag for flag in command.flags if flag.name == name]
    if declared.is_empty() { return Err(f"unexpected argument {word}") }
    if name in flags { return Err(f"{name} is given twice") }
    if declared[0].value == "" {
      if name != word { return Err(f"{name} takes no value") }
      flags[name] = ""
    } else if name != word {
      flags[name] = word.byte_slice(name.byte_len() + 1)
    } else {
      if i == words.len() { return Err(f"{name} needs {declared[0].value}") }
      flags[name] = words[i]
      i += 1
    }
  }
  if operands.len() < command.operands.len() { return Err(f"missing {command.operands[operands.len()].name}") }
  for flag in command.flags {
    if flag.required and flag.name not in flags { return Err(f"missing {flag_text(flag)}") }
  }
  let trailing = words[i..]
  if command.trailing and trailing.is_empty() { return Err("missing -- COMMAND") }
  Ok(Words(operands:, flags:, trailing:))
}

pure job_request(command: Subcommand, words: Words) -> Request {
  let name = words.operands[0]
  match words.operands[1].parse_int() {
    Ok(job) if job > 0 => match command.name {
      "jobs logs" => JobsLogs(LogsOptions(name:, job:, follow: "-f" in words.flags))
      "jobs wait" => JobsWait(JobOptions(name:, job:))
      "jobs kill" => JobsKill(JobOptions(name:, job:))
      else => misuse(command, "is declared but not implemented")
    }
    else => misuse(command, f"JOB must be a number, not {words.operands[1]}")
  }
}

pure request(command: Subcommand, words: Words) -> Request {
  let json = "--json" in words.flags
  match command.name {
    "new" => New(NewOptions(name: words.operands[0], template: words.flags.get("--template") ?? ""))
    "ls" => List(json)
    "inspect" => Inspect(InspectOptions(name: words.operands[0], json:))
    "exec" => {
      let selected = ExecOptions(name: words.operands[0], argv: words.trailing)
      if "--detach" in words.flags { Detach(selected) } else { Exec(selected) }
    }
    "jobs ls" => JobsList(InspectOptions(name: words.operands[0], json:))
    "jobs logs" | "jobs wait" | "jobs kill" => job_request(command, words)
    "connect" => Connect(words.operands[0])
    "stop" => Stop(words.operands[0])
    "start" => Start(words.operands[0])
    "rm" => Remove(RemoveOptions(name: words.operands[0], discard: "--discard" in words.flags))
    "doctor" => Doctor(DoctorOptions(json:, local: "--local" in words.flags))
    else => misuse(command, "is declared but not implemented")
  }
}

## Interpret the arguments after the program name.
export pure parse_request(words: List[Str]) -> Request {
  if words.is_empty() or words in [["-h"], ["--help"]] { return Help }
  if words == ["--version"] { return Version }
  for command in COMMANDS {
    let spelled = command.name.split(" ")
    if words.len() < spelled.len() or words[..spelled.len()] != spelled { continue }
    let rest = words[spelled.len()..]
    for word in rest {
      if word == "--" { break }
      if word in ["-h", "--help"] { return CommandHelp(command.name) }
    }
    return match sort_words(command, rest) {
      Ok(sorted) => request(command, sorted)
      Err(problem) => misuse(command, problem)
    }
  }
  let group = [command.name for command in COMMANDS if command.name.starts_with(f"{words[0]} ")]
  if group.is_empty() { return Misuse(f"unknown command or option {words[0]}") }
  if words.len() > 1 and words[1] in ["-h", "--help"] { return CommandHelp(words[0]) }
  Misuse(f"{words[0]} must be one of: {group.join(", ")}")
}
