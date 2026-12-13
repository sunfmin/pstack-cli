///|
/// What happens to one step of a skill.
#derive(Eq, Debug)
pub(all) enum Kind {
  /// A `pstack-cli` command does it: the command line an agent runs.
  Runs(String)
  /// It needs judgment: exactly what in it does.
  Judgment(String)
  /// It is fixed, but no command here does it yet: the command proposed,
  /// and what it would compute.
  Planned(String, String)
}

///|
/// One step of a skill, in the skill's own words, and what happens to it.
#derive(Eq, Debug)
pub(all) struct Step {
  step : String
  kind : Kind
}

///|
/// One skill's audit: its path, its directory's id when audited, its steps.
#derive(Eq, Debug)
pub(all) struct Audit {
  path : String
  tree : String
  steps : FixedArray[Step]
}

///|
/// The behavioural tests of each command a `Runs` step names, by the
/// command's words: the tests that fail when the command stops doing it.
pub let command_tests : FixedArray[(String, FixedArray[String])] = [
  (
    "help",
    [
      "help answers every skill as a topic, and each supporting document, offline",
      "the manual is whole",
    ],
  ),
  (
    "recall search",
    [
      "recall search reads only the workspace's own transcripts, newest first", "recall search leaves out the current session, and says truncated past --limit",
      "recall search with no transcripts answers none, each source absent", "recall search refuses bad values, every one at once: bad_input, exit 3",
    ],
  ),
  (
    "decision log",
    [
      "decision log previews, writes once with --write, and its undo takes it back",
      "decision unlog refuses a log grown past the append: conflict, exit 4", "decision refuses a missing --log (usage) and a bad --ts (bad_input)",
    ],
  ),
  (
    "decision check",
    [
      "decision log previews, writes once with --write, and its undo takes it back",
    ],
  ),
  (
    "decision runs",
    [
      "decision runs splits a log into runs, and answers this run's rows and the rows since",
    ],
  ),
  (
    "decision evidence",
    [
      "decision evidence resolves commits, paths and file:line, and names the rest",
    ],
  ),
  (
    "transcript actions",
    [
      "transcript actions lists one workspace transcript's calls, errors and messages in order",
      "transcript actions refuses another workspace's transcript unread: bad_input, exit 3",
    ],
  ),
  (
    "eval opens",
    [
      "eval opens names the files each run opened and its leaks, and skips other workspaces",
    ],
  ),
  (
    "eval blind",
    [
      "eval blind previews, then copies each run blinded under a shuffled label, the key apart",
    ],
  ),
  (
    "eval blind-check",
    ["eval blind-check finds banned words in paths, contents and the prompt"],
  ),
  (
    "eval scorecard",
    ["eval scorecard sums up each condition and prunes what fails the rule"],
  ),
  (
    "bench compare",
    [
      "bench compare answers a verdict from a runs file, and insufficient with its gaps",
      "bench compare refuses a missing file (not_found, 6) and a bad one (bad_input, 3)",
      "bench compare --test rank-sum adds the Mann-Whitney U test, the rest unchanged; another test is bad_input",
    ],
  ),
  (
    "bench host",
    [
      "bench host reads the load and cores and names the busiest processes; without ps it says so",
    ],
  ),
  (
    "bench bound",
    [
      "bench bound answers Amdahl's ceiling and a rate's share of its limit, and refuses bad values",
    ],
  ),
  (
    "models resolve",
    [
      "models resolve reads the role's line or its default, and picks a cross-judge from another vendor",
    ],
  ),
  (
    "swarm check",
    [
      "swarm check counts a result only with its brief's SHAs, method and one status; a missing result is a gap",
    ],
  ),
  (
    "worktree inventory",
    [
      "worktree inventory classifies each worktree from git, never fetching", "worktree inventory: an open PR holds, no du says so, no git is missing_tool",
      "worktree inventory reads REMOTE, PR and LAST_CHAT offline: pushed, ahead, no-remote, detached, siblings apart",
    ],
  ),
  (
    "worktree alloc",
    [
      "worktree alloc previews, makes one worktree per writer with --write, and its undo takes them back",
      "worktree alloc outside a repository or without git makes directories, and refuses a bad name",
    ],
  ),
  (
    "disk snapshot",
    [
      "disk snapshot reads the volume, saves it with --write, and answers the space reclaimed",
    ],
  ),
  (
    "trace load",
    [
      "trace load tells a capture by content and writes one row per node and sample, then trace diff compares two",
    ],
  ),
  (
    "trace diff",
    [
      "trace load tells a capture by content and writes one row per node and sample, then trace diff compares two",
    ],
  ),
  (
    "image diff",
    [
      "image diff counts differing pixels and writes the diff image; without ffmpeg it is missing_tool",
    ],
  ),
  (
    "video render",
    [
      "video render holds each slide for its words, and video check measures each hold from the frames",
    ],
  ),
  (
    "video check",
    [
      "video render holds each slide for its words, and video check measures each hold from the frames",
    ],
  ),
  (
    "upstream diff",
    [
      "upstream diff names additions, edits and removals against a supplied checkout",
    ],
  ),
  (
    "statechart doctor",
    [
      "statechart doctor names each missing program with its fix, and finds the engine present",
    ],
  ),
  (
    "statechart run",
    [
      "statechart run refuses: usage, not_found, bad_input, and missing_tool with the engine absent",
      "statechart run previews without --write, then runs a spec and its undo takes it back",
      "statechart run gives upstream's recorded verdict, chart and report for each TLA+ fixture",
      "statechart run gives upstream's recorded verdict and charts for each Lean fixture, and --isolate keeps a package clean",
      "statechart run stopped by SIGTERM exits 143, its engine gone and nothing written",
    ],
  ),
  (
    "statechart handoff",
    [
      "statechart handoff answers a run's charts, bugs, marks and the command that runs it again",
    ],
  ),
  (
    "statechart view-check",
    [
      "statechart view-check finds what a hiding view breaks and lists the steps it hides",
    ],
  ),
  (
    "statechart render",
    [
      "statechart render writes each chart's SVG with upstream's style, answers what Pele refuses, and its undo takes it back",
    ],
  ),
  (
    "verify coverage",
    [
      "verify coverage records the block with --write, its undo takes it back, and a blocked check keeps its sync",
    ],
  ),
  (
    "verify sync-diff",
    [
      "verify sync-diff answers the covered code's commits and diff since the sync commit, falls back, and --follow finds moved code",
    ],
  ),
  (
    "verify scope",
    [
      "verify scope sorts a diff's paths inside and outside the verification's files; refusals",
    ],
  ),
  (
    "settings show",
    [
      "settings show reads each harness's file, Claude Code's legacy one, and the defaults when there is none",
    ],
  ),
  (
    "settings get",
    [
      "settings show reads each harness's file, Claude Code's legacy one, and the defaults when there is none",
    ],
  ),
  (
    "settings apply",
    [
      "settings apply previews, writes once with --write, and its undo puts the file back",
      "settings apply refuses a malformed file, an undetected --set and a missing slugs file, writing nothing",
    ],
  ),
  (
    "skills find",
    [
      "skills find searches every project and user skill folder, with git's date or without git",
    ],
  ),
  (
    "skill check",
    ["skill check and lint find what a generated skill leaves wrong"],
  ),
  (
    "skill lint",
    ["skill check and lint find what a generated skill leaves wrong"],
  ),
  (
    "skill locate",
    [
      "skill locate picks the folder the repo keeps skills in, and finds verify and formal skills",
    ],
  ),
  (
    "skill fork",
    [
      "skill fork never edits a cached skill in place, copies it with --write and never overwrites",
    ],
  ),
  (
    "harness detect",
    ["harness detect names each harness whose paths exist for the workspace"],
  ),
  (
    "featuremap check",
    [
      "featuremap check finds a dead entry and a broken feature file; a missing map is not_found",
    ],
  ),
  (
    "evidence check",
    [
      "evidence check finds missing and empty evidence and arena's dropouts; a gone location is not_found",
    ],
  ),
  (
    "benny config",
    [
      "benny config init copies the examples once, and config check names each fault until filled",
      "benny config refuses a missing file (not_found), bad YAML and a dir inside the pack (bad_input)",
      "config_findings names each example value and passes a filled configuration",
      "routing_findings flags placeholders, a ping default not off and a fallback",
    ],
  ),
  (
    "benny coords",
    [
      "benny coords, marker and verdict keep the marker contract", "coords freeze thread_ts, else ts, and refuse another channel or no ts",
    ],
  ),
  (
    "benny verdict",
    [
      "benny coords, marker and verdict keep the marker contract", "verdict trusts one marker from the triage identity under the thread only",
    ],
  ),
  (
    "benny marker",
    [
      "benny coords, marker and verdict keep the marker contract", "marker renders the configured string and refuses a tracker on other",
    ],
  ),
  (
    "benny pack",
    [
      "benny pack sync copies only new files with --write, keeping local edits and destination-only files",
      "the pack carries every Benny file, and compare names each one's state",
    ],
  ),
  (
    "benny settings",
    [
      "benny settings enable merges into JSONC, keeping comments, and its undo writes it back",
      "enable_pstack keeps comments and other settings, and changes only the one key",
    ],
  ),
  (
    "benny prompt",
    [
      "benny prompt render fills the config path and channel, and refuses a path outside the repo",
      "prompt fills the config path and source channel, and refuses a path outside",
    ],
  ),
  (
    "benny committed",
    [
      "benny committed checks each file the automation reads on the branch; no git is missing_tool",
    ],
  ),
  (
    "benny artifacts",
    [
      "benny artifacts prune names expired captures, removes them only with --write, and refuses the repo",
      "benny artifacts check flags a directory inside the repo and a tracked recording",
      "expired keeps what is inside the retention window, oldest first",
    ],
  ),
  (
    "fix revisions",
    [
      "fix revisions answers a merged fix's parent and a pull request's merge base; no git is missing_tool",
    ],
  ),
  (
    "pr snapshot",
    [
      "pr snapshot answers each PR's state, checks, review and comments from gh's file",
    ],
  ),
  (
    "pr watch",
    [
      "pr watch answers a verdict once, the change it sees, or TIMEOUT at its limit",
      "pr watch on a stack: discovered from the current branch with git, ADVANCE, COMPLETE, missing_tool without git",
      "every state upstream's playbooks name reads to its verdict",
    ],
  ),
  (
    "pr lint",
    [
      "pr lint checks the title pattern, the headings in order and the line cap",
      "pr lint: the title pattern, the headings in order, empty ones, the cap",
    ],
  ),
  (
    "forge resolve",
    [
      "forge resolve answers origin with it on PATH and gh without, never running it",
    ],
  ),
  (
    "branch state",
    [
      "branch state reports the branch, commits ahead, diffstat and what is uncommitted",
    ],
  ),
  (
    "patch compare",
    ["patch compare: a restack keeps the patch id, an edit names its file"],
  ),
  (
    "botui slug",
    [
      "botui slug and check-url answer the slug and the URL's faults, nothing fetched",
    ],
  ),
  (
    "botui check-url",
    [
      "botui slug and check-url answer the slug and the URL's faults, nothing fetched",
    ],
  ),
  (
    "botui config",
    [
      "botui config previews, writes the key private once with --write, never echoing it, and its undo removes it",
      "botui config refuses a bad URL, a missing key file and another config: bad_input, not_found, conflict",
    ],
  ),
  (
    "botui wake",
    [
      "botui wake answers the body's fields from a webhook_event block, refusing a body that is not an object",
    ],
  ),
  (
    "tailnet urls",
    [
      "tailnet urls reads tailscale status --json, and says so without tailscale",
      "tailnet urls --probe GETs the node's own address with curl, unchecked without it",
    ],
  ),
  (
    "coverage",
    [
      "coverage reports every skill's steps, and the audit has no fault", "a fault introduced into the inventory is found",
    ],
  ),
  (
    "diff stat",
    [
      "diff stat counts a branch's lines, files and branches, per commit, through the working tree",
      "the commands that read a change refuse: usage, not_found, missing_tool",
    ],
  ),
  (
    "scope diff",
    [
      "scope diff lists files, hunks and symbols, and writes the uncommitted patch only with --write",
      "the commands that read a change refuse: usage, not_found, missing_tool",
    ],
  ),
  (
    "comments scan",
    [
      "comments scan tags the comments a change adds and counts those removed since a ref",
      "the commands that read a change refuse: usage, not_found, missing_tool",
    ],
  ),
  (
    "refs count",
    [
      "refs count lists a symbol's whole-word occurrences by kind", "the commands that read a change refuse: usage, not_found, missing_tool",
    ],
  ),
  (
    "history log",
    [
      "history log pairs reverts and fixups, and follows a path's symbol oldest first",
      "the commands that read a change refuse: usage, not_found, missing_tool",
    ],
  ),
  (
    "prose lint",
    [
      "prose lint answers each tell by rule id and line, its paths checked under --root",
      "the prose commands refuse: usage, bad_input, not_found",
    ],
  ),
  (
    "prose inventory",
    [
      "prose inventory measures agent-facing files and compares with an earlier answer",
      "the prose commands refuse: usage, bad_input, not_found",
    ],
  ),
  (
    "text repeats",
    [
      "text repeats finds texts said twice and files with nothing new", "the prose commands refuse: usage, bad_input, not_found",
    ],
  ),
  (
    "ts scan",
    [
      "ts scan lists the tells and the switches without a never default", "the code scans refuse: usage, not_found, missing_tool",
    ],
  ),
  (
    "rules check",
    [
      "rules check finds unenforced and missing enforcers, by path and by git grep",
      "rules check --exceptions names what each inline exception lacks", "the code scans refuse: usage, not_found, missing_tool",
    ],
  ),
  (
    "deps pin",
    [
      "deps pin reads each lockfile's pin and the patches that touch the package",
      "the code scans refuse: usage, not_found, missing_tool",
    ],
  ),
  (
    "commits check",
    [
      "commits check runs the check at each commit in a scratch copy and names the first red",
      "the commands that run a check refuse: usage, bad_input, not_found, missing_tool",
    ],
  ),
  (
    "idempotence check",
    [
      "idempotence check names each file the second run changed, and never writes the state",
      "the commands that run a check refuse: usage, bad_input, not_found, missing_tool",
    ],
  ),
  (
    "findings rerun",
    [
      "findings rerun answers each finding's fresh output beside the reported one",
      "the commands that run a check refuse: usage, bad_input, not_found, missing_tool",
    ],
  ),
]

