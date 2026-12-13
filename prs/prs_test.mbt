///|
/// A pull request as `gh pr view --json` writes it, its fields overridden.
fn gh(
  number~ : Int32 = 7,
  state~ : String = "OPEN",
  draft~ : Bool = false,
  base~ : String = "main",
  head~ : String = "feat",
  checks~ : Array[Json] = [],
  decision~ : String = "",
  requests~ : Int32 = 0,
  mergeable~ : String = "MERGEABLE",
  auto~ : Bool = false,
  comments~ : Array[Json] = [],
) -> Json {
  {
    "number": Json::number(number.to_double()),
    "title": "feat(x): y",
    "state": Json::string(state),
    "isDraft": Json::boolean(draft),
    "mergedAt": if state == "MERGED" {
      Json::string("2026-12-01T00:00:00Z")
    } else {
      Json::null()
    },
    "baseRefName": Json::string(base),
    "headRefName": Json::string(head),
    "headRefOid": "abc",
    "mergeable": Json::string(mergeable),
    "mergeStateStatus": "CLEAN",
    "reviewDecision": Json::string(decision),
    "reviewRequests": Json::array(
      Array::make(requests, Json::object({ "login": Json::string("r") })),
    ),
    "statusCheckRollup": Json::array(checks),
    "autoMergeRequest": if auto {
      Json::object({ "mergeMethod": Json::string("SQUASH") })
    } else {
      Json::null()
    },
    "body": "## Why\nx\n",
    "commits": [{ "oid": "c1", "messageHeadline": "one" }],
    "comments": Json::array(comments),
    "reviews": [],
  }
}

///|
fn run(name : String, status : String, conclusion : String) -> Json {
  {
    "__typename": "CheckRun",
    "name": Json::string(name),
    "status": Json::string(status),
    "conclusion": Json::string(conclusion),
  }
}

///|
fn pr(json : Json) -> @prs.Pr {
  guard @prs.read(json) is Some(p) else { abort("unreadable fixture") }
  p
}

///|
fn verdict(json : Json) -> String {
  @prs.verdict(pr(json)).0.word()
}

///|
test "every state upstream's playbooks name reads to its verdict" {
  let pass = run("ci", "COMPLETED", "SUCCESS")
  // open, checks passing, approved: ready
  assert_eq(verdict(gh(checks=[pass], decision="APPROVED")), "READY")
  // draft blocks
  assert_eq(verdict(gh(draft=true, checks=[pass])), "BLOCKER")
  assert_eq(pr(gh(draft=true)).state, Draft)
  // merged and closed
  assert_eq(verdict(gh(state="MERGED")), "MERGED")
  assert_eq(verdict(gh(state="CLOSED")), "BLOCKER")
  // checks pending, failing, passing
  let pending = gh(checks=[pass, run("e2e", "IN_PROGRESS", "")])
  assert_eq(verdict(pending), "WAITING")
  assert_eq(pr(pending).pending, ["e2e"])
  let failing = gh(checks=[
    pass,
    run("lint", "COMPLETED", "FAILURE"),
    { "__typename": "StatusContext", "context": "ext", "state": "PENDING" },
  ])
  assert_eq(verdict(failing), "BLOCKER")
  assert_eq(pr(failing).checks, Failing)
  assert_eq(pr(failing).failing, ["lint"])
  assert_eq(pr(gh(checks=[pass])).checks, Passing)
  assert_eq(pr(gh()).checks, NoChecks)
  // review requested waits; changes requested blocks
  assert_eq(verdict(gh(checks=[pass], requests=1)), "WAITING")
  assert_eq(pr(gh(decision="REVIEW_REQUIRED")).review, Requested)
  assert_eq(verdict(gh(checks=[pass], decision="CHANGES_REQUESTED")), "BLOCKER")
  // a conflict blocks, naming the branch to rebase
  let (v, why) = @prs.verdict(pr(gh(mergeable="CONFLICTING")))
  assert_eq(v, Blocker)
  assert_eq(why, ["conflict: feat needs a rebase onto main"])
}

///|
test "landing tells merged-to-trunk from merged-into-parent and queued" {
  assert_eq(@prs.landing(pr(gh(state="MERGED")), "main"), "merged-to-trunk")
  assert_eq(
    @prs.landing(pr(gh(state="MERGED", base="feat-a")), "main"),
    "merged-into-parent",
  )
  assert_eq(@prs.landing(pr(gh(state="MERGED")), ""), "merged")
  assert_eq(@prs.landing(pr(gh(auto=true)), "main"), "queued")
  assert_eq(@prs.landing(pr(gh()), "main"), "open")
}

