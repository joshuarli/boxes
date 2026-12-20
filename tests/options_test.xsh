use options

pure refusal(words: List[Str]) -> Str {
  match options.parse_request(words) {
    options.Misuse(message) => message
    else => "accepted"
  }
}

pure asks_for_help(words: List[Str]) -> Bool {
  match options.parse_request(words) {
    options.Help => true
    else => false
  }
}

test every_documented_example_parses {
  for command in options.COMMANDS {
    let words = command.example.split(" ")
    assert words[0] == "boxes"
    assert refusal(words[1..]) == "accepted"
  }
}

test the_reference_documents_every_command_and_flag {
  let text = options.reference()
  for command in options.COMMANDS {
    assert f"boxes {command.name}" in text
    for operand in command.operands { assert operand.help in text }
    for flag in command.flags { assert flag.help in text }
    for variable in command.environment { assert variable.help in text }
  }
  assert "Maintained by Joshua Li: https://github.com/joshuarli/boxes" in text
}

test help_wins_over_other_arguments {
  assert asks_for_help([]) and asks_for_help(["-h"]) and asks_for_help(["--help"])
  match options.parse_request(["doctor", "--bogus", "-h"]) {
    options.CommandHelp(name) => { assert name == "doctor" }
    else => { test.fail("doctor -h did not ask for help") }
  }
}

test values_and_the_end_of_options_follow_the_usual_forms {
  match options.parse_request(["new", "--template=native", "--", "box"]) {
    options.New(selected) => { assert selected == options.NewOptions(name: "box", template: "native", snapshot: "", full_copy: false) }
    else => { test.fail("new was not accepted") }
  }
  assert refusal(["rm", "box", "--discard=yes"]) == "rm: --discard takes no value"
  assert refusal(["rm", "--", "--discard", "box"]) == "rm: unexpected argument box"
}

test unknown_and_repeated_arguments_are_refused {
  assert refusal(["frobnicate"]) == "unknown command or option frobnicate"
  assert refusal(["doctor", "--bogus"]) == "doctor: unexpected argument --bogus"
  assert refusal(["doctor", "--json", "--json"]) == "doctor: --json is given twice"
  assert refusal(["new", "box"]) == "new: needs either --template TEMPLATE or --snapshot SNAPSHOT"
  assert refusal(["new", "box", "--template"]) == "new: --template needs TEMPLATE"
  assert refusal(["new", "box", "--template", "native", "--snapshot", "s"]) == "new: needs either --template TEMPLATE or --snapshot SNAPSHOT"
  assert refusal(["new", "box", "--template", "native", "--full-copy"]) == "new: --full-copy needs --snapshot SNAPSHOT"
  assert refusal(["fork", "box"]) == "fork: needs either --name NEW_NAME or --count N"
  assert refusal(["fork", "box", "--name", "a", "--count", "2"]) == "fork: needs either --name NEW_NAME or --count N"
  assert refusal(["fork", "box", "--count", "0"]) == "fork: --count must be a positive number, not 0"
  assert refusal(["snapshot", "save", "box"]) == "snapshot save: missing --name SNAPSHOT"
  assert refusal(["new", "box", "--template", "native", "--snapshot", ""]) == "new: --snapshot needs SNAPSHOT"
  assert refusal(["fork", "box", "--name="]) == "fork: --name needs NEW_NAME"
  assert refusal(["rm"]) == "rm: missing NAME"
  assert refusal(["inspect", "a", "b"]) == "inspect: unexpected argument b"
  assert refusal(["exec", "box", "true"]) == "exec: unexpected argument true"
  assert refusal(["exec", "box", "--"]) == "exec: missing -- COMMAND"
}