///|
/// The command a `Runs` line names, by its words after `pstack-cli`: the
/// command, and its verb when it has one.
pub fn command_of(line : String) -> String {
  let words = words(line)
  if words.length() < 2 {
    return ""
  }
  if words[1] == "help" || words[1] == "coverage" || words[1] == "doctor" {
    return words[1]
  }
  if words.length() >= 3 && !words[2].has_prefix("-") {
    "\{words[1]} \{words[2]}"
  } else {
    words[1]
  }
}

///|
/// `line` split into words as a POSIX shell splits them: at blanks, a
/// quoted stretch kept whole, its quotes taken off.
pub fn words(line : String) -> Array[String] {
  let out = []
  let current = StringBuilder()
  let mut quote : Char? = None
  let mut started = false
  for c in line {
    match quote {
      Some(q) if c == q => quote = None
      Some(_) => current.write_char(c)
      None =>
        if c == '\'' || c == '"' {
          quote = Some(c)
          started = true
        } else if c == ' ' || c == '\t' {
          if started {
            out.push(current.to_string())
            current.reset()
            started = false
          }
        } else {
          current.write_char(c)
          started = true
        }
    }
  }
  if started {
    out.push(current.to_string())
  }
  out
}

///|
/// The tests `command_tests` names for `command`; none when it names none.
pub fn tests_of(command : String) -> FixedArray[String] {
  for entry in command_tests {
    if entry.0 == command {
      return entry.1
    }
  }
  []
}

