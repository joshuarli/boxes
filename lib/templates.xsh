##! Templates: files that declare how to make an environment.

## A template that is missing or malformed.
export error TemplateError = Missing | Invalid

## How strongly an environment is separated from its host, weakest first.
export enum Isolation: Str { Native = "native", Container = "container", Vm = "vm" }

## The class as templates and output spell it.
export pure isolation_name(isolation: Isolation) -> Str {
  match isolation {
    Native => "native"
    Container => "container"
    Vm => "vm"
  }
}

## A template and the exact text it was read from.
export type Template = {name: Str, isolation: Isolation, body: Str}

type Declaration = {isolation: Isolation}

## Whether a name is safe as a directory entry and easy to type.
export pure valid_name(name: Str) -> Bool {
  regex.compile("^[a-z0-9][a-z0-9-]{0,39}$")?.matches(name)
}

## Read one template from a directory of them.
export proc load(directory: Path, name: Str) [fs, error] -> Result[Template, Error] {
  let source = directory / f"{name}.toml"
  if !valid_name(name) or !source.exists()? {
    return Err(TemplateError.Missing(f"there is no template {name} in {directory}"))
  }
  let body = source.read_text()?
  let decoded = toml.decode(body)?
  for key in decoded.require(Map[Any])?.keys() {
    if key != "isolation" { return Err(TemplateError.Invalid(f"template {name}: unknown setting {key}")) }
  }
  match decoded.require(Declaration) {
    Ok(declared) => Ok(Template(name:, isolation: declared.isolation, body:))
    Err(failure) => Err(TemplateError.Invalid(f"template {name}: {failure.message}"))
  }
}