///|
test "read_all takes one object or an array, and names an entry it cannot read" {
  assert_eq(@prs.read_all(gh()).map(a => a.length()), Ok(1))
  assert_eq(
    @prs.read_all(Json::array([gh(), gh(number=8)])).map(a => a.length()),
    Ok(2),
  )
  assert_true(@prs.read_all(Json::array([gh(), Json::string("x")])) is Err(_))
  assert_true(@prs.read_all(Json::number(1.0)) is Err(_))
}

///|
fn says(body : String, at : String) -> Json {
  {
    "author": { "login": "verifier" },
    "body": Json::string(body),
    "createdAt": Json::string(at),
  }
}

///|
test "the stack walks base to head both ways, open PRs only" {
  let all = [
    pr(gh(number=1, base="main", head="a")),
    pr(gh(number=2, base="a", head="b")),
    pr(gh(number=3, base="b", head="c")),
    pr(gh(number=4, base="main", head="z")),
    pr(gh(number=5, base="c", head="d", state="CLOSED")),
  ]
  assert_eq(@prs.stack_of(all, all[1]), ([1, 2, 3], []))
  let forked = all + [pr(gh(number=6, base="b", head="e"))]
  assert_eq(@prs.stack_of(forked, all[0]), ([1, 2], ["b"]))
}

///|
test "a queued stack: waiting, advance by merges, blocker, complete, and its verified run" {
  let pass = run("ci", "COMPLETED", "SUCCESS")
  let stack = [
    pr(gh(number=1, state="MERGED", head="a")),
    pr(
      gh(number=2, base="a", head="b", checks=[run("ci", "QUEUED", "")], comments=[
        says("PASS", "2026-12-01"),
        says("FAIL", "2026-11-01"),
      ]),
    ),
    pr(
      gh(number=3, base="b", head="c", comments=[
        says("PASS+NOTES\nflaky", "2026-12-02"),
      ]),
    ),
    pr(
      gh(number=4, base="c", head="d", comments=[
        says("looks fine", "2026-12-02"),
      ]),
    ),
  ]
  let q = @prs.queue(stack, "main").2
  assert_eq(at(q, "verdict"), Some(Json::string("WAITING")))
  assert_eq(at(q, "lowest_unmerged"), Some(Json::number(2.0)))
  assert_eq(
    at(q, "run"),
    Some(Json::array([Json::number(2.0), Json::number(3.0)])),
  )
  assert_eq(at(q, "ceiling"), Some(Json::number(3.0)))
  let blocked = [
    stack[0],
    pr(gh(number=2, checks=[pass], decision="CHANGES_REQUESTED")),
  ]
  assert_eq(
    at(@prs.queue(blocked, "main").2, "verdict"),
    Some(Json::string("BLOCKER")),
  )
  let done = [stack[0], pr(gh(number=2, state="MERGED"))]
  let q = @prs.queue(done, "main").2
  assert_eq(at(q, "verdict"), Some(Json::string("COMPLETE")))
  assert_eq(at(q, "merged"), Some(Json::number(2.0)))
}

///|
test "pr lint: the title pattern, the headings in order, empty ones, the cap" {
  assert_eq(@prs.title_faults("fix(watch): stop at READY"), [])
  assert_eq(@prs.title_faults("feat(api)!: drop v1"), [])
  assert_eq(@prs.title_faults("Fix stuff").length(), 1)
  assert_eq(@prs.title_faults("Fix(x): y").length(), 1)
  assert_eq(@prs.title_faults("fix(): y").length(), 1)
  assert_eq(@prs.title_faults("fix(x):").length(), 1)
  let good = "## Why\nbecause\n\n## What changed\nx\n\n## Verification\nran it\n"
  assert_eq(@prs.body_faults(good), [])
  assert_eq(@prs.body_faults("## Scope\nx\n## Why\ny\n"), [
    "`## Why` comes after `## Scope`, out of order",
  ])
  assert_eq(@prs.body_faults("## Why\n\n## Scope\nx\n"), [
    "the section `## Why` is empty: drop it",
  ])
  assert_eq(@prs.body_faults("## Why\nx\n## Notes\ny\n").length(), 1)
  assert_eq(@prs.body_faults("## Why\nx\n## Why\ny\n"), [
    "`## Why` appears twice",
  ])
  assert_eq(@prs.body_faults("just text\n").length(), 1)
  let long = "## Why\n" + "x\n".repeat(39)
  assert_eq(@prs.body_faults(long), [])
  assert_eq(@prs.body_faults(long + "y\n").length(), 1)
  assert_true(@prs.within_cap(40))
  assert_false(@prs.within_cap(41))
  assert_eq(at(@prs.lint("fix(x): y", good), "ok"), Some(Json::boolean(true)))
}

///|
/// The field `key` of an answer.
fn at(json : Json, key : String) -> Json? {
  if json is Object(o) {
    o.get(key)
  } else {
    None
  }
}
