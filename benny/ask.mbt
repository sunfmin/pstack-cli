///|
/// What `benny` is asked: its verb (`config`, `coords`, `verdict`,
/// `marker`, `pack`, `settings`, `prompt`, `committed`, `artifacts`), the
/// verb's action where it has one (`check`, `init`, `sync`, `enable`,
/// `render`, `prune`), and the values given, empty when not.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct Ask {
  verb : String
  action : String
  /// The configuration file.
  config : String
  /// The routing map, for `config check`.
  routing : String
  /// Prompt files `config check` scans for tokens.
  prompts : FixedArray[String]
  /// The target repository, which relative paths are read against.
  target : String
  /// Where `config init` copies to.
  dir : String
  /// Whether `config init` copies the routing example too.
  with_routing : Bool
  trigger : String
  thread : String
  thread_ts : String
  /// The verdict's kind for `marker`, the prompt's for `prompt render`.
  kind : String
  tracker : String
  /// The configuration's path inside the repository, as the prompt names it.
  config_path : String
  branch : String
  write : Bool
}

///|
/// The verbs `benny` takes, each with its actions; none for a verb without.
pub let verbs : FixedArray[(String, FixedArray[String])] = [
  ("config", ["check", "init"]),
  ("coords", []),
  ("verdict", []),
  ("marker", []),
  ("pack", ["sync"]),
  ("settings", ["enable"]),
  ("prompt", ["render"]),
  ("committed", []),
  ("artifacts", ["prune", "check"]),
]

///|
/// `arg` quoted for a POSIX shell, so an `undo` line runs as written.
pub fn shell_quote(arg : String) -> String {
  "'" + arg.replace_all(old="'", new="'\\''") + "'"
}
