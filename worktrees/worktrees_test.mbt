///|
fn seen(
  status~ : Array[String] = [],
  pr~ : String = "-",
  merged~ : Bool = false,
  last_chat_ms~ : Int64 = 0L,
  branch~ : String = "b",
  remote_head~ : String = "",
) -> @worktrees.Seen {
  {
    path: "/r/wt",
    head: "h1",
    head_ms: 0L,
    branch,
    status: FixedArray::from_array(status),
    size_kb: 10L,
    merged,
    remote_head,
    ahead: 2,
    last_chat_ms,
    pr,
  }
}

///|
test "buckets, in worktree-audit.sh's order" {
  let day = 86_400_000L
  let now = 100L * day
  assert_eq(
    @worktrees.bucket(seen(status=[" M a.ts", "?? b"], pr="#1/open"), now),
    "hold-wip",
  )
  assert_eq(
    @worktrees.bucket(seen(status=["?? b"], pr="#1/draft"), now),
    "hold-open-pr",
  )
  assert_eq(
    @worktrees.bucket(seen(last_chat_ms=now - 4L * day, merged=true), now),
    "verify-recent-chat",
  )
  assert_eq(
    @worktrees.bucket(seen(last_chat_ms=now - 5L * day, merged=true), now),
    "safe",
  )
  assert_eq(@worktrees.bucket(seen(pr="#3/merged"), now), "safe")
  assert_eq(@worktrees.bucket(seen(), now), "review")
}

///|
test "dirty and remote" {
  assert_eq(
    @worktrees.dirty(FixedArray::from_array(["?? x", "?? y"])),
    "scratch:2",
  )
  assert_eq(@worktrees.dirty(FixedArray::from_array([])), "clean")
  assert_eq(@worktrees.remote(seen(branch="")), "detached")
  assert_eq(@worktrees.remote(seen()), "no-remote")
  assert_eq(@worktrees.remote(seen(remote_head="h1")), "pushed")
  assert_eq(@worktrees.remote(seen(remote_head="h0")), "ahead2")
}

///|
test "pr_of reads gh's answer and origin's; names_worktree never matches a longer sibling" {
  let prs = @json.parse(
    "[{\"number\":7,\"state\":\"OPEN\",\"headRefName\":\"b\"},{\"number\":8,\"status\":\"merged\",\"head\":\"c\"}]",
  ) catch {
    _ => Json::null()
  }
  assert_eq(@worktrees.pr_of(prs, "b"), "#7/open")
  assert_eq(@worktrees.pr_of(prs, "c"), "#8/merged")
  assert_eq(@worktrees.pr_of(prs, "d"), "-")
  let origin = @json.parse(
    "[{\"number\":9,\"status\":\"draft\",\"headRef\":\"e\"}]",
  ) catch {
    _ => Json::null()
  }
  assert_eq(@worktrees.pr_of(origin, "e"), "#9/draft")
  assert_true(@worktrees.names_worktree("cd \"/r/glint-482\"", "/r/glint-482"))
  assert_false(
    @worktrees.names_worktree("cd /r/glint-482-r37/x", "/r/glint-482"),
  )
  assert_eq(
    @worktrees.listed(
      "worktree /r\nHEAD a\nbranch refs/heads/main\n\nworktree /r/wt\nHEAD b\n",
    ),
    ["/r", "/r/wt"],
  )
  assert_eq(
    @worktrees.default_base("", x => x == "origin/master"),
    Some("origin/master"),
  )
  assert_eq(@worktrees.default_base("", _ => false), None)
}

///|
test "volume reads df -Pk's last line, a filesystem with spaces kept whole" {
  let df = "Filesystem 1024-blocks Used Available Capacity Mounted on\nmap auto home 100 40 60 40% /System/Volumes/Data\n"
  assert_eq(
    @worktrees.volume(df).map(v => (v.filesystem, v.used_bytes, v.mount)),
    Some(("map auto home", 40960L, "/System/Volumes/Data")),
  )
  assert_eq(@worktrees.volume("nope"), None)
  assert_true(@worktrees.valid_name("arena-x.1_b"))
  assert_false(@worktrees.valid_name("-x"))
  assert_false(@worktrees.valid_name("A"))
  assert_eq(@worktrees.slots("s", 2, None, "/t").map(s => s.path), [
    "/t/s/candidate-1", "/t/s/candidate-2",
  ])
}
