##! Decide whether removing a workspace could lose work.

proc git_output(git: Path, workspace: Path, argv: List[Str]) [process, env, error] -> Result[Str, Error] {
  let words = ["-C", workspace.display(), "-c", "core.fsmonitor=false"] + argv
  # A caller's own repository variables would make git answer about another checkout.
  let out = run.text env -u GIT_DIR -u GIT_WORK_TREE -u GIT_INDEX_FILE -u GIT_COMMON_DIR -u GIT_NAMESPACE $git @words
  Ok(out)
}

## Why removing the workspace could lose work, or null when every change is committed and pushed.
## Files that Git ignores do not count. Anything that cannot be checked counts as unsaved.
export proc unsaved(git: Path, workspace: Path) [fs, process, env, error] -> Result[Str?, Error] {
  if !workspace.exists()? or (fs.children(workspace)? |> count()) == 0 { return Ok(null) }
  if !(workspace / ".git").exists()? { return Ok("it has files that are not in a Git checkout") }
  if git_output(git, workspace, ["status", "--porcelain", "--untracked-files=all"])? != "" {
    return Ok("it has uncommitted changes")
  }
  if git_output(git, workspace, ["stash", "list"])? != "" { return Ok("it has stashed changes") }
  let worktrees = git_output(git, workspace, ["worktree", "list", "--porcelain"])?.lines() |> where { .starts_with("worktree ") }
  if worktrees.len() > 1 {
    return Ok("it has linked worktrees, which are not checked")
  }
  if git_output(git, workspace, ["submodule", "status"])? != "" {
    return Ok("it has submodules, which are not checked")
  }
  let has_commit = git_output(git, workspace, ["rev-list", "--all", "--max-count=1"])? != ""
  if has_commit and git_output(git, workspace, ["log", "--format=%h", "--max-count=1", "HEAD", "--branches", "--tags", "--not", "--remotes"])? != "" {
    return Ok("it has commits that are not pushed")
  }
  Ok(null)
}
