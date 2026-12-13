///|
/// The fields a `gh pr view --json` or `gh pr list --json` answer needs for
/// every command here, as the help tells the user to write them.
pub let gh_fields : String = "number,title,state,isDraft,mergedAt,baseRefName,headRefName,headRefOid,mergeable,mergeStateStatus,reviewDecision,reviewRequests,statusCheckRollup,autoMergeRequest,body,commits,comments,reviews"

///|
/// Where a pull request stands, as gh's `state` and `isDraft` say.
#derive(Eq, Debug)
pub(all) enum State {
  Open
  Draft
  Merged
  Closed
}

///|
/// The lowercase word the answers use.
pub fn State::word(self : State) -> String {
  match self {
    Open => "open"
    Draft => "draft"
    Merged => "merged"
    Closed => "closed"
  }
}

///|
/// The check rollup, as one word: a failing check outweighs a pending one.
#derive(Eq, Debug)
pub(all) enum Checks {
  NoChecks
  Pending
  Failing
  Passing
}

///|
/// The lowercase word the answers use.
pub fn Checks::word(self : Checks) -> String {
  match self {
    NoChecks => "none"
    Pending => "pending"
    Failing => "failing"
    Passing => "passing"
  }
}

///|
/// The review state: changes requested outweighs a review still requested.
#derive(Eq, Debug)
pub(all) enum Review {
  NoReview
  Requested
  ChangesRequested
  Approved
}

///|
/// The lowercase word the answers use.
pub fn Review::word(self : Review) -> String {
  match self {
    NoReview => "none"
    Requested => "requested"
    ChangesRequested => "changes_requested"
    Approved => "approved"
  }
}

///|
/// One comment or review body: who wrote it, when, what it says.
#derive(Eq, Debug)
pub(all) struct Comment {
  author : String
  at : String
  body : String
}

///|
/// One pull request, as the user's `gh` wrote it.
#derive(Eq, Debug)
pub(all) struct Pr {
  number : Int32
  title : String
  state : State
  base : String
  head : String
  head_oid : String
  merged_at : String
  /// gh's `mergeable` is `CONFLICTING`, or `mergeStateStatus` is `DIRTY`.
  conflict : Bool
  checks : Checks
  /// The names of the failing checks, and of the pending ones.
  failing : Array[String]
  pending : Array[String]
  review : Review
  /// Auto-merge is armed (`autoMergeRequest` is set): it may only be queued.
  queued : Bool
  body : String
  /// Each commit: its oid and headline.
  commits : Array[(String, String)]
  /// The comments and the review bodies, oldest first.
  comments : Array[Comment]
}

///|
/// A string field of `o`; empty when absent or not a string.
fn text(o : Map[String, Json], key : String) -> String {
  match o.get(key) {
    Some(String(s)) => s
    _ => ""
  }
}

///|
/// The login of an `author` object.
fn login(o : Map[String, Json]) -> String {
  match o.get("author") {
    Some(Object(a)) => text(a, "login")
    _ => ""
  }
}

///|
/// The rollup of gh's `statusCheckRollup`: each CheckRun by its status and
/// conclusion, each StatusContext by its state.
pub fn rollup(items : Array[Json]) -> (Checks, Array[String], Array[String]) {
  let failing = []
  let pending = []
  let mut passing = 0
  for item in items {
    guard item is Object(c) else { continue }
    let name = if text(c, "name") != "" {
      text(c, "name")
    } else {
      text(c, "context")
    }
    let state = text(c, "state")
    let status = text(c, "status")
    let conclusion = text(c, "conclusion")
    if state != "" {
      match state {
        "SUCCESS" => passing += 1
        "PENDING" | "EXPECTED" => pending.push(name)
        _ => failing.push(name)
      }
    } else if status != "" && status != "COMPLETED" {
      pending.push(name)
    } else {
      match conclusion {
        "SUCCESS" | "NEUTRAL" | "SKIPPED" => passing += 1
        "" => pending.push(name)
        _ => failing.push(name)
      }
    }
  }
  let checks = if failing.length() > 0 {
    Failing
  } else if pending.length() > 0 {
    Pending
  } else if passing > 0 {
    Passing
  } else {
    NoChecks
  }
  (checks, failing, pending)
}