///|
/// The shortest reason a judgment or a planned step may give: a blanket
/// reason ("needs judgment") is shorter, and says nothing of the step.
pub let min_reason : Int32 = 20

///|
/// Every fault in `audits` against the pinned skills: a skill with no audit
/// (missing), two audits of one path or two steps of one text (duplicate), an
/// audit whose `tree` is not the skill's now (stale), an audit of no skill,
/// a command the binary does not parse, a test that does not exist or a help
/// topic that does not (dangling), a command with no test (untested), an
/// audit with no step or a reason too short to say anything (empty).
/// `parses` says whether the binary's parser takes a command's words;
/// `topic` whether a help topic exists; `tests` is every test's name, or
/// `None` to leave test names unchecked, where no test list is at hand.
pub fn faults(
  audits : FixedArray[Audit],
  skills : Array[@catalog.Skill],
  tests : Array[String]?,
  parses : (Array[String]) -> Bool,
  topic : (String) -> Bool,
) -> Array[String] {
  let out = []
  let seen : Map[String, Bool] = Map([])
  for a in audits {
    if seen.contains(a.path) {
      out.push("duplicate: two audits of `\{a.path}`")
    }
    seen[a.path] = true
    let skill = skills.iter().find_first(s => s.path() == a.path)
    match skill {
      None => out.push("dangling: `\{a.path}` is no pinned skill")
      Some(s) =>
        if s.tree() != a.tree {
          out.push(
            "stale: `\{a.path}` was audited at tree \{a.tree}, and is \{s.tree()} now: audit its steps again, then record the new tree",
          )
        }
    }
    if a.steps.length() == 0 {
      out.push("empty: `\{a.path}` has no step")
    }
    let texts : Map[String, Bool] = Map([])
    for st in a.steps {
      if texts.contains(st.step) {
        out.push("duplicate: `\{a.path}` has the step `\{st.step}` twice")
      }
      texts[st.step] = true
      match st.kind {
        Runs(line) => {
          let command = command_of(line)
          let words = words(line)
          if words.length() < 2 ||
            words[0] != "pstack-cli" ||
            !parses(words[1:].to_owned()) {
            out.push(
              "dangling: `\{a.path}`: `\{line}` is not a command the binary takes",
            )
          }
          if command == "help" &&
            words.length() >= 3 &&
            !words[2].contains("<") &&
            !topic(words[2]) {
            out.push("dangling: `\{a.path}`: no help topic `\{words[2]}`")
          }
          let named = tests_of(command)
          if named.length() == 0 {
            out.push("untested: `\{a.path}`: `\{command}` has no test")
          }
          for t in named {
            if tests is Some(tests) && !tests.contains(t) {
              out.push(
                "dangling: `\{command}` names the test `\{t}`, which does not exist",
              )
            }
          }
        }
        Judgment(why) | Planned(_, why) =>
          if why.length() < min_reason {
            out.push(
              "empty: `\{a.path}`: the step `\{st.step}` gives no reason",
            )
          }
      }
    }
  }
  for s in skills {
    if !seen.contains(s.path()) {
      out.push("missing: `\{s.path()}` has no audit")
    }
  }
  out
}

