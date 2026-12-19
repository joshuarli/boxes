##! Environments and the operations that change them, kept in one data directory.
##!
##! A change records an open operation before it touches a file and closes it in the transaction that
##! makes the change visible. The operation's file lock is held throughout, so an open operation whose
##! lock is free belongs to a dead process, and the next change to that environment settles it.

use saved
use templates

const DATABASE = "state.sqlite"
const MARKER = ".boxes-data"
const KEEP_OPERATIONS_MS = 2592000000

const SCHEMA_VERSION = 1
const SCHEMA = [
  """CREATE TABLE environments (
    id TEXT PRIMARY KEY, name TEXT NOT NULL UNIQUE, isolation TEXT NOT NULL, state TEXT NOT NULL,
    template TEXT NOT NULL, template_body TEXT NOT NULL, created_ms INTEGER NOT NULL)""",
  """CREATE TABLE operations (
    id TEXT PRIMARY KEY, kind TEXT NOT NULL CHECK (kind IN ('new', 'rm')), name TEXT NOT NULL,
    environment_id TEXT NOT NULL, result TEXT CHECK (result IN ('done', 'undone')),
    started_ms INTEGER NOT NULL, finished_ms INTEGER)""",
  "CREATE UNIQUE INDEX one_open_operation ON operations (name) WHERE result IS NULL",
]

## A request that cannot be carried out as things stand.
export error LifecycleError = Refused

## Where environments live. An explicitly configured directory is never created.
export type DataDirectory = {path: Path, explicit: Bool}

## One environment. `operation` names an unfinished change and is empty otherwise.
export type Environment = {name: Str, id: Str, isolation: Str, state: Str, template: Str, created: Str, workspace: Str, operation: Str}

## Called after each step of a change, so a test can stop the process there.
export type AfterStep = proc(step: Str) -> Result[Unit, Error]

enum Kind: Str { New = "new", Remove = "rm" }
enum Outcome: Str { Done = "done", Undone = "undone" }

type Operation = {id: Str, kind: Kind, environment_id: Str}

pure kind_name(kind: Kind) -> Str {
  match kind {
    New => "new"
    Remove => "rm"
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
  if version > SCHEMA_VERSION {
    return Err(LifecycleError.Refused("the state database was written by a newer boxes; update this checkout"))
  }
  Ok(version)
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
  with db = sqlite.open(data.path / DATABASE)? {
    db.begin(mode: .Immediate)
    if schema_version(db)? == 0 {
      for statement in SCHEMA { let _ = db.execute(statement)? }
      let _ = db.execute(f"PRAGMA user_version = {SCHEMA_VERSION}")?
    }
    db.commit()
  }?
  Ok()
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

proc delete_files(data: DataDirectory, id: Str) [fs, process, error] -> Result[Unit, Error] {
  if !regex.compile("^[0-9a-f]{16}$")?.matches(id) {
    return Err(LifecycleError.Refused("the state database holds an unexpected value"))
  }
  let directory = data.path / "environments" / id
  if !directory.exists()? { return Ok() }
  # Package caches, such as Go's, contain directories that their owner cannot write to.
  run chmod -R u+rwx $directory
  directory.remove()?
  Ok()
}

proc finish_removal(db: SqliteDb, operation: Operation) [fs, time, error] -> Result[Unit, Error] {
  db.begin(mode: .Immediate)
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
proc settle(db: SqliteDb, data: DataDirectory, name: Str) [fs, process, time, error] -> Result[Kind?, Error] {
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
      delete_files(data, found.environment_id)?
      if found.kind == Remove {
        finish_removal(db, found)?
      } else {
        finish(db, found, Undone)?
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
export proc create(data: DataDirectory, name: Str, chosen: templates.Template, after: AfterStep) -> Result[Unit, Error] {
  if !templates.valid_name(name) {
    return Err(LifecycleError.Refused("a name is 1 to 40 lowercase letters, digits and hyphens, and starts with a letter or digit"))
  }
  if chosen.isolation != templates.Native {
    return Err(LifecycleError.Refused(f"template {chosen.name} requires {templates.isolation_name(chosen.isolation)} isolation, which this host cannot provide"))
  }
  prepare(data)?
  with db = sqlite.open(data.path / DATABASE)? {
    let _ = settle(db, data, name)?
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
export proc remove(data: DataDirectory, name: Str, discard: Bool, git: Path, after: AfterStep) -> Result[Unit, Error] {
  check_marker(data)? when data.explicit
  let database = data.path / DATABASE
  if !database.exists()? { return Err(LifecycleError.Refused(f"there is no environment {name}")) }
  with db = sqlite.open(database, mode: .ReadWrite)? {
    if schema_version(db)? == 0 { return Err(LifecycleError.Refused(f"there is no environment {name}")) }
    let settled = settle(db, data, name)?
    let id = environment_id(db, name)?
    if id == null {
      if settled == Remove { return Ok() }
      return Err(LifecycleError.Refused(f"there is no environment {name}"))
    }
    if !discard {
      let reason = saved.unsaved(git, data.path / "environments" / id / "workspace")?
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
    record(db, operation, name)?
    db.commit()
    after("recorded")?
    delete_files(data, id)?
    after("files")?
    finish_removal(db, operation)?
    after("committed")?
    fs.unlock(held)?
  }?
  Ok()
}

## Every environment, by name. Changes nothing.
export proc environments(data: DataDirectory) -> Result[List[Environment], Error] {
  check_marker(data)? when data.explicit
  let database = data.path / DATABASE
  if !database.exists()? { return Ok([]) }
  var found: List[Environment] = []
  with db = sqlite.open(database, mode: .ReadWrite)? {
    if schema_version(db)? == 0 { return Ok([]) }
    let rows = db.query("SELECT e.name, e.id, e.isolation, e.state, e.template, e.created_ms, o.kind, o.id FROM environments e LEFT JOIN operations o ON o.name = e.name AND o.result IS NULL ORDER BY e.name")?.rows
    for row in rows {
      let id = text_cell(row[1])?
      let operation = if row[6] == null { "" } else {
        let kind = text_cell(row[6])?
        if is_held(lock_file(data, text_cell(row[7])?))? { f"{kind} in progress" } else { f"{kind} interrupted" }
      }
      found += [Environment(
        name: text_cell(row[0])?, id:, isolation: text_cell(row[2])?, state: text_cell(row[3])?, template: text_cell(row[4])?,
        created: time.format_ms(integer_cell(row[5])?, "%Y-%m-%dT%H:%M:%SZ", utc: true)?,
        workspace: (data.path / "environments" / id / "workspace").display(), operation:,
      )]
    }
  }?
  Ok(found)
}

## One environment by name. Changes nothing.
export proc environment(data: DataDirectory, name: Str) -> Result[Environment, Error] {
  for found in environments(data)? {
    if found.name == name { return Ok(found) }
  }
  Err(LifecycleError.Refused(f"there is no environment {name}; see: boxes ls"))
}

## The workspace to run a command in. Refuses an environment that is being changed.
export proc usable_workspace(data: DataDirectory, name: Str) -> Result[Path, Error] {
  let found = environment(data, name)?
  if found.operation != "" {
    return Err(LifecycleError.Refused(f"{name} has an unfinished change ({found.operation}); repeat that command first"))
  }
  Ok(Path(found.workspace))
}