///|
/// One pull request read from gh's JSON object; `None` when it has no
/// number or no state.
pub fn read(json : Json) -> Pr? {
  guard json is Object(o) else { return None }
  guard o.get("number") is Some(Number(n, ..)) else { return None }
  let draft = o.get("isDraft") is Some(True)
  let state = match text(o, "state") {
    "OPEN" => if draft { Draft } else { Open }
    "MERGED" => Merged
    "CLOSED" => Closed
    _ => return None
  }
  let (checks, failing, pending) = match o.get("statusCheckRollup") {
    Some(Array(items)) => rollup(items)
    _ => (NoChecks, [], [])
  }
  let requested = match o.get("reviewRequests") {
    Some(Array(r)) => r.length() > 0
    _ => false
  }
  let review = match text(o, "reviewDecision") {
    "CHANGES_REQUESTED" => ChangesRequested
    "APPROVED" => Approved
    "REVIEW_REQUIRED" => Requested
    _ => if requested { Requested } else { NoReview }
  }
  let commits = []
  if o.get("commits") is Some(Array(cs)) {
    for c in cs {
      guard c is Object(c) else { continue }
      commits.push((text(c, "oid"), text(c, "messageHeadline")))
    }
  }
  let comments = []
  for key in ["comments", "reviews"] {
    guard o.get(key) is Some(Array(cs)) else { continue }
    for c in cs {
      guard c is Object(c) else { continue }
      let at = if text(c, "createdAt") != "" {
        text(c, "createdAt")
      } else {
        text(c, "submittedAt")
      }
      comments.push({ author: login(c), at, body: text(c, "body"), })
    }
  }
  comments.sort_by((a, b) => a.at.compare(b.at))
  Some({
    number: n.to_int(),
    title: text(o, "title"),
    state,
    base: text(o, "baseRefName"),
    head: text(o, "headRefName"),
    head_oid: text(o, "headRefOid"),
    merged_at: text(o, "mergedAt"),
    conflict: text(o, "mergeable") == "CONFLICTING" ||
    text(o, "mergeStateStatus") == "DIRTY",
    checks,
    failing,
    pending,
    review,
    queued: o.get("autoMergeRequest") is Some(Object(_)),
    body: text(o, "body"),
    commits,
    comments,
  })
}

///|
/// Every pull request in a file gh wrote: one object (`gh pr view`) or an
/// array of them (`gh pr list`). `Err` names the first entry it cannot read.
pub fn read_all(json : Json) -> Result[Array[Pr], String] {
  let items = match json {
    Array(items) => items
    Object(_) => [json]
    _ => return Err("neither a pull request object nor an array of them")
  }
  let out = []
  for i, item in items {
    match read(item) {
      Some(pr) => out.push(pr)
      None =>
        return Err(
          "entry \{i} has no `number` or no `state` of OPEN, MERGED or CLOSED",
        )
    }
  }
  Ok(out)
}

///|
/// watch-pr's verdict on one pull request.
#derive(Eq, Debug)
pub(all) enum Verdict {
  /// Nothing stands between it and merging but the merge itself.
  Ready
  /// Nothing to fix yet: checks or a review still pending.
  Waiting
  /// A person must act: a conflict, failing CI, changes requested, a draft,
  /// closed without merging.
  Blocker
  /// It merged.
  MergedPr
}

///|
/// The word the answers use.
pub fn Verdict::word(self : Verdict) -> String {
  match self {
    Ready => "READY"
    Waiting => "WAITING"
    Blocker => "BLOCKER"
    MergedPr => "MERGED"
  }
}

///|
/// Whether a watch stops at this verdict: every verdict but `Waiting`.
pub fn Verdict::settled(self : Verdict) -> Bool {
  !(self is Waiting)
}

