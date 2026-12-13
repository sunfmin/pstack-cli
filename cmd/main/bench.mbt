///|
/// `bench compare`'s help.
fn bench_help() -> @help.CommandHelp {
  @help.CommandHelp::new(
    "bench",
    group=by_the_agent,
    text=(
      #|Compares two sides of a benchmark the way `benchmark-checklist` asks: at least {const:min_runs} runs a side, alternated, every error kept, the work checked, the median and range of each.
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
      #|`verdict` is `insufficient` when the evidence falls short, each reason in `gaps`: a side under {const:min_runs} runs, sides that did not alternate, any error in any run (the run is kept, never dropped), a run with no `work` or runs with different work, a value that is not a number. Else it is `no_measurable_difference` when the two ranges overlap (the gap is within run-to-run variation), else `a_better` or `b_better`. `limiter` is always null: timing alone never names a bottleneck; name it from a profile run you do not report. It refuses `not_found` for a missing file and `bad_input` for one that is not the shape above. Whether the sides were tuned, whether the result breaks a limit, and whether it matters end to end stay with the agent.
    ),
    args=[
      @help.Arg::positional("verb", help="What to do.", values=[
        ("compare", "Compare side A with side B."),
      ]),
      @help.Arg::option("runs", help="The runs file, as above; `-` for stdin."),
    ],
  )
}

///|
/// `bench compare`'s request.
fn bench_request(
  args : @argparse.Matches,
) -> Result[@core.Request, @core.Answer] {
  let runs = value(args, "runs")
  if runs == "" {
    return Err(@core.Answer::usage("`bench compare` takes `--runs <file>`"))
  }
  Ok(BenchCompare(runs~))
}
