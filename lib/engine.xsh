##! Environments and the operations that change them, kept in one data directory.
##!
##! A change records an open operation before it touches a file and closes it in the transaction that
##! makes the change visible. The operation's file lock is held throughout, so an open operation whose
##! lock is free belongs to a dead process, and the next change to that environment settles it.

use saved
use sessions
use templates

const DATABASE = "state.sqlite"
const MARKER = ".boxes-data"
const KEEP_OPERATIONS_MS = 2592000000
# How long a job has to end by itself once asked.
const GRACE_MS = 10000

# Each entry takes the database from the version of its index to the next.
const MIGRATIONS: List[List[Str]] = [[
  """CREATE TABLE environments (
    id TEXT PRIMARY KEY, name TEXT NOT NULL UNIQUE, isolation TEXT NOT NULL, state TEXT NOT NULL,
    template TEXT NOT NULL, template_body TEXT NOT NULL, created_ms INTEGER NOT NULL)""",
  """CREATE TABLE operations (
    id TEXT PRIMARY KEY, kind TEXT NOT NULL CHECK (kind IN ('new', 'rm')), name TEXT NOT NULL,
    environment_id TEXT NOT NULL, result TEXT CHECK (result IN ('done', 'undone')),
    started_ms INTEGER NOT NULL, finished_ms INTEGER)""",
  "CREATE UNIQUE INDEX one_open_operation ON operations (name) WHERE result IS NULL",
], [
  "ALTER TABLE operations RENAME TO old_operations",
  """CREATE TABLE operations (
    id TEXT PRIMARY KEY, kind TEXT NOT NULL CHECK (kind IN ('new', 'rm', 'stop')), name TEXT NOT NULL,
    environment_id TEXT NOT NULL, result TEXT CHECK (result IN ('done', 'undone')),
    started_ms INTEGER NOT NULL, finished_ms INTEGER)""",
  "INSERT INTO operations SELECT * FROM old_operations",
  "DROP TABLE old_operations",
  "CREATE UNIQUE INDEX one_open_operation ON operations (name) WHERE result IS NULL",
  """CREATE TABLE jobs (
    environment_id TEXT NOT NULL REFERENCES environments (id), number INTEGER NOT NULL, command TEXT NOT NULL,
    killed INTEGER NOT NULL DEFAULT 0 CHECK (killed IN (0, 1)), started_ms INTEGER NOT NULL,
    PRIMARY KEY (environment_id, number))""",
]]
const JOBS_VERSION = 2

## A request that cannot be carried out as things stand.
export error LifecycleError = Refused

## Where environments live. An explicitly configured directory is never created.
export type DataDirectory = {path: Path, explicit: Bool}

## Whether an environment accepts commands.
export enum EnvironmentState: Str { Active = "running", Stopped = "stopped" }

## One environment. `operation` names an unfinished change and is empty otherwise.
export type Environment = {name: Str, id: Str, isolation: Str, state: EnvironmentState, template: Str, created: Str, workspace: Str, operation: Str}

## How a job stands. `Lost` means that nothing recorded how it ended, for example because the machine stopped.
export enum JobState: Str { Running = "running", Exited = "exited", Killed = "killed", Lost = "lost" }

## One detached command. `status` is null until it ends, and stays null if that was never recorded.
export type Job = {job: Int, state: JobState, status: Int?, command: List[Str], started: Str}

## The programs a change may need.
export type Programs = {git: Path, tmux: Path}

## Called after each step of a change, so a test can stop the process there.
export type AfterStep = proc(step: Str) -> Result[Unit, Error]

enum Kind: Str { New = "new", Remove = "rm", Stop = "stop" }
enum Outcome: Str { Done = "done", Undone = "undone" }

type Operation = {id: Str, kind: Kind, environment_id: Str}

pure kind_name(kind: Kind) -> Str {
  match kind {
    New => "new"
    Remove => "rm"
    Stop => "stop"
  }
}

pure outcome_name(outcome: Outcome) -> Str {
  match outcome {
    Done => "done"
    Undone => "undone"
  }
}

pure text_cell(cell: Any) -> Result[Str, Error] {
  match cell {
    text is Str => Ok(text)
    else => Err(LifecycleError.Refused("the state database holds an unexpected value"))
  }
}

pure integer_cell(cell: Any) -> Result[Int, Error] {
  match cell {
    number is Int => Ok(number)
    else => Err(LifecycleError.Refused("the state database holds an unexpected value"))
  }
}

