##! The containers that environments run in, on this machine's ctrs engine.
##!
##! A container is disposable: its environment's files are directories of this machine, mounted into it. The first
##! command that needs one starts it, and removing it loses only what was written elsewhere, such as in /tmp.

use sessions

# Not DOCKER_HOST: an engine on another machine would mount that machine's directories.
const ENGINE = "unix:///run/ctrs/docker.sock"
const WORKSPACE = "/workspace"
# Where images made for root look for programs, such as /root/.cargo/bin. Nobody is root inside, so it is free.
const HOME = "/root"
const GIT = "/opt/boxes-git"
# How long an unattended check may keep its container.
const CHECK_SECONDS = "600"
const RECORD_LIMIT_MS = 5000

# A process can ask for more privileges than it was given only through a set-user-ID program. Both are refused.
const CONFINED = ["--init", "--cap-drop", "ALL", "--security-opt", "no-new-privileges"]
# The client takes the first key of its detach sequence from the user, by default Ctrl-P.
const TERMINAL = ["--interactive", "--tty", "--detach-keys", "ctrl-@,ctrl-],ctrl-@", "--env", "TERM"]

# The process group of a job is the one that this shell leads.
const JOB_INSIDE = r"""echo $$ >"/tmp/.boxes-job-$0" && exec "$@"
"""
# Like Docker's client, ctrs exits 0 when a signal ends it, which must not look like success.
# A shell gives a command in the background no input, so that has to be kept aside.
const OUTSIDE = r"""exec 3<&0
hit=
ended() {
  hit=$1
  kill "$!" 2>/dev/null
}
trap 'ended 129' HUP
trap 'ended 130' INT
trap 'ended 143' TERM
"$@" <&3 3<&- &
wait "$!"
status=$?
[ -z "$hit" ] || { wait "$!"; status=$hit; }
exit "$status"
"""
# TERM, then KILL for what still runs after so many tenths of a second. A job may not have recorded its group yet.
const END_JOBS = r"""left=$1
shift
while :; do
  some=
  for job; do
    file=/tmp/.boxes-job-$job
    if [ -s "$file" ]; then
      mv "$file" "$file.asked"
      kill -TERM "-$(cat "$file.asked")" 2>/dev/null
    fi
    if [ ! -e "$file.asked" ] || kill -0 "-$(cat "$file.asked")" 2>/dev/null; then some=1; fi
  done
  [ -n "$some" ] && [ "$left" -gt 0 ] || break
  left=$((left - 1))
  sleep 0.1
done
for job; do
  [ ! -e "/tmp/.boxes-job-$job.asked" ] || kill -KILL "-$(cat "/tmp/.boxes-job-$job.asked")" 2>/dev/null
done
:"""

## An engine that is missing, or refused a request.
export error ContainerError = Unavailable | Failed

proc answer(client: Path, words: List[Str]) -> Result[Str, Error] {
  let out = run.capture --text $client client --host $ENGINE @words
  if !out.status.ok { return Err(ContainerError.Failed(f"ctrs {words[0]}: {out.stderr.trim()}")) }
  Ok(out.stdout)
}

pure container(id: Str) -> Str {
  f"boxes-{id}"
}

# Programs such as ssh refuse to run for a user without a name, and no image knows this one. Return the mounts that name it.
proc accounts(directory: Path, user: Str) -> Result[List[Str], Error] {
  (directory / "passwd").write(f"root:x:0:0:root:{HOME}:/bin/sh\nboxes:x:{user}::{HOME}:/bin/sh\nnobody:x:65534:65534:nobody:/:/sbin/nologin\n")?
  (directory / "group").write(f"root:x:0:\nboxes:x:{user.split(":")[1]}:\nnobody:x:65534:\n")?
  Ok(["--volume", f"{directory / "passwd"}:/etc/passwd:ro", "--volume", f"{directory / "group"}:/etc/group:ro"])
}

# Files made inside belong to whoever owns the directory outside.
proc owner(directory: Path) -> Result[Str, Error] {
  let found = fs.stat(directory)?
  Ok(f"{found.uid}:{found.gid}")
}

## Fail unless this machine can run containers.
export proc available(client: Path) -> Result[Unit, Error] {
  if !client.exists()? { return Err(ContainerError.Unavailable(f"there is no {client}, which needs Linux and make setup")) }
  let _ = answer(client, ["version"])?
  Ok()
}

## Download an image unless the engine has it.
export proc fetch(client: Path, image: Str) -> Result[Unit, Error] {
  if answer(client, ["image", "inspect", image]) is Ok(_) { return Ok() }
  eprint f"boxes: downloading {image}"
  let _ = answer(client, ["pull", "--quiet", image])?
  Ok()
}

## Whether an environment's container runs. Starts nothing.
export proc running(client: Path, id: Str) -> Result[Bool, Error] {
  Ok(answer(client, ["ps", "--quiet", "--filter", f"name=^/{container(id)}$"])?.trim() != "")
}

