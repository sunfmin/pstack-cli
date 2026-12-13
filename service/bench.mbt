///|
/// `bench compare`: reads the runs file and asks the bench package, adding
/// the rank-sum test when it is asked for.
async fn bench_compare(path : String, rank_sum~ : Bool) -> @core.Answer {
  let text = @fs.read_text(if path == "-" { "/dev/stdin" } else { path }) catch {
    _ =>
      return @core.Answer::refuse(
        NotFound,
        "no runs file `\{path}`",
        "write the runs as `bench compare --help` shows, then pass its path",
      )
  }
  let json = @json.parse(text) catch {
    e =>
      return @core.Answer::refuse(
        BadInput,
        "`\{path}` is not JSON: \{e}",
        "write the runs as `bench compare --help` shows",
      )
  }
  match @bench.Runs::from_json(json) {
    Ok(runs) => {
      let answer = @bench.compare(runs).to_json(runs)
      if rank_sum && answer is Object(o) {
        o["rank_sum"] = @bench.rank_sum_json(runs.rank_sum())
      }
      @core.Answer::report(answer)
    }
    Err(why) =>
      @core.Answer::refuse(
        BadInput,
        "`\{path}`: \{why}",
        "write the runs as `bench compare --help` shows",
      )
  }
}

///|
/// `bench host`: the load average and core count, from `/proc` where there
/// is one, else `sysctl`; and the busiest processes from `ps`, when it is
/// there.
async fn bench_host() -> @core.Answer raise Missing {
  let unchecked = []
  let proc = @fs.read_text("/proc/loadavg") catch { _ => "" }
  let (load_text, cores_text) = if proc != "" {
    let (_, n) = tool("nproc", []) catch {
      _ =>
        (
          0,
          (@fs.read_text("/proc/cpuinfo") catch { _ => "" })
          .split("\nprocessor")
          .count()
          .to_string(),
        )
    }
    (proc, n)
  } else {
    let (_, l) = tool("sysctl", ["-n", "vm.loadavg"])
    let (_, n) = tool("sysctl", ["-n", "hw.ncpu"])
    (l, n)
  }
  guard @bench.load_average(load_text) is Some((one, five, fifteen)) else {
    return @core.Answer::refuse(
      NotFound,
      "could not read the load average: `\{load_text.trim(chars="\n")}`",
      "run `uptime` and read the load by hand",
    )
  }
  let cores = @string.parse_int(cores_text.trim(chars=" \n")) catch { _ => 0 }
  let top = match
    (Some(tool("ps", ["-Ao", "pcpu=,comm="])) catch { _ => None }) {
    Some((0, out)) => js(@bench.busiest(out, 5))
    _ => {
      unchecked.push("no `ps` on PATH: the busiest processes are not listed")
      Json::null()
    }
  }
  let busy = @bench.busy(one, cores)
  @core.Answer::report({
    "load": js([one, five, fifteen]),
    "cores": js(cores),
    "load_per_core": if cores > 0 {
      js(one / cores.to_double())
    } else {
      Json::null()
    },
    "busy_above": js(@bench.busy_load_per_core),
    "busy": js(busy),
    "top": top,
    "advice": js(
      if busy {
        "busy: quiet the host, or interleave the sides and say so in the report"
      } else {
        "quiet enough to measure"
      },
    ),
    "unchecked": js(unchecked),
  })
}