proc new_id() -> Result[Str, Error] {
  Ok(hash.sha256(random.bytes(32)?).hex()[0..16])
}

proc check_marker(data: DataDirectory) [fs, error] -> Result[Unit, Error] {
  if !(data.path / MARKER).exists()? {
    return Err(LifecycleError.Refused(f"{data.path} is not a boxes data directory: its disk may not be mounted. To start a new one there, create {data.path}/{MARKER}"))
  }
  Ok()
}

proc schema_version(db: SqliteDb) [fs, error] -> Result[Int, Error] {
  let version = integer_cell(db.query("PRAGMA user_version")?.rows[0][0])?
  if version > MIGRATIONS.len() {
    return Err(LifecycleError.Refused("the state database was written by a newer boxes; update this checkout"))
  }
  Ok(version)
}

# Runs inside the caller's transaction, so a killed upgrade leaves the old version.
proc migrate(db: SqliteDb) [fs, error] -> Result[Unit, Error] {
  let version = schema_version(db)?
  if version == MIGRATIONS.len() { return Ok() }
  for step in MIGRATIONS[version..] {
    for statement in step { let _ = db.execute(statement)? }
  }
  let _ = db.execute(f"PRAGMA user_version = {MIGRATIONS.len()}")?
  Ok()
}

pure missing(name: Str) -> Error {
  LifecycleError.Refused(f"there is no environment {name}; see: boxes ls")
}

proc prepare(data: DataDirectory) [fs, error] -> Result[Unit, Error] {
  if !data.explicit {
    data.path.mkdir(parents: true)?
    data.path.chmod(0o700)?
    (data.path / MARKER).write("")?
  }
  check_marker(data)?
  (data.path / "environments").mkdir(parents: true)?
  (data.path / "locks").mkdir(parents: true)?
  (data.path / "tmux").mkdir(parents: true)?
  with db = sqlite.open(data.path / DATABASE)? {
    db.begin(mode: .Immediate)
    migrate(db)?
    db.commit()
  }?
  Ok()
}

# Open the database to change an environment in it.
proc open_existing(data: DataDirectory, name: Str) -> Result[SqliteDb, Error] {
  check_marker(data)? when data.explicit
  let database = data.path / DATABASE
  if !database.exists()? { return Err(missing(name)) }
  let db = sqlite.open(database, mode: .ReadWrite)?
  if schema_version(db)? == 0 { return Err(missing(name)) }
  db.begin(mode: .Immediate)
  migrate(db)?
  db.commit()
  Ok(db)
}

proc open_operation(db: SqliteDb, name: Str) [fs, error] -> Result[Operation?, Error] {
  let rows = db.query("SELECT id, kind, environment_id FROM operations WHERE name = ? AND result IS NULL", [name])?.rows
  if rows.is_empty() { return Ok(null) }
  Ok(Operation(id: text_cell(rows[0][0])?, kind: rows[0][1].require(Kind)?, environment_id: text_cell(rows[0][2])?))
}

proc finish(db: SqliteDb, operation: Operation, outcome: Outcome) [fs, time, error] -> Result[Unit, Error] {
  let now = time.now()
  let _ = db.execute("UPDATE operations SET result = ?, finished_ms = ? WHERE id = ?", [outcome_name(outcome), now, operation.id])?
  let _ = db.execute("DELETE FROM operations WHERE finished_ms < ?", [now - KEEP_OPERATIONS_MS])?
  Ok()
}

# The sockets of an environment, and the lock files that tmux keeps beside them while it starts.
proc tmux_files(data: DataDirectory, id: Str) -> Result[List[Path], Error] {
  let directory = data.path / "tmux"
  if !directory.exists()? { return Ok([]) }
  Ok([entry.path for entry in fs.children(directory)? if entry.path.name().starts_with(id)])
}

pure job_directory(data: DataDirectory, id: Str, number: Int) -> Path {
  data.path / "environments" / id / f"jobs/{number}"
}

pure job_socket(data: DataDirectory, id: Str, number: Int) -> Path {
  data.path / f"tmux/{id}-{number}"
}

# Another command may have recorded a job and be about to start it. It holds the job's lock until it has.
proc wait_until_started(directory: Path) -> Result[Unit, Error] {
  fs.unlock(fs.lock(directory / "lock")?)
}