## Start an environment's container unless it runs. `directory` holds the environment's files.
export proc start(client: Path, id: Str, name: Str, image: Str, directory: Path) -> Result[Unit, Error] {
  if running(client, id)? { return Ok() }
  # One that ended, for example because the machine restarted, still has the name.
  remove(client, id)?
  let workspace = directory / "workspace"
  let home = directory / "home"
  home.mkdir(parents: true)?
  let user = owner(workspace)?
  let _ = answer(client, ["run", "--detach"] + CONFINED + accounts(directory, user)? + [
    "--name", container(id), "--hostname", name, "--user", user, "--workdir", WORKSPACE, "--env", f"HOME={HOME}",
    "--volume", f"{workspace}:{WORKSPACE}", "--volume", f"{home}:{HOME}", "--entrypoint", "sleep", image, "infinity",
  ])?
  Ok()
}

## End everything in an environment's container and delete it. Succeeds if there is none.
export proc remove(client: Path, id: Str) -> Result[Unit, Error] {
  let _ = answer(client, ["rm", "--force", container(id)])?
  Ok()
}

## Whether anything runs in the container beyond the two processes that keep it open.
export proc busy(client: Path, id: Str) -> Result[Bool, Error] {
  if !running(client, id)? { return Ok(false) }
  Ok(answer(client, ["top", container(id), "-eo", "pid"])?.trim().lines().len() > 3)
}

## The address of the container on this machine, or an empty text if it does not run.
export proc address(client: Path, id: Str) -> Result[Str, Error] {
  if !running(client, id)? { return Ok("") }
  let found = answer(client, ["container", "inspect", "--format", "{{range .NetworkSettings.Networks}}{{.IPAddress}}{{end}}", container(id)])?.trim()
  if !regex.compile("^[0-9]+([.][0-9]+){3}$")?.matches(found) { return Err(ContainerError.Failed(f"ctrs reported an unexpected address {found}")) }
  Ok(found)
}

pure inside(client: Path, id: Str, name: Str, flags: List[Str], argv: List[Str]) -> List[Str] {
  [client.display(), "client", "--host", ENGINE, "exec"] + flags + ["--env", f"BOXES_ENVIRONMENT={name}", container(id)] + argv
}

pure reporting_signals(words: List[Str]) -> List[Str] {
  ["/bin/sh", "-c", OUTSIDE, "boxes"] + words
}

## The command that runs another one in a container. `terminal` gives it the caller's terminal.
export pure command(client: Path, id: Str, name: Str, terminal: Bool, argv: List[Str]) -> List[Str] {
  reporting_signals(inside(client, id, name, if terminal { TERMINAL } else { ["--interactive"] }, argv))
}

## The command that opens the image's preferred shell in the caller's terminal. Not a login shell: Alpine's profile would
## replace the image's PATH, so that a program `exec` finds would be missing here.
export pure shell(client: Path, id: Str, name: Str) -> List[Str] {
  inside(client, id, name, TERMINAL, ["/bin/sh", "-c", r"""exec "${SHELL:-/bin/sh}" """])
}

## The command that runs a numbered job, so that `end_jobs` can find it.
export pure job(client: Path, id: Str, name: Str, number: Int, argv: List[Str]) -> List[Str] {
  reporting_signals(inside(client, id, name, [], ["/bin/sh", "-c", JOB_INSIDE, f"{number}"] + argv))
}

## End jobs and wait until their sessions have recorded how they ended.
export proc end_jobs(client: Path, id: Str, numbers: List[Int], sockets: List[Path], grace_ms: Int) -> Result[Unit, Error] {
  if numbers.is_empty() or !running(client, id)? { return Ok() }
  let _ = answer(client, ["exec", container(id), "/bin/sh", "-c", END_JOBS, "boxes", f"{grace_ms / 100}"] + [f"{number}" for number in numbers])?
  sessions.ended(sockets, RECORD_LIMIT_MS)
}

## Start a container that holds only a workspace, git and the image, and return its ID. What runs in an environment can
## change its repository's configuration, which can name programs for git to run, so git must not run on this machine.
## It ends by itself if nobody discards it.
export proc open_check(client: Path, image: Str, workspace: Path, git: Path) -> Result[Str, Error] {
  let words = ["run", "--detach", "--rm", "--network", "none"] + CONFINED + [
    "--user", owner(workspace)?, "--volume", f"{workspace}:{WORKSPACE}", "--volume", f"{git.resolve()?.parent().parent()}:{GIT}:ro",
    "--entrypoint", "sleep", image, CHECK_SECONDS,
  ]
  Ok(answer(client, words)?.trim())
}

## The command that runs git on the workspace in such a container.
export pure git_command(client: Path, check: Str) -> List[Str] {
  [client.display(), "client", "--host", ENGINE, "exec", check, f"{GIT}/bin/git", "-C", WORKSPACE]
}

## Delete such a container.
export proc discard(client: Path, check: Str) -> Result[Unit, Error] {
  let _ = answer(client, ["rm", "--force", check])?
  Ok()
}
