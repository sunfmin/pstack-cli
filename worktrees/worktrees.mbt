///|
/// How recent, in days, a chat that touched a worktree keeps it in use.
pub let recent_chat_days : Int32 = 4

///|
/// What the service read of one worktree.
#derive(Eq, Debug)
pub(all) struct Seen {
  path : String
  head : String
  head_ms : Int64
  branch : String
  /// `git status --porcelain`'s lines.
  status : FixedArray[String]
  size_kb : Int64
  merged : Bool
  /// The commit `origin/<branch>` names; empty when there is none.
  remote_head : String
  /// Commits on HEAD not on `origin/<branch>`.
  ahead : Int32
  /// The newest transcript naming the worktree's path, in ms; 0 for none.
  last_chat_ms : Int64
  /// `#<n>/<state>` of the branch's pull request, as `--prs` gave it; `-`.
  pr : String
}

///|
/// Uncommitted work: `clean`, `wip:<n>` tracked edits (lost if removed), or
/// `scratch:<n>` untracked files only.
pub fn dirty(status : FixedArray[String]) -> String {
  let mut tracked = 0
  let mut untracked = 0
  for line in status {
    if line == "" {
      continue
    }
    if line.has_prefix("??") {
      untracked += 1
    } else {
      tracked += 1
    }
  }
  if tracked > 0 {
    "wip:\{tracked}"
  } else if untracked > 0 {
    "scratch:\{untracked}"
  } else {
    "clean"
  }
}

///|
/// Where the branch stands against origin: `detached`, `pushed`,
/// `ahead<n>`, or `no-remote`, from local refs only.
pub fn remote(seen : Seen) -> String {
  if seen.branch == "" {
    "detached"
  } else if seen.remote_head == "" {
    "no-remote"
  } else if seen.remote_head == seen.head {
    "pushed"
  } else {
    "ahead\{seen.ahead}"
  }
}

///|
/// The suggested bucket, as worktree-audit.sh suggests it: `hold-wip` for
/// tracked uncommitted edits, `hold-open-pr` for an open or draft PR,
/// `verify-recent-chat` for a chat in the last few days, `safe` when merged
/// or its PR is closed, else `review`. Advice, never permission.
pub fn bucket(seen : Seen, now_ms : Int64) -> String {
  if dirty(seen.status).has_prefix("wip:") {
    return "hold-wip"
  }
  if seen.pr.has_suffix("/open") || seen.pr.has_suffix("/draft") {
    return "hold-open-pr"
  }
  if seen.last_chat_ms > 0L &&
    (now_ms - seen.last_chat_ms) / 86_400_000L <= recent_chat_days.to_int64() {
    return "verify-recent-chat"
  }
  if seen.merged || seen.pr != "-" {
    "safe"
  } else {
    "review"
  }
}

///|
/// The worktrees `git worktree list --porcelain` names, the main one first.
pub fn listed(porcelain : String) -> Array[String] {
  let out = []
  for line in porcelain.split("\n") {
    if line.strip_prefix("worktree ") is Some(path) {
      out.push(path.to_owned())
    }
  }
  out
}

///|
/// The pull request of `branch` in `gh pr list --json number,state,headRefName`'s
/// answer, or in `origin pr list --json number,status,headRef`'s, as
/// `#<n>/<state>`, its state lowercased; `-` when none.
pub fn pr_of(prs : Json, branch : String) -> String {
  guard branch != "" && prs is Array(items) else { return "-" }
  for item in items {
    guard item is Object(pr) else { continue }
    let head = match
      (pr.get("headRefName"), pr.get("head"), pr.get("headRef")) {
      (Some(String(h)), _, _)
      | (_, Some(String(h)), _)
      | (_, _, Some(String(h))) => h
      _ => continue
    }
    if head != branch {
      continue
    }
    let number = match pr.get("number") {
      Some(Number(n, ..)) => n.to_int().to_string()
      _ => "?"
    }
    let state = match (pr.get("state"), pr.get("status")) {
      (Some(String(s)), _) | (_, Some(String(s))) => s.to_lower()
      _ => "?"
    }
    return "#\{number}/\{state}"
  }
  "-"
}

///|
/// One worktree as the inventory answers it.
pub fn row(seen : Seen, now_ms : Int64) -> Json {
  {
    "worktree": Json::string(seen.path),
    "branch": if seen.branch == "" {
      Json::null()
    } else {
      Json::string(seen.branch)
    },
    "head": Json::string(seen.head),
    "size_kb": if seen.size_kb >= 0L {
      Json::number(seen.size_kb.to_double())
    } else {
      Json::null()
    },
    "age_days": if seen.head_ms > 0L {
      Json::number(((now_ms - seen.head_ms) / 86_400_000L).to_double())
    } else {
      Json::null()
    },
    "merged": Json::boolean(seen.merged),
    "dirty": Json::string(dirty(seen.status)),
    "remote": Json::string(remote(seen)),
    "pr": Json::string(seen.pr),
    "last_chat": if seen.last_chat_ms > 0L {
      Json::number(seen.last_chat_ms.to_double())
    } else {
      Json::null()
    },
    "bucket": Json::string(bucket(seen, now_ms)),
  }
}

///|
/// The base the merge check uses when `--base` names none: the first of
/// `origin/HEAD`'s target, `origin/main`, `origin/master` that exists.
pub fn default_base(origin_head : String, exists : (String) -> Bool) -> String? {
  for cand in [origin_head, "origin/main", "origin/master"] {
    if cand != "" && exists(cand) {
      return Some(cand)
    }
  }
  None
}

///|
/// Whether a transcript's text names `worktree`: its path followed by `/` or
/// a quote, so `glint-482` never matches `glint-482-r37`.
pub fn names_worktree(text : String, worktree : String) -> Bool {
  text.contains(worktree + "/") || text.contains(worktree + "\"")
}
