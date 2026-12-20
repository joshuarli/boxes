##! List what a mounted image holds and may not. Usage: inspect.xsh ROOT AUTHORIZED_KEY_FILE

use contents

match contents.findings(Path(args[0]), Path(args[1]).read_text()?) {
  Ok(found) => {
    for finding in found { print $finding }
    print f"{found.len()} findings"
    exit 1 unless found.is_empty()
  }
  Err(failure) => {
    print f"not inspected: {failure.message}"
    exit 2
  }
}
