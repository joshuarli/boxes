##! What a disk image may not carry to another machine.

const KEY_TEXT_LIMIT = 1048576
const KEY_FIRST_LINE = r"-----BEGIN ([A-Z]+ )*PRIVATE KEY-----[[:space:]]*[A-Za-z0-9+/]{40}"
const MACHINE_STATE = [
  "etc/machine-id", "var/lib/dbus/machine-id",
  "var/lib/seedrng", "var/lib/urandom", "var/lib/random-seed", "var/lib/misc/random-seed",
  "var/lib/tailscale", "var/cache/tailscale",
  "var/lib/dhcpcd", "etc/dhcpcd.duid",
  "etc/passwd-", "etc/shadow-", "etc/group-", "etc/gshadow-",
  "root/.ash_history", "home/josh/.ash_history", "root/install.log",
]

proc files_below(top: Path) -> Result[List[Path], Error] {
  match fs.stat(top, follow_symlinks: false) {
    Ok(found) if found.kind == "dir" => Ok([entry.path for entry in fs.walk(top, gitignore: false, hidden: true)? if entry.kind != "dir"])
    Ok(_) => Ok([top])
    Err(is NotFound) => Ok([])
    Err(failure) => Err(failure)
  }
}

# `!` before a hash locks the account but still carries the hash.
pure password_hashes(name: Str, text: Str) -> List[Str] {
  let rows = [line.split(":") for line in text.lines() if line != ""]
  [f"password of {row[0]} in {name}" for row in rows if row.len() < 2 or !rx"^([!*]+|x)$".matches(row[1])]
}

proc private_keys(root: Path) -> Result[List[Str], Error] {
  var found: List[Str] = []
  for entry in fs.walk(root, gitignore: false, hidden: true)? {
    if entry.kind != "file" or entry.size > KEY_TEXT_LIMIT { continue }
    let data = entry.path.read_bytes()?
    if data.find(b"PRIVATE KEY-----") == null or data.find(b"\0") != null { continue }
    if !regex.find_bytes(KEY_FIRST_LINE, data, extended: true)?.is_empty() { found += [f"private key {entry.path.relative_to(root)}"] }
  }
  Ok(found)
}

## Everything below `root`, the mounted root filesystem of an image, that must be unique to a machine or stay secret.
## `authorized` is the one public key that may log in.
export proc findings(root: Path, authorized: Str) -> Result[List[Str], Error] {
  var found: List[Str] = []
  for name in MACHINE_STATE { found += [f"machine state {file.relative_to(root)}" for file in files_below(root / name)?] }
  found += [f"host key {file.relative_to(root)}" for file in root.glob("etc/ssh/ssh_host_*")?]
  found += [f"log {file.relative_to(root)}" for file in files_below(root / "var/log")?]
  for name in ["etc/passwd", "etc/shadow"] { found += password_hashes(name, (root / name).read_text()?) }
  found += private_keys(root)?
  for home in ["root", "home/josh"] {
    let file = root / home / ".ssh/authorized_keys"
    let wanted = if home == "root" { "" } else { authorized.trim() }
    let actual = if file.exists()? { file.read_text()?.trim() } else { "" }
    if actual != wanted { found += [f"unexpected keys in {home}/.ssh/authorized_keys"] }
  }
  Ok(found)
}