# End everything Boxes started in an environment. Call it only under an open operation, which keeps new jobs out.
proc end_processes(data: DataDirectory, tmux: Path, id: Str) -> Result[Unit, Error] {
  let jobs_root = data.path / "environments" / id / "jobs"
  if jobs_root.exists()? {
    for entry in fs.children(jobs_root)? { wait_until_started(entry.path)? }
  }
  let session = session_socket(data, id)
  sessions.end_jobs(tmux, [found for found in tmux_files(data, id)? if found != session and !found.name().ends_with(".lock")], GRACE_MS)?
  sessions.close(tmux, session)?
  Ok()
}

proc delete_files(data: DataDirectory, tmux: Path, id: Str) -> Result[Unit, Error] {
  if !regex.compile("^[0-9a-f]{16}$")?.matches(id) {
    return Err(LifecycleError.Refused("the state database holds an unexpected value"))
  }
  end_processes(data, tmux, id)?
  for found in tmux_files(data, id)? { found.remove(missing_ok: true)? }
  let directory = data.path / "environments" / id
  if !directory.exists()? { return Ok() }
  # Package caches, such as Go's, contain directories that their owner cannot write to.
  run chmod -R u+rwx $directory
  directory.remove()?
  Ok()
}

proc finish_stop(db: SqliteDb, operation: Operation) -> Result[Unit, Error] {
  db.begin(mode: .Immediate)
  let _ = db.execute("UPDATE environments SET state = 'stopped' WHERE id = ?", [operation.environment_id])?
  finish(db, operation, Done)?
  db.commit()
  Ok()
}

proc finish_removal(db: SqliteDb, operation: Operation) [fs, time, error] -> Result[Unit, Error] {
  db.begin(mode: .Immediate)
  let _ = db.execute("DELETE FROM jobs WHERE environment_id = ?", [operation.environment_id])?
  let _ = db.execute("DELETE FROM environments WHERE id = ?", [operation.environment_id])?
  finish(db, operation, Done)?
  db.commit()
  Ok()
}

proc lock_file(data: DataDirectory, operation: Str) -> Path {
  data.path / "locks" / operation
}

proc is_held(lock: Path) [fs, error] -> Result[Bool, Error] {
  if !lock.exists()? { return Ok(false) }
  match fs.lock(lock, shared: true, nonblocking: true) {
    Ok(_) => Ok(false)
    Err(is WouldBlock) => Ok(true)
    Err(failure) => Err(failure)
  }
}

# Finish or undo what a dead process left for this name. Returns the kind of operation settled.
proc settle(db: SqliteDb, data: DataDirectory, tmux: Path, name: Str) -> Result[Kind?, Error] {
  let found = open_operation(db, name)?
  if found == null { return Ok(null) }
  let lock = lock_file(data, found.id)
  match fs.lock(lock, nonblocking: true) {
    Err(is WouldBlock) => Err(LifecycleError.Refused(f"another command is changing {name}; try again when it ends"))
    Err(failure) => Err(failure)
    Ok(_) => {
      defer lock.remove()
      let current = open_operation(db, name)?
      if current == null or current.id != found.id { return Ok(null) }
      match found.kind {
        New => {
          delete_files(data, tmux, found.environment_id)?
          finish(db, found, Undone)?
        }
        Remove => {
          delete_files(data, tmux, found.environment_id)?
          finish_removal(db, found)?
        }
        Stop => {
          end_processes(data, tmux, found.environment_id)?
          finish_stop(db, found)?
        }
      }
      Ok(found.kind)
    }
  }
}

proc record(db: SqliteDb, operation: Operation, name: Str) [fs, time, error] -> Result[Unit, Error] {
  let added = db.execute(
    "INSERT INTO operations (id, kind, name, environment_id, started_ms) VALUES (?, ?, ?, ?, ?)",
    [operation.id, kind_name(operation.kind), name, operation.environment_id, time.now()],
  )
  match added {
    Ok(_) => Ok()
    Err(.Constraint {..}) => Err(LifecycleError.Refused(f"another command is changing {name}; try again when it ends"))
    Err(failure) => Err(failure)
  }
}

# A process killed between recording its result and deleting its lock leaves the empty file. Locks for new
# operations are made only inside an immediate transaction, so one without an open operation is such a file.
proc delete_stale_locks(db: SqliteDb, data: DataDirectory) [fs, error] -> Result[Unit, Error] {
  let open = [text_cell(row[0])? for row in db.query("SELECT id FROM operations WHERE result IS NULL")?.rows]
  for entry in fs.children(data.path / "locks")? {
    if entry.path.name() not in open { entry.path.remove(missing_ok: true)? }
  }
  Ok()
}

