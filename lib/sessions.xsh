##! Programs that outlive the command that started them.
##!
##! Each job and each environment's interactive session has a tmux server of its own, found by its socket.
##! A job therefore gets the environment of the command that started it, and one that fails takes no other
##! with it. The server exits with its last program, so an idle environment costs nothing.

const POLL = 50ms
const CONNECT_LIMIT = 2s
# ECONNREFUSED on macOS and on Linux: the socket file outlived its server.
const REFUSED = [61, 111]

# The program of a job's session. A signal sent to the whole group must not end this shell, which still has
# to record the status. Ignoring it would make the command ignore it too, so it is caught.
const JOB_SCRIPT = r"""directory=$1
shift
unset TMUX TMUX_PANE
trap : HUP INT TERM
"$@" >"$directory/log" 2>&1 </dev/null
status=$?
echo "$status" >"$directory/status.new" && /bin/mv "$directory/status.new" "$directory/status"
"""

error SessionError = Failed

# tmux takes a word that ends in a semicolon as the end of its own command.
pure tmux_word(word: Str) -> Str {
  if word.ends_with(";") { word.byte_slice(0, length: word.byte_len() - 1) + "\\;" } else { word }
}

## Start a command in the current directory and environment. Its output goes to `log` in the directory and,
## when it ends, its exit status to `status`.
export proc start(tmux: Path, socket: Path, directory: Path, argv: List[Str]) -> Result[Unit, Error] {
  let words = [tmux_word(word) for word in ["/bin/sh", "-c", JOB_SCRIPT, "boxes-job", directory.display()] + argv]
  let out = run.capture --text $tmux -S $socket -f /dev/null new-session -d -- @words
  if !out.status.ok { return Err(SessionError.Failed(f"tmux did not start: {out.stderr.trim()}")) }
  Ok()
}

## Whether a server listens at this socket. It does so for as long as its program runs. Starts nothing.
export proc alive(socket: Path) -> Result[Bool, Error] {
  match unix.connect_stream(socket, timeout: CONNECT_LIMIT) {
    Ok(connection) => {
      unix.close_fd(connection)?
      Ok(true)
    }
    Err(is NotFound) => Ok(false)
    Err(failure) => if (failure.errno ?? 0) in REFUSED { Ok(false) } else { Err(failure) }
  }
}

proc still_alive(sockets: List[Path]) -> Result[List[Path], Error] {
  var found: List[Path] = []
  for socket in sockets { if alive(socket)? { found += [socket] } }
  Ok(found)
}

proc signal(tmux: Path, socket: Path, name: Str) -> Result[Unit, Error] {
  let out = run.capture --text $tmux -S $socket list-panes -a -F "#{pane_pid}"
  for line in out.stdout.lines() {
    # The group may have ended since tmux listed it, which is what the signal is for.
    match process.kill_group(line.parse_int()?, name) {
      Ok(_) => {}
      Err(_) => {}
    }
  }
  Ok()
}

## End jobs: TERM, then KILL for those still running after the grace period.
export proc end_jobs(tmux: Path, sockets: List[Path], grace_ms: Int) -> Result[Unit, Error] {
  var left = still_alive(sockets)?
  for socket in left { signal(tmux, socket, "TERM")? }
  let deadline = time.now() + grace_ms
  while !left.is_empty() and time.now() < deadline {
    time.sleep(POLL)?
    left = still_alive(left)?
  }
  for socket in left { signal(tmux, socket, "KILL")? }
  for socket in left { close(tmux, socket)? }
  Ok()
}

## Hang up on everything at this socket, as closing a terminal does, and wait for the server to end.
export proc close(tmux: Path, socket: Path) -> Result[Unit, Error] {
  while alive(socket)? {
    let _ = run.capture --text $tmux -S $socket kill-server
    time.sleep(POLL)?
  }
  Ok()
}
