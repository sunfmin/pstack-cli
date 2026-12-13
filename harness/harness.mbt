///|
/// An agent harness pstack names: where it keeps settings, skills and
/// transcripts.
#derive(Eq, Debug)
pub(all) enum Harness {
  Cursor
  ClaudeCode
  Pi
  Codex
  OpenCode
  Antigravity
}

///|
/// Every harness, in the order poteto-mode's Harness section lists them.
pub fn Harness::all() -> Array[Harness] {
  [Cursor, ClaudeCode, Pi, Codex, OpenCode, Antigravity]
}

///|
/// The harness whose transcripts `recall search` reads, when it reads its.
pub fn Harness::recall(self : Harness) -> @recall.Harness? {
  match self {
    Cursor => Some(Cursor)
    ClaudeCode => Some(ClaudeCode)
    Pi => Some(Pi)
    Codex => Some(Codex)
    OpenCode | Antigravity => None
  }
}

///|
/// The harness's name, as `--harness` takes it.
pub fn Harness::name(self : Harness) -> String {
  match self.recall() {
    Some(h) => h.name()
    None => if self is OpenCode { "opencode" } else { "antigravity" }
  }
}

///|
/// The harness named `name`.
pub fn Harness::parse(name : String) -> Harness? {
  Harness::all().iter().find_first(h => h.name() == name)
}

///|
/// Every harness's name, for a message that lists them.
pub fn names() -> String {
  Harness::all().map(h => "`\{h.name()}`").join(", ")
}

///|
/// The pstack settings file setup-pstack writes for the harness, under
/// `home`: Cursor's always-applied rule, Claude Code's rule, and
/// `~/.agents/pstack-models.md` for every other harness.
pub fn Harness::settings(self : Harness, home : String) -> String {
  match self {
    Cursor => "\{home}/.cursor/rules/pstack-models.mdc"
    ClaudeCode => "\{home}/.claude/rules/pstack-models.md"
    _ => legacy_settings(home)
  }
}

///|
/// Where older setups wrote Claude Code's settings, and where every other
/// harness keeps them: read in Claude Code when its own file is missing.
pub fn legacy_settings(home : String) -> String {
  "\{home}/.agents/pstack-models.md"
}

///|
/// Whether the harness's settings file is a Cursor rule, with frontmatter.
pub fn Harness::rule_frontmatter(self : Harness) -> Bool {
  self is Cursor
}

///|
/// The harness's project skill folder, relative to the workspace.
pub fn Harness::project_skills(self : Harness) -> String {
  match self {
    Cursor => ".cursor/skills"
    ClaudeCode => ".claude/skills"
    Pi => ".pi/skills"
    _ => ".agents/skills"
  }
}

///|
/// The project skill folders, relative to the workspace, each once, in the
/// order the skills list them.
pub fn project_folders() -> Array[String] {
  let out = []
  for h in Harness::all() {
    let f = h.project_skills()
    if !out.contains(f) {
      out.push(f)
    }
  }
  out
}

///|
/// The user skill folders, relative to home, as poteto-mode's Harness
/// section and automate-me list them.
pub fn user_folders() -> Array[String] {
  [
    ".cursor/skills", ".claude/skills", ".pi/agent/skills", ".codex/skills", ".gemini/config/skills",
    ".config/opencode/skills", ".agents/skills",
  ]
}

///|
/// The harness's user skill folder, relative to home.
pub fn Harness::user_skills(self : Harness) -> String {
  match self {
    Cursor => ".cursor/skills"
    ClaudeCode => ".claude/skills"
    Pi => ".pi/agent/skills"
    Codex => ".codex/skills"
    OpenCode => ".config/opencode/skills"
    Antigravity => ".gemini/config/skills"
  }
}

///|
/// The plugin caches, relative to home: a skill there is never edited in
/// place (reflect).
pub fn plugin_caches() -> Array[String] {
  [".claude/plugins/cache", ".cursor/plugins/cache"]
}

///|
/// Whether `path` lies in a plugin cache: it has a `plugins/cache/` part.
pub fn in_plugin_cache(path : String) -> Bool {
  path.contains("/plugins/cache/")
}

///|
/// Where the harness keeps transcripts for `workspace`, under `home`:
/// recall's directory for the harnesses `recall search` reads, OpenCode's
/// storage, and Antigravity's CLI and app data directories.
pub fn Harness::transcripts(
  self : Harness,
  home : String,
  workspace : String,
) -> Array[String] {
  match self.recall() {
    Some(h) => [h.root(home, workspace)]
    None =>
      if self is OpenCode {
        ["\{home}/.local/share/opencode/storage"]
      } else {
        ["\{home}/.gemini/antigravity-cli", "\{home}/.gemini/antigravity"]
      }
  }
}