proc environment_id(db: SqliteDb, name: Str) [fs, error] -> Result[Str?, Error] {
  let rows = db.query("SELECT id FROM environments WHERE name = ?", [name])?.rows
  if rows.is_empty() { return Ok(null) }
  Ok(text_cell(rows[0][0])?)
}

## Make an environment. The database row is what makes it exist.
export proc create(data: DataDirectory, name: Str, chosen: templates.Template, programs: Programs, after: AfterStep) -> Result[Unit, Error] {
  if !templates.valid_name(name) {
    return Err(LifecycleError.Refused("a name is 1 to 40 lowercase letters, digits and hyphens, and starts with a letter or digit"))
  }
  if chosen.isolation != templates.Native {
    return Err(LifecycleError.Refused(f"template {chosen.name} requires {templates.isolation_name(chosen.isolation)} isolation, which this host cannot provide"))
  }
  prepare(data)?
  with db = sqlite.open(data.path / DATABASE)? {
    let _ = settle(db, data, programs.tmux, name)?
    let operation = Operation(id: new_id()?, kind: New, environment_id: new_id()?)
    let lock = lock_file(data, operation.id)
    db.begin(mode: .Immediate)
    delete_stale_locks(db, data)?
    let held = fs.lock(lock)?
    defer lock.remove()
    if environment_id(db, name)? != null {
      return Err(LifecycleError.Refused(f"{name} already exists"))
    }
    record(db, operation, name)?
    db.commit()
    after("recorded")?
    (data.path / "environments" / operation.environment_id / "workspace").mkdir(parents: true)?
    after("files")?
    db.begin(mode: .Immediate)
    let _ = db.execute(
      "INSERT INTO environments (id, name, isolation, state, template, template_body, created_ms) VALUES (?, ?, ?, 'running', ?, ?, ?)",
      [operation.environment_id, name, templates.isolation_name(chosen.isolation), chosen.name, chosen.body, time.now()],
    )?
    finish(db, operation, Done)?
    after("uncommitted")?
    db.commit()
    after("committed")?
    fs.unlock(held)?
  }?
  Ok()
}

## Remove an environment. Refuses when that could lose work, unless `discard` is set.
export proc remove(data: DataDirectory, name: Str, discard: Bool, programs: Programs, after: AfterStep) -> Result[Unit, Error] {
  with db = open_existing(data, name)? {
    let settled = settle(db, data, programs.tmux, name)?
    let id = environment_id(db, name)?
    if id == null {
      if settled == Remove { return Ok() }
      return Err(missing(name))
    }
    if !discard {
      let reason = saved.unsaved(programs.git, data.path / "environments" / id / "workspace")?
      if reason != null {
        return Err(LifecycleError.Refused(f"{name} was not removed: {reason}. Save the work, or pass --discard to lose it"))
      }
    }
    let operation = Operation(id: new_id()?, kind: Remove, environment_id: id)
    let lock = lock_file(data, operation.id)
    db.begin(mode: .Immediate)
    delete_stale_locks(db, data)?
    let held = fs.lock(lock)?
    defer lock.remove()
    if environment_id(db, name)? != id {
      return Err(LifecycleError.Refused(f"another command removed {name}"))
    }
    if !discard {
      let active = still_active(db, data, programs.tmux, id)?
      if active != null {
        return Err(LifecycleError.Refused(f"{name} was not removed: {active}. Run boxes stop {name} first, or pass --discard to end it"))
      }
    }
    record(db, operation, name)?
    db.commit()
    after("recorded")?
    delete_files(data, programs.tmux, id)?
    after("files")?
    finish_removal(db, operation)?
    after("committed")?
    fs.unlock(held)?
  }?
  Ok()
}

## End an environment's jobs and its session, and refuse new ones until it is started again.
export proc stop(data: DataDirectory, name: Str, programs: Programs, after: AfterStep) -> Result[Unit, Error] {
  with db = open_existing(data, name)? {
    let _ = settle(db, data, programs.tmux, name)?
    let id = environment_id(db, name)?
    if id == null { return Err(missing(name)) }
    let operation = Operation(id: new_id()?, kind: Stop, environment_id: id)
    let lock = lock_file(data, operation.id)
    db.begin(mode: .Immediate)
    delete_stale_locks(db, data)?
    let held = fs.lock(lock)?
    defer lock.remove()
    if environment_id(db, name)? != id {
      return Err(LifecycleError.Refused(f"another command removed {name}"))
    }
    record(db, operation, name)?
    for job in jobs_of(db, data, programs.tmux, id)? {
      if job.state == Running { mark_killed(db, id, job.job)? }
    }
    db.commit()
    after("recorded")?
    end_processes(data, programs.tmux, id)?
    after("processes")?
    finish_stop(db, operation)?
    after("committed")?
    fs.unlock(held)?
  }?
  Ok()
}