///|
/// The verdict and its reasons, in watch-pr's order: merged; closed; then
/// every blocker (conflict, failing checks, changes requested, draft); then
/// what is pending.
pub fn verdict(pr : Pr) -> (Verdict, Array[String]) {
  if pr.state is Merged {
    return (MergedPr, [])
  }
  if pr.state is Closed {
    return (Blocker, ["closed without merging"])
  }
  let blockers = []
  if pr.conflict {
    blockers.push("conflict: \{pr.head} needs a rebase onto \{pr.base}")
  }
  if pr.checks is Failing {
    blockers.push("failing checks: " + pr.failing.join(", "))
  }
  if pr.review is ChangesRequested {
    blockers.push("changes requested")
  }
  if pr.state is Draft {
    blockers.push("draft")
  }
  if blockers.length() > 0 {
    return (Blocker, blockers)
  }
  let waits = []
  if pr.checks is Pending {
    waits.push("pending checks: " + pr.pending.join(", "))
  }
  if pr.review is Requested {
    waits.push("review requested")
  }
  if waits.length() > 0 {
    (Waiting, waits)
  } else {
    (Ready, [])
  }
}

///|
/// Where a merge left it: `merged-to-trunk`, `merged-into-parent` (its base
/// was another PR's branch), `queued` (open, auto-merge armed), or its state.
/// With no `trunk`, a merged one is just `merged`.
pub fn landing(pr : Pr, trunk : String) -> String {
  match pr.state {
    Merged =>
      if trunk == "" {
        "merged"
      } else if pr.base == trunk {
        "merged-to-trunk"
      } else {
        "merged-into-parent"
      }
    Open | Draft => if pr.queued { "queued" } else { pr.state.word() }
    Closed => "closed"
  }
}

///|
/// The verdict a stack's verifier posted: the newest comment whose first
/// word is `PASS+NOTES`, `PASS` or `FAIL`. Whether its author may give one
/// stays with the agent.
pub fn posted_verdict(pr : Pr) -> Comment? {
  let mut found = None
  for c in pr.comments {
    let first = c.body.trim(chars=" \t\r\n").to_owned()
    let word = match first.split(" ").next() {
      Some(w) => w.trim(chars="\r\n:.").to_owned()
      None => ""
    }
    let word = match word.split("\n").next() {
      Some(w) => w.to_owned()
      None => word
    }
    if word == "PASS" || word == "PASS+NOTES" || word == "FAIL" {
      found = Some({ author: c.author, at: c.at, body: word, })
    }
  }
  found
}

///|
/// The status of one pull request, as `pr watch` and `pr snapshot` answer
/// it.
pub fn status(pr : Pr, trunk : String) -> Json {
  Json::object(fields(pr, trunk))
}

///|
/// `status`'s fields, which `snapshot` extends.
fn fields(pr : Pr, trunk : String) -> Map[String, Json] {
  let (v, why) = verdict(pr)
  {
    "number": Json::number(pr.number.to_double()),
    "state": Json::string(pr.state.word()),
    "verdict": Json::string(v.word()),
    "why": Json::array(why.map(Json::string)),
    "base": Json::string(pr.base),
    "head": Json::string(pr.head),
    "head_oid": Json::string(pr.head_oid),
    "merged_at": if pr.merged_at == "" {
      Json::null()
    } else {
      Json::string(pr.merged_at)
    },
    "landing": Json::string(landing(pr, trunk)),
    "conflict": Json::boolean(pr.conflict),
    "checks": {
      "state": Json::string(pr.checks.word()),
      "failing": Json::array(pr.failing.map(Json::string)),
      "pending": Json::array(pr.pending.map(Json::string)),
    },
    "review": Json::string(pr.review.word()),
    "posted_verdict": match posted_verdict(pr) {
      Some(c) =>
        {
          "verdict": Json::string(c.body),
          "author": Json::string(c.author),
          "at": Json::string(c.at),
        }
      None => Json::null()
    },
  }
}

///|
/// The whole record `pr snapshot` answers: the status, then the title,
/// body, commits and comments.
pub fn snapshot(pr : Pr, trunk : String) -> Json {
  let o = fields(pr, trunk)
  o["title"] = Json::string(pr.title)
  o["body"] = Json::string(pr.body)
  o["commits"] = Json::array(
    pr.commits.map(c => {
      Json::object({ "oid": Json::string(c.0), "headline": Json::string(c.1) })
    }),
  )
  o["comments"] = Json::array(
    pr.comments.map(c => {
      Json::object({
        "author": Json::string(c.author),
        "at": Json::string(c.at),
        "body": Json::string(c.body),
      })
    }),
  )
  Json::object(o)
}