///|
/// Each step `audits` still holds planned, as `<path>: <step>`. The suite is
/// complete only when there is none and no fault: a planned step is no
/// fault, so `faults` alone passes it.
pub fn planned(audits : FixedArray[Audit]) -> Array[String] {
  let out = []
  for a in audits {
    for st in a.steps {
      if st.kind is Planned(_, _) {
        out.push("\{a.path}: \{st.step}")
      }
    }
  }
  out
}

///|
/// The audit of `path`.
pub fn audit_of(path : String) -> Audit? {
  for a in audits {
    if a.path == path {
      return Some(a)
    }
  }
  None
}

///|
/// The commands proposed for planned steps, each with the skills that need
/// it, in the order first met.
pub fn planned_commands() -> Array[(String, Array[String])] {
  let out : Array[(String, Array[String])] = []
  for a in audits {
    for st in a.steps {
      guard st.kind is Planned(line, _) else { continue }
      let command = command_of(line)
      match out.search_by(e => e.0 == command) {
        Some(i) => if !out[i].1.contains(a.path) { out[i].1.push(a.path) }
        None => out.push((command, [a.path]))
      }
    }
  }
  out
}

///|
/// `coverage`'s answer: every skill's steps, the counts, the planned
/// commands, and `faults`.
pub fn report(skills : Array[@catalog.Skill], faults : Array[String]) -> Json {
  let mut runs = 0
  let mut judgment = 0
  let mut planned_n = 0
  let rows : Array[Json] = []
  for s in skills {
    let steps : Array[Json] = []
    let (tree, stale) = match audit_of(s.path()) {
      Some(a) => {
        for st in a.steps {
          steps.push(
            match st.kind {
              Runs(line) => {
                runs += 1
                {
                  "step": Json::string(st.step),
                  "kind": "runs",
                  "command": Json::string(line),
                  "tests": Json::array(
                    tests_of(command_of(line))
                    .iter()
                    .map(Json::string)
                    .collect(),
                  ),
                }
              }
              Judgment(why) => {
                judgment += 1
                {
                  "step": Json::string(st.step),
                  "kind": "judgment",
                  "why": Json::string(why),
                }
              }
              Planned(line, why) => {
                planned_n += 1
                {
                  "step": Json::string(st.step),
                  "kind": "planned",
                  "command": Json::string(line),
                  "why": Json::string(why),
                }
              }
            },
          )
        }
        (a.tree, a.tree != s.tree())
      }
      None => ("", true)
    }
    rows.push({
      "path": Json::string(s.path()),
      "name": Json::string(s.name()),
      "tree": Json::string(tree),
      "stale": Json::boolean(stale),
      "steps": Json::array(steps),
    })
  }
  let n = fn(x : Int32) { Json::number(x.to_double()) }
  {
    "revision": Json::string(@catalog.revision),
    "skills": Json::array(rows),
    "counts": {
      "skills": n(skills.length()),
      "steps": n(runs + judgment + planned_n),
      "runs": n(runs),
      "judgment": n(judgment),
      "planned": n(planned_n),
    },
    "planned_commands": Json::array(
      planned_commands().map(p => {
        Json::object({
          "command": Json::string(p.0),
          "skills": Json::array(p.1.map(Json::string)),
        })
      }),
    ),
    "complete": Json::boolean(
      planned(audits).length() == 0 && faults.length() == 0,
    ),
    "faults": Json::array(faults.map(Json::string)),
  }
}

