///|
/// `bench compare`'s help.
fn bench_help() -> @help.CommandHelp {
  @help.CommandHelp::new(
    "bench",
    group=by_the_agent,
    text=(
      #|Runs `benchmark-checklist`'s fixed checks: whether the host is quiet enough to measure on, whether two sides' runs are enough evidence and what they say, and whether a result breaks a limit.
      #|
      #|`bench compare` compares two sides of a benchmark the way the checklist asks: at least {const:min_runs} runs a side, alternated, every error kept, the work checked, the median and range of each.
      #|
      #|Run it on the runs you timed, before you report or act on a number. It reads the runs file on the caller's machine (`-` for stdin) and writes nothing:
      #|
      #|```json
      #|{"metric": "export p50", "unit": "ms", "better": "lower",
      #| "samples": [{"side": "A", "value": 41.2, "errors": 0, "work": 60000}, {"side": "B", "value": 33.0, "errors": 0, "work": 60000}, …]}
      #|```
      #|
      #|`samples` are in the order they ran; `side` is `A` (before) or `B` (after); `errors` counts failures and non-success responses in the run; `work` is what the run did (rows written, bytes read), so a run whose work never happened is seen; `better` is `lower` (time) or `higher` (throughput), `lower` when not given. It answers:
      #|
      #|```json
      #|{"metric": "export p50", "unit": "ms", "better": "lower", "verdict": "b_better",
      #| "a": {"runs": 5, "errors": 0, "median": 41, "min": 40, "max": 43}, "b": {"runs": 5, "errors": 0, "median": 33, "min": 32, "max": 35},
      #| "difference": -8, "percent": -19.5, "gaps": [], "limiter": null}
      #|```
      #|
      #|`verdict` is `insufficient` when the evidence falls short, each reason in `gaps`: a side under {const:min_runs} runs, sides that did not alternate, any error in any run (the run is kept, never dropped), a run with no `work` or runs with different work, a value that is not a number. Else it is `no_measurable_difference` when the two ranges overlap (the gap is within run-to-run variation), else `a_better` or `b_better`. `limiter` is always null: timing alone never names a bottleneck; name it from a profile run you do not report. It refuses `not_found` for a missing file and `bad_input` for one that is not the shape above. Whether the sides were tuned, and whether it matters end to end stay with the agent.
      #|
      #|`--test rank-sum` adds, for a close call, a two-sided Mann-Whitney U test of A's values against B's to the same answer, which is otherwise unchanged; `verdict` and `gaps` are still judged as above, and the test never changes them:
      #|
      #|```json
      #|"rank_sum": {"test": "mann-whitney-u", "alternative": "two-sided", "method": "exact", "n_a": 5, "n_b": 5, "u_a": 25, "u_b": 0, "ties": 0, "p": 0.0079}
      #|```
      #|
      #|`u_a` counts the pairs (one run of A, one of B) where A's value is larger, a tie counting half, and `u_b` the rest; `u_a` above `u_b` means A's values tend larger. Every run of each side is ranked, an errored one too; a value that is not a finite number is left out, and `n_a` and `n_b` say how many were ranked. `ties` is how many values share their value with another. With no tie and at most {const:exact_max_runs} runs in all, `method` is `exact`: `p` is twice the share of all orderings of the runs whose smaller U is at most this one, capped at 1. With any tie, or more runs, it is `normal`: the normal approximation, its variance corrected for the ties and |U - n_a·n_b/2| lessened by 0.5; when every value is equal it is 1. These are scipy's `mannwhitneyu` results (exact, else asymptotic with the continuity correction). `rank_sum` is null when a side has no finite value. A small `p` says only that the two sides' values are unlikely to come from one distribution; it is no verdict when `gaps` is not empty, it says nothing of how large the difference is or whether it matters, and with {const:min_runs} runs a side the exact test never goes below 2/252, about 0.0079, so it cannot tell a small effect apart. Runs that drift, warm up or share a busy host break its assumption of independent runs. Which threshold to read `p` against, the limiter and whether the difference matters stay with the agent. Any other `--test` is `bad_input`.
      #|
      #|`bench host` reads the load average and the core count (Linux's `/proc/loadavg` and `nproc`; elsewhere `sysctl -n vm.loadavg hw.ncpu`) and the five busiest processes (`ps -Ao pcpu=,comm=`), before you run: `{"load": [1m, 5m, 15m], "cores", "load_per_core", "busy_above": {const:busy_load_per_core}, "busy", "top": [{"cpu", "command"}], "advice", "unchecked"}`. `busy` is true past {const:busy_load_per_core} load per core: quiet the host, or interleave the sides and say so. Without `ps`, `top` is null and `unchecked` says so; without `sysctl` (and no `/proc`) it refuses `missing_tool`.
      #|
      #|`bench bound` does the arithmetic of "did it break limits?" on numbers you give it: with `--share` (the changed piece's fraction of the whole run, 0 to 1), Amdahl's `ceiling`, `1 / (1 - share)`, and with `--speedup` whether the claimed speedup of the whole breaks it; with `--rate` and `--limit` (a measured rate and the hardware limit, in one unit), `of_limit`, their ratio, and whether it breaks 1. It answers `{"share", "ceiling", "speedup", "breaks_ceiling", "rate", "limit", "of_limit", "breaks_limit", "findings"}`, null for what was not given; a broken limit is a finding, not a refusal. It refuses `usage` with neither `--share` nor `--rate` and `--limit`, and `bad_input` for a share outside 0 to 1, a value that is not a number or one under 0, or a limit of 0. Which share and limit apply stay with the agent.
    ),
    args=[
      @help.Arg::positional("verb", help="What to do.", values=[
        ("compare", "Compare side A with side B."),
        ("host", "Say whether the host is quiet enough to measure on."),
        (
          "bound", "Check a result against Amdahl's ceiling and a hardware limit.",
        ),
      ]),
      @help.Arg::option(
        "runs",
        help="For `compare`: the runs file, as above; `-` for stdin.",
      ),
      @help.Arg::option(
        "test",
        help="For `compare`: `rank-sum` adds the two-sided Mann-Whitney U test.",
      ),
      @help.Arg::option(
        "share",
        help="For `bound`: the changed piece's fraction of the whole run, 0 to 1.",
      ),
      @help.Arg::option(
        "speedup",
        help="For `bound`: the speedup claimed for the whole run.",
      ),
      @help.Arg::option("rate", help="For `bound`: the rate measured."),
      @help.Arg::option(
        "limit",
        help="For `bound`: the hardware limit, in the rate's unit.",
      ),
    ],
  )
}