///|
/// The connected open stack through `start`, bottom to top: down while an
/// open PR's head is this one's base, up while exactly one open PR's base is
/// this one's head. The second list names each branch where two open PRs
/// stack on one, where the walk up stopped.
pub fn stack_of(prs : Array[Pr], start : Pr) -> (Array[Int32], Array[String]) {
  let open = prs.filter(p => p.state is (Open | Draft))
  let below = []
  let mut cur = start
  let seen : Map[Int32, Bool] = Map([])
  seen[start.number] = true
  while open.iter().find_first(p => p.head == cur.base) is Some(p) &&
        !seen.contains(p.number) {
    seen[p.number] = true
    below.push(p.number)
    cur = p
  }
  below.rev_in_place()
  below.push(start.number)
  let forks = []
  cur = start
  while true {
    let children = open.filter(p => {
      p.base == cur.head && !seen.contains(p.number)
    })
    if children.length() == 1 {
      seen[children[0].number] = true
      below.push(children[0].number)
      cur = children[0]
    } else {
      if children.length() > 1 {
        forks.push(cur.head)
      }
      break
    }
  }
  (below, forks)
}

///|
/// A queued stack's verdict, the PRs given bottom to top: `COMPLETE` when
/// all merged; else, on the lowest unmerged, `BLOCKER` when it is blocked
/// or closed, else `WAITING`. `ADVANCE` is a watch's: more merged than at
/// its start. The run is the contiguous `PASS`/`PASS+NOTES` from the lowest
/// unmerged, its ceiling the top of it. Answers the verdict, how many
/// merged, and the stack's answer.
pub fn queue(stack : Array[Pr], trunk : String) -> (String, Int32, Json) {
  let mut lowest : Pr? = None
  let mut merged = 0
  for p in stack {
    if p.state is Merged {
      merged += 1
    } else if lowest is None {
      lowest = Some(p)
    }
  }
  let (word, why) = match lowest {
    None => ("COMPLETE", [])
    Some(p) =>
      match verdict(p) {
        (Blocker, why) => ("BLOCKER", why.map(w => "#\{p.number}: \{w}"))
        (_, why) => ("WAITING", why.map(w => "#\{p.number}: \{w}"))
      }
  }
  let run = []
  let mut walking = false
  for p in stack {
    if !walking && p.state is Merged {
      continue
    }
    walking = true
    match posted_verdict(p) {
      Some({ body: "PASS" | "PASS+NOTES", .. }) => run.push(p.number)
      _ => break
    }
  }
  let json : Json = {
    "verdict": Json::string(word),
    "why": Json::array(why.map(Json::string)),
    "merged": Json::number(merged.to_double()),
    "lowest_unmerged": match lowest {
      Some(p) => Json::number(p.number.to_double())
      None => Json::null()
    },
    "run": Json::array(run.map(n => Json::number(n.to_double()))),
    "ceiling": match run.last() {
      Some(n) => Json::number(n.to_double())
      None => Json::null()
    },
    "prs": Json::array(stack.map(p => status(p, trunk))),
  }
  (word, merged, json)
}

///|
/// What `pr watch` was asked: the file the user's loop refreshes, which PR
/// or stack to watch in it, and its bounds.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct Watch {
  /// The file `gh pr view|list --json` wrote.
  view : String
  /// The PR; 0 for the file's only one, or the current branch's with `stack`.
  pr : Int32
  /// The trunk `landing` is judged against; empty for none.
  trunk : String
  /// Walk from the PR to its connected open stack.
  stack : Bool
  /// A queued stack's PRs, bottom to top; empty for none.
  stack_prs : FixedArray[Int32]
  /// Read once and answer.
  status_only : Bool
  /// The most seconds to watch, and the seconds between reads.
  limit_s : Int32
  interval_s : Int32
  /// The repository whose current branch names the PR, with `stack` and no
  /// `pr`.
  repo : String
}
