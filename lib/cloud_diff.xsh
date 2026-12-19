##! Compare a resource as declared with the resource Google reports.
##!
##! Both sides are flat maps from a field's path to its value as text, such as
##! `networkInterfaces.0.stackType` to `IPV4_IPV6`.

const API_PREFIX = "https://www.googleapis.com/compute/v1/"

## What one resource should look like. `defaults` are values Google fills in when nothing is declared.
## `output` names fields only Google sets, each covering everything below it. A reported field that
## none of the three covers is a difference.
export type Expected = {
  address: Str,
  declared: Map[Str],
  defaults: Map[Str],
  output: List[Str],
}

## `null` means the field is absent on that side.
export type Difference = {address: Str, path: Str, declared: Str?, observed: Str?}

pure text_of(value: Any) -> Str {
  match value {
    text is Str => if text.starts_with(API_PREFIX) { text.byte_slice(API_PREFIX.byte_len()) } else { text }
    flag is Bool => if flag { "true" } else { "false" }
    number is Int => f"{number}"
    number is Float => f"{number}"
    else => ""
  }
}

pure below(at: Str, name: Str) -> Str {
  if at == "" { name } else { f"{at}.{name}" }
}

## The resource as paths and text. Order in a list of plain values does not matter.
export pure flatten(value: Any, at: Str) -> Map[Str] {
  var flat: Map[Str] = {}
  match value {
    fields is Map[Any] => {
      for {key: name, value: inner} in fields { flat = {...flat, ...flatten(inner, below(at, name))} }
    }
    items is List[Any] => {
      if items.is_empty() { return flat }
      if items[0] is Map[Any] {
        for index, item in items { flat = {...flat, ...flatten(item, below(at, f"{index}"))} }
      } else {
        flat = flat.set(at, ([text_of(item) for item in items] |> sort).join(", "))
      }
    }
    else => { flat = flat.set(at, text_of(value)) }
  }
  flat
}

## The value at a path, or null when the field is absent.
export pure value_at(fields: Map[Str], path: Str) -> Str? {
  if path in fields { fields.get(path) ?? "" } else { null }
}

pure covered(path: Str, names: List[Str]) -> Bool {
  true in [path == name or path.starts_with(f"{name}.") for name in names]
}

## Every way the reported resource departs from what is expected.
export pure compare(expected: Expected, observed: Map[Str]?) -> List[Difference] {
  if observed == null { return [Difference(address: expected.address, path: "", declared: "exists", observed: null)] }
  var found: List[Difference] = []
  for {key: path, value: want} in expected.declared {
    let have = value_at(observed, path)
    # Google omits a field that is false.
    if have != want and !(have == null and want == "false") {
      found += [Difference(address: expected.address, path:, declared: want, observed: have)]
    }
  }
  for {key: path, value: have} in observed {
    if path in expected.declared or covered(path, expected.output) { continue }
    let default = value_at(expected.defaults, path)
    let empty = have == "" or have == "false"
    if have != default and !(default == null and empty) {
      found += [Difference(address: expected.address, path:, declared: default, observed: have)]
    }
  }
  found
}