## Let an environment run commands again. Starts none.
export proc start(data: DataDirectory, name: Str, programs: Programs) -> Result[Unit, Error] {
  with db = open_existing(data, name)? {
    let _ = settle(db, data, programs.tmux, name)?
    db.begin(mode: .Immediate)
    let _ = usable(db, data, name, true)?
    let _ = db.execute("UPDATE environments SET state = 'running' WHERE name = ?", [name])?
    db.commit()
  }?
  Ok()
}

# What still runs in an environment, or null.
proc still_active(db: SqliteDb, data: DataDirectory, tmux: Path, id: Str) -> Result[Str?, Error] {
  for job in jobs_of(db, data, tmux, id)? {
    if job.state == Running { return Ok(f"job {job.job} is running") }
  }
  if sessions.alive(session_socket(data, id))? { return Ok("its session is open") }
  Ok(null)
}

## Every environment, by name. Changes nothing.
export proc environments(data: DataDirectory) -> Result[List[Environment], Error] {
  check_marker(data)? when data.explicit
  let database = data.path / DATABASE
  if !database.exists()? { return Ok([]) }
  var found: List[Environment] = []
  with db = sqlite.open(database, mode: .ReadWrite)? {
    if schema_version(db)? == 0 { return Ok([]) }
    found = listed(db, data)?
  }?
  Ok(found)
}

proc listed(db: SqliteDb, data: DataDirectory) -> Result[List[Environment], Error] {
  var found: List[Environment] = []
  let rows = db.query("SELECT e.name, e.id, e.isolation, e.state, e.template, e.created_ms, o.kind, o.id FROM environments e LEFT JOIN operations o ON o.name = e.name AND o.result IS NULL ORDER BY e.name")?.rows
  for row in rows {
    let id = text_cell(row[1])?
    let operation = if row[6] == null { "" } else {
      let kind = text_cell(row[6])?
      if is_held(lock_file(data, text_cell(row[7])?))? { f"{kind} in progress" } else { f"{kind} interrupted" }
    }
    found += [Environment(
      name: text_cell(row[0])?, id:, isolation: text_cell(row[2])?, state: row[3].require(EnvironmentState)?, template: text_cell(row[4])?,
      created: time.format_ms(integer_cell(row[5])?, "%Y-%m-%dT%H:%M:%SZ", utc: true)?,
      workspace: (data.path / "environments" / id / "workspace").display(), operation:,
    )]
  }
  Ok(found)
}

pure named(all: List[Environment], name: Str) -> Result[Environment, Error] {
  for found in all { if found.name == name { return Ok(found) } }
  Err(missing(name))
}

## One environment by name. Changes nothing.
export proc environment(data: DataDirectory, name: Str) -> Result[Environment, Error] {
  named(environments(data)?, name)
}

pure ready(found: Environment, stopped_too: Bool) -> Result[Environment, Error] {
  if found.operation != "" {
    return Err(LifecycleError.Refused(f"{found.name} has an unfinished change ({found.operation}); repeat that command first"))
  }
  if found.state == Stopped and !stopped_too {
    return Err(LifecycleError.Refused(f"{found.name} is stopped; run: boxes start {found.name}"))
  }
  Ok(found)
}

proc usable(db: SqliteDb, data: DataDirectory, name: Str, stopped_too: Bool) -> Result[Environment, Error] {
  ready(named(listed(db, data)?, name)?, stopped_too)
}

## An environment to run a command in. Refuses one that is stopped or being changed.
export proc running_environment(data: DataDirectory, name: Str) -> Result[Environment, Error] {
  ready(environment(data, name)?, false)
}

## The socket of an environment's interactive session.
export pure session_socket(data: DataDirectory, id: Str) -> Path {
  data.path / "tmux" / id
}

proc recorded_status(directory: Path) -> Result[Int?, Error] {
  let recorded = directory / "status"
  if !recorded.exists()? { return Ok(null) }
  Ok(recorded.read_text()?.trim().parse_int()?)
}

