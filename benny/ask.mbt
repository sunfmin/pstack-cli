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
/// Every command `benny` takes, by its verb and action, with the options it
/// cannot go without; `config check` needs one of `--config`, `--routing`
/// and `--prompt`.
pub let commands : FixedArray[(String, String, FixedArray[String])] = [
  ("config", "check", []),
  ("config", "init", ["target"]),
  ("coords", "", ["trigger", "config"]),
  ("verdict", "", ["thread", "config", "thread-ts"]),
  ("marker", "", ["config", "kind"]),
  ("pack", "sync", ["target"]),
  ("settings", "enable", ["target"]),
  ("prompt", "render", ["config", "kind"]),
  ("committed", "", ["target", "branch", "config"]),
  ("artifacts", "prune", ["config"]),
  ("artifacts", "check", ["config"]),
]
