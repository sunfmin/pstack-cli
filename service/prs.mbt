///|
/// How the user writes the file every `pr` command reads.
let gh_line : String = "write it with `gh pr view <n> --json \{@prs.gh_fields} > <file>` (or `gh pr list --state all --json …` for a stack): this tool never calls gh or the network"

///|
/// The pull requests in the file the user's `gh` wrote, or the refusal.
async fn read_prs(
  path : String,
) -> Result[Array[@prs.Pr], @core.Answer] noraise {
  let text = @fs.read_text(path) catch {
    _ =>
      return Err(
        @core.Answer::refuse(NotFound, "no PR file `\{path}`", gh_line),
      )
  }
  let json = @json.parse(text) catch {
    _ =>
      return Err(
        @core.Answer::refuse(BadInput, "`\{path}` is not JSON", gh_line),
      )
  }
  @prs.read_all(json).map_err(why => {
    @core.Answer::refuse(BadInput, "`\{path}`: \{why}", gh_line)
  })
}

///|
/// The refusal for a PR the file lacks.
fn no_pr(view : String, number : Int32) -> @core.Answer {
  @core.Answer::refuse(
    NotFound,
    "`\{view}` holds no PR #\{number}",
    "write the file again with that PR in it; \{gh_line}",
  )
}

///|
/// `pr snapshot`: each PR's status, title, body, commits and comments, or
/// the one `pr` names.
async fn pr_snapshot(view : String, pr : Int32, trunk : String) -> @core.Answer {
  let prs = match read_prs(view) {
    Ok(prs) => prs
    Err(refused) => return refused
  }
  let chosen = if pr == 0 {
    prs
  } else {
    match prs.iter().find_first(p => p.number == pr) {
      Some(p) => [p]
      None => return no_pr(view, pr)
    }
  }
  let unchecked = if trunk == "" {
    [
      "no --trunk given: a merged PR's landing is `merged`, not whether it reached trunk",
    ]
  } else {
    []
  }
  @core.Answer::report({
    "prs": Json::array(chosen.map(p => @prs.snapshot(p, trunk))),
    "unchecked": Json::array(unchecked.map(js)),
  })
}

///|
/// What one read of the file says: the status, its verdict word, whether a
/// watch stops there, and how many of a stack merged.
priv struct Seen {
  status : Json
  word : String
  settled : Bool
  merged : Int32
}

///|
/// What to watch in the file: one PR, or a stack's PRs bottom to top.
priv enum Target {
  One(Int32)
  Stack(Array[Int32])
}

///|
/// One read of `prs` for `target`; `Err` names a PR the file lacks.
fn observe(
  prs : Array[@prs.Pr],
  target : Target,
  trunk : String,
) -> Result[Seen, Int32] {
  match target {
    One(n) => {
      guard prs.iter().find_first(p => p.number == n) is Some(p) else {
        return Err(n)
      }
      let (v, _) = @prs.verdict(p)
      Ok({
        status: @prs.status(p, trunk),
        word: v.word(),
        settled: v.settled(),
        merged: if p.state is Merged {
          1
        } else {
          0
        },
      })
    }
    Stack(numbers) => {
      let stack = []
      for n in numbers {
        guard prs.iter().find_first(p => p.number == n) is Some(p) else {
          return Err(n)
        }
        stack.push(p)
      }
      let q = @prs.queue(stack, trunk)
      let word = match q {
        Object(o) =>
          match o.get("verdict") {
            Some(String(w)) => w
            _ => ""
          }
        _ => ""
      }
      Ok({
        status: q,
        word,
        settled: word == "COMPLETE" || word == "BLOCKER",
        merged: stack.filter(p => p.state is Merged).length(),
      })
    }
  }
}