proc job_at(data: DataDirectory, tmux: Path, id: Str, number: Int, command: Str, killed: Bool, started_ms: Int) -> Result[Job, Error] {
  let directory = job_directory(data, id, number)
  # Ask in this order: a job records its status before its session ends.
  let active = is_held(directory / "lock")? or sessions.alive(job_socket(data, id, number))?
  let status = recorded_status(directory)?
  let state = if status != null {
    if killed { Killed } else { Exited }
  } else if active { Running } else if killed { Killed } else { Lost }
  Ok(Job(
    job: number, state:, status:, command: json.decode(command)?.require(List[Str])?,
    started: time.format_ms(started_ms, "%Y-%m-%dT%H:%M:%SZ", utc: true)?,
  ))
}

proc jobs_of(db: SqliteDb, data: DataDirectory, tmux: Path, id: Str) -> Result[List[Job], Error] {
  if schema_version(db)? < JOBS_VERSION { return Ok([]) }
  let rows = db.query("SELECT number, command, killed, started_ms FROM jobs WHERE environment_id = ? ORDER BY number", [id])?.rows
  var found: List[Job] = []
  for row in rows { 
    found += [job_at(data, tmux, id, integer_cell(row[0])?, text_cell(row[1])?, integer_cell(row[2])? == 1, integer_cell(row[3])?)?]
  }
  Ok(found)
}

proc mark_killed(db: SqliteDb, id: Str, number: Int) -> Result[Unit, Error] {
  let _ = db.execute("UPDATE jobs SET killed = 1 WHERE environment_id = ? AND number = ?", [id, number])?
  Ok()
}

## Every job of an environment, oldest first. Changes nothing.
export proc jobs(data: DataDirectory, tmux: Path, name: Str) -> Result[List[Job], Error] {
  let id = environment(data, name)?.id
  var found: List[Job] = []
  with db = sqlite.open(data.path / DATABASE, mode: .ReadWrite)? { found = jobs_of(db, data, tmux, id)? }?
  Ok(found)
}

## One job by number. Changes nothing.
export proc job(data: DataDirectory, tmux: Path, name: Str, number: Int) -> Result[Job, Error] {
  for found in jobs(data, tmux, name)? { if found.job == number { return Ok(found) } }
  Err(LifecycleError.Refused(f"{name} has no job {number}; see: boxes jobs ls {name}"))
}

## Where a job's output is collected.
export proc job_log(data: DataDirectory, name: Str, number: Int) -> Result[Path, Error] {
  Ok(job_directory(data, environment(data, name)?.id, number) / "log")
}

## Start a command that keeps running after this one ends, and return its number.
export proc start_job(data: DataDirectory, tmux: Path, name: Str, argv: List[Str]) -> Result[Int, Error] {
  var number = 0
  with db = open_existing(data, name)? {
    db.begin(mode: .Immediate)
    let found = usable(db, data, name, false)?
    number = integer_cell(db.query("SELECT COALESCE(MAX(number), 0) + 1 FROM jobs WHERE environment_id = ?", [found.id])?.rows[0][0])?
    let directory = job_directory(data, found.id, number)
    directory.mkdir(parents: true)?
    (data.path / "tmux").mkdir(parents: true)?
    # Held until tmux runs the job. Whoever finds the record sooner sees a running job, not a lost one.
    let starting = fs.lock(directory / "lock")?
    let _ = db.execute(
      "INSERT INTO jobs (environment_id, number, command, started_ms) VALUES (?, ?, ?, ?)",
      [found.id, number, json.encode(argv)?, time.now()],
    )?
    db.commit()
    let started = cd (Path(found.workspace)) {
      env ({BOXES_ENVIRONMENT: name}) { sessions.start(tmux, job_socket(data, found.id, number), directory, argv)? }?
    }
    if let Err(failure) = started {
      let _ = db.execute("DELETE FROM jobs WHERE environment_id = ? AND number = ?", [found.id, number])?
      return Err(failure)
    }
    fs.unlock(starting)?
  }?
  Ok(number)
}

## End a running job.
export proc kill_job(data: DataDirectory, tmux: Path, name: Str, number: Int) -> Result[Unit, Error] {
  let found = job(data, tmux, name, number)?
  if found.state != Running { return Err(LifecycleError.Refused(f"job {number} of {name} is not running")) }
  let id = environment(data, name)?.id
  wait_until_started(job_directory(data, id, number))?
  with db = open_existing(data, name)? { mark_killed(db, id, number)? }?
  sessions.end_jobs(tmux, [job_socket(data, id, number)], GRACE_MS)
}
