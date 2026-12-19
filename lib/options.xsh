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

const FOOTER = """Maintained by Joshua Li: https://github.com/joshuarli/boxes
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

pure parse_doctor(words: List[Str]) -> Request {
  var json = false
  var local = false
  for word in words {
    match word {
      "--json" if !json => { json = true }
      "--local" if !local => { local = true }
      "--json" | "--local" => { return Misuse(f"doctor: {word} is given twice") }
      else => { return Misuse(f"doctor: unexpected argument {word}") }
    }
  }
  Doctor(DoctorOptions(json:, local:))
}

## Interpret the arguments after the program name.
export pure parse_request(words: List[Str]) -> Request {
  if words.is_empty() or words in [["-h"], ["--help"]] { return Help }
  if words == ["--version"] { return Version }
  let name = words[0]
  if name not in [command.name for command in COMMANDS] {
    return Misuse(f"unknown command or option {name}")
  }
  let rest = words[1..]
  if "-h" in rest or "--help" in rest { return CommandHelp(name) }
  parse_doctor(rest)
}