///|
/// `pr watch`: reads the file once, or re-reads it every interval until the
/// verdict settles or changes, or the limit passes. It never calls gh: the
/// user's loop refreshes the file.
async fn pr_watch(w : @prs.Watch) -> @core.Answer raise Missing {
  let prs = match read_prs(w.view) {
    Ok(prs) => prs
    Err(refused) => return refused
  }
  let unchecked = []
  let target = if w.stack_prs.length() > 0 {
    Stack(w.stack_prs.iter().collect())
  } else {
    let start = if w.pr != 0 {
      match prs.iter().find_first(p => p.number == w.pr) {
        Some(p) => p
        None => return no_pr(w.view, w.pr)
      }
    } else if w.stack {
      if git_out(w.repo, ["rev-parse", "--git-dir"]) == "" {
        return @core.Answer::refuse(
          NotFound,
          "`\{w.repo}` is not a git repository",
          "pass `--pr <n>`, or `--repo` a repository whose current branch has the PR",
        )
      }
      let branch = git_out(w.repo, [
        "symbolic-ref", "--quiet", "--short", "HEAD",
      ])
      match prs.iter().find_first(p => branch != "" && p.head == branch) {
        Some(p) => p
        None =>
          return @core.Answer::refuse(
            NotFound,
            "`\{w.view}` holds no PR whose head is the current branch `\{branch}`",
            "pass `--pr <n>`; \{gh_line}",
          )
      }
    } else if prs.length() == 1 {
      prs[0]
    } else {
      return @core.Answer::usage(
        "`\{w.view}` holds \{prs.length()} PRs: name one with `--pr <n>`, or a stack with `--stack-prs`",
      )
    }
    if w.stack {
      let (numbers, forks) = @prs.stack_of(prs, start)
      for f in forks {
        unchecked.push(
          "two open PRs stack on `\{f}`: the stack stops below them; pass `--stack-prs` to choose",
        )
      }
      Stack(numbers)
    } else {
      One(start.number)
    }
  }
  if w.trunk == "" {
    unchecked.push(
      "no --trunk given: a merged PR's landing is `merged`, not whether it reached trunk",
    )
  }
  let first = match observe(prs, target, w.trunk) {
    Ok(seen) => seen
    Err(n) => return no_pr(w.view, n)
  }
  let answer = fn(
    verdict : String,
    seen : Seen,
    changed : Bool,
    watched_ms : Int64,
    reads : Int32,
    unreadable : Int32,
  ) {
    let o : Map[String, Json] = {
      "verdict": Json::string(verdict),
      "from": Json::string(first.word),
      "changed": Json::boolean(changed),
      "watched_s": Json::number((watched_ms / 1000L).to_double()),
      "reads": Json::number(reads.to_double()),
      "unreadable_reads": Json::number(unreadable.to_double()),
      "unchecked": Json::array(unchecked.map(js)),
    }
    match target {
      One(_) => o["pr"] = seen.status
      Stack(_) => o["stack"] = seen.status
    }
    @core.Answer::report(Json::object(o))
  }
  if w.status_only || first.settled {
    return answer(first.word, first, false, 0L, 1, 0)
  }
  let start = now_ms()
  let limit_ms = w.limit_s.to_int64() * 1000L
  let mut reads = 1
  let mut unreadable = 0
  let mut last = first
  while now_ms() - start < limit_ms {
    let left = limit_ms - (now_ms() - start)
    let wait = w.interval_s.to_int64() * 1000L
    @async.sleep((if wait < left { wait } else { left }).to_int())
    reads += 1
    let seen = match read_prs(w.view) {
      Ok(prs) =>
        match observe(prs, target, w.trunk) {
          Ok(seen) => Some(seen)
          Err(_) => None
        }
      Err(_) => None
    }
    guard seen is Some(seen) else {
      unreadable += 1
      continue
    }
    last = seen
    let changed = seen.status.stringify() != first.status.stringify()
    if seen.settled || changed {
      let word = if !seen.settled && seen.merged > first.merged {
        "ADVANCE"
      } else {
        seen.word
      }
      return answer(word, seen, changed, now_ms() - start, reads, unreadable)
    }
  }
  answer("TIMEOUT", last, false, now_ms() - start, reads, unreadable)
}

///|
/// The wall clock, in ms.
fn now_ms() -> Int64 {
  @env.now().reinterpret_as_int64()
}

///|
/// `pr lint`: the title against `type(scope): subject`, the body file
/// against the headings, their order and the line cap.
async fn pr_lint(title : String, body : String) -> @core.Answer {
  let text = @fs.read_text(body) catch {
    _ =>
      return @core.Answer::refuse(
        NotFound,
        "no body file `\{body}`",
        "write the PR body to a file and pass its path to `--body`",
      )
  }
  @core.Answer::report(@prs.lint(title, text))
}
