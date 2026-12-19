##! The boxes command line: one declaration of each command drives parsing, usage and help.

## A flag a command accepts.
export type Flag = {name: Str, help: Str}

## One command.
export type Subcommand = {name: Str, summary: Str, flags: List[Flag], environment: List[Flag], example: Str}

## The flags of `doctor`.
export type DoctorOptions = {json: Bool, local: Bool}

## What an invocation asks for.
export enum Request { Help, CommandHelp(Str), Version, Doctor(DoctorOptions), Misuse(Str) }

## Every command, in help order.
export const COMMANDS: List[Subcommand] = [
  Subcommand(
    name: "doctor",
    summary: "Check the local toolchain and the control host. Changes nothing; exits 1 when a check fails.",
    flags: [
      Flag(name: "--json", help: "print one JSON object: {schema, ok, checks: [{name, ok, detail, hint}]}"),
      Flag(name: "--local", help: "check this machine only, without using the network"),
    ],
    environment: [Flag(name: "BOXES_HOST", help: "ssh destination of the control host (default: boxes)")],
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

pure command_lines(command: Subcommand) -> List[Str] {
  let flags = [f"[{flag.name}]" for flag in command.flags].join(" ")
  var lines = [f"  boxes {command.name} {flags}", f"    {command.summary}"]
  for item in command.flags + command.environment {
    lines += ["      " + padded(item.name, 12) + " " + item.help]
  }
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
  lines += ["", "Exit status: 0 success, 1 failure, 2 usage error.", "", FOOTER]
  lines.join("\n")
}

## Help for one declared command.
export pure command_help(name: Str) -> Str {
  var lines = ["usage:"]
  for command in COMMANDS {
    if command.name == name { lines += command_lines(command) }
  }
  lines += ["      -h, --help   print this help", "", "See 'boxes -h' for every command."]
  lines.join("\n")
}

# The first argument the declaration does not allow, as a message.
pure flag_problem(command: Subcommand, words: List[Str]) -> Str? {
  let declared = [flag.name for flag in command.flags]
  var seen: List[Str] = []
  for word in words {
    if word not in declared { return f"{command.name}: unexpected argument {word}" }
    if word in seen { return f"{command.name}: {word} is given twice" }
    seen += [word]
  }
  null
}

## Interpret the arguments after the program name.
export pure parse_request(words: List[Str]) -> Request {
  if words.is_empty() or words in [["-h"], ["--help"]] { return Help }
  if words == ["--version"] { return Version }
  let rest = words[1..]
  for command in COMMANDS {
    if command.name == words[0] {
      if "-h" in rest or "--help" in rest { return CommandHelp(command.name) }
      let problem = flag_problem(command, rest)
      if problem != null { return Misuse(problem) }
      return Doctor(DoctorOptions(json: "--json" in rest, local: "--local" in rest))
    }
  }
  Misuse(f"unknown command or option {words[0]}")
}