///|
/// `bench compare`'s request.
fn bench_request(
  args : @argparse.Matches,
) -> Result[@core.Request, @core.Answer] {
  match value(args, "verb") {
    "host" => return Ok(BenchHost)
    "bound" => return bound_request(args)
    _ => ()
  }
  let runs = value(args, "runs")
  if runs == "" {
    return Err(@core.Answer::usage("`bench compare` takes `--runs <file>`"))
  }
  match value(args, "test") {
    "" => Ok(BenchCompare(runs~, rank_sum=false))
    "rank-sum" => Ok(BenchCompare(runs~, rank_sum=true))
    other =>
      Err(
        bad_input(["`--test \{other}` is no test: the one test is `rank-sum`"]),
      )
  }
}

///|
/// `bench bound`'s request, or the refusal naming each bad value.
fn bench_bound_values(
  args : @argparse.Matches,
) -> Result[@bench.Bound, @core.Answer] {
  let faults = []
  let real = fn(name : String) -> Double? {
    let given = value(args, name)
    if given == "" {
      return None
    }
    let d = @string.parse_double(given) catch {
      _ => {
        faults.push("`--\{name} \{given}` is not a number")
        return None
      }
    }
    if d < 0.0 {
      faults.push("`--\{name} \{given}` is under 0")
    }
    Some(d)
  }
  let b : @bench.Bound = {
    share: real("share"),
    speedup: real("speedup"),
    rate: real("rate"),
    limit: real("limit"),
  }
  if b.share is Some(s) && s > 1.0 {
    faults.push("`--share \{s}` is past 1: a share is a fraction of the run")
  }
  if b.limit is Some(l) && l == 0.0 {
    faults.push("`--limit 0`: a limit is above 0")
  }
  if faults.length() > 0 {
    return Err(bad_input(faults))
  }
  if b.share is None && (b.rate is None || b.limit is None) {
    return Err(
      @core.Answer::usage(
        "`bench bound` takes `--share <fraction>`, or `--rate <x> --limit <y>`",
      ),
    )
  }
  Ok(b)
}

///|
/// `bench bound`'s request.
fn bound_request(
  args : @argparse.Matches,
) -> Result[@core.Request, @core.Answer] {
  bench_bound_values(args).map(b => BenchBound(b))
}