///|
/// The section of a skill's help topic its audit writes: the commands that
/// run its fixed steps, the steps planned, and what stays with the agent.
pub fn section(path : String) -> String {
  guard audit_of(path) is Some(a) else { return "" }
  let runs = StringBuilder()
  let planned = StringBuilder()
  let agent = StringBuilder()
  for st in a.steps {
    match st.kind {
      Runs(line) => runs.write_string("- \{st.step} Run `\{line}`.\n")
      Planned(line, why) =>
        planned.write_string(
          "- \{st.step} Planned: `\{line}`, which \{lower_first(why)}\n",
        )
      Judgment(why) => agent.write_string("- \{st.step} Why: \{why}\n")
    }
  }
  let out = StringBuilder()
  let r = runs.to_string()
  if r != "" {
    out.write_string("## What pstack-cli runs\n\n\{r}\n")
  }
  let p = planned.to_string()
  if p != "" {
    out.write_string(
      "## Fixed steps not yet a command\n\nEach is fixed, with no judgment in it, and is planned as the command named; until then the agent does it by hand, as the skill says.\n\n\{p}\n",
    )
  }
  let j = agent.to_string()
  if j != "" {
    out.write_string("## What stays with the agent\n\n\{j}\n")
  }
  out.to_string()
}

///|
/// `text` with its first letter lowercase.
fn lower_first(text : String) -> String {
  if text.length() > 0 && text[0] >= 'A' && text[0] <= 'Z' {
    text[:1].to_owned().to_lower() + text[1:].to_owned()
  } else {
    text
  }
}
