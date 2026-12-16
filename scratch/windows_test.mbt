///|
/// Puts `OS` back to `value`.
fn restore_os(value : String?) -> Unit {
  match value {
    Some(value) => @env.set_env_var("OS", value)
    None => @env.unset_env_var("OS")
  }
}

///|
/// Every test of the package shares this process's environment, so `OS`
/// says Windows only until `dir`, which reads it first, waits: ready tasks
/// run in the order spawned, so the second puts it back before any other
/// test's runs.
async test "on Windows a scratch directory is in the system's temporary directory, made by no shell" {
  let system = @fs.tmpdir(prefix="\{@scratch.prefix}windows-system")
  defer @async.protect_from_cancel(() => @scratch.remove(system))
  let os = @env.get_env_var("OS")
  let made = Ref("")
  @async.with_task_group(group => {
    group.spawn_bg(async fn() {
      @env.set_env_var("OS", "Windows_NT")
      made.val = @scratch.dir("windows-made")
    })
    group.spawn_bg(() => restore_os(os))
  })
  defer @async.protect_from_cancel(() => @scratch.remove(made.val))
  guard system.split_once(@scratch.prefix) is Some((base, _)) else {
    fail(system)
  }
  assert_true(
    made.val.has_prefix("\{base}\{@scratch.prefix}windows-made."),
    msg=made.val,
  )
}
