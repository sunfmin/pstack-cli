///|
/// The load per core past which a host is busy: a run there measures the
/// neighbours as much as the change.
pub let busy_load_per_core : Double = 0.5

///|
/// The 1, 5 and 15 minute load averages in `text`: Linux's `/proc/loadavg`
/// (`0.52 0.48 0.40 1/123 4567`) or macOS's `sysctl -n vm.loadavg`
/// (`{ 0.52 0.48 0.40 }`).
pub fn load_average(text : String) -> (Double, Double, Double)? {
  let nums = text
    .split(" ")
    .map(w => w.trim(chars="{}\n\t ").to_owned())
    .filter(w => w != "")
    .filter_map(w => {
      let d = @string.parse_double(w) catch { _ => return None }
      Some(d)
    })
    .collect()
  if nums.length() < 3 {
    None
  } else {
    Some((nums[0], nums[1], nums[2]))
  }
}

///|
/// A process and its share of a core, as `ps` reads it.
#derive(Eq, Debug, ToJson)
pub(all) struct Process {
  cpu : Double
  command : String
}

///|
/// The `top` busiest processes of `ps -Ao pcpu=,comm=`'s lines.
pub fn busiest(ps : String, top : Int32) -> Array[Process] {
  let out = []
  for line in ps.split("\n") {
    let line = line.trim(chars=" \t").to_owned()
    guard line.find(" ") is Some(i) else { continue }
    let cpu = @string.parse_double(line[:i].to_owned()) catch { _ => continue }
    out.push({ cpu, command: line[i + 1:].trim(chars=" ").to_owned(), })
  }
  out.sort_by((a, b) => b.cpu.compare(a.cpu))
  if out.length() > top {
    out[:top].to_owned()
  } else {
    out
  }
}

///|
/// Whether a host of `cores` at load `load` is busy.
pub fn busy(load : Double, cores : Int32) -> Bool {
  cores <= 0 || load / cores.to_double() > busy_load_per_core
}

///|
/// What `bench bound` is given: a changed piece's share of the run, a
/// speedup claimed for the whole, and a rate measured against a hardware
/// limit; each `None` when not given.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct Bound {
  share : Double?
  speedup : Double?
  rate : Double?
  limit : Double?
}

///|
/// Amdahl's ceiling on the whole run's speedup when a piece taking `share`
/// of it gets infinitely fast: `1 / (1 - share)`; `None` for a share of 1,
/// which has none.
pub fn ceiling(share : Double) -> Double? {
  if share >= 1.0 {
    None
  } else {
    Some(1.0 / (1.0 - share))
  }
}

///|
/// What `bench bound` answers: the ceiling and whether a claimed speedup
/// breaks it, the rate's share of the limit and whether it breaks it.
pub fn bound(b : Bound) -> Json {
  let findings : Array[Json] = []
  let ceil = b.share.bind(ceiling)
  let breaks_ceiling = match (b.speedup, ceil) {
    (Some(s), Some(c)) => Some(s > c)
    _ => None
  }
  if breaks_ceiling is Some(true) {
    findings.push(
      Json::string(
        "the claimed speedup is past Amdahl's ceiling for that share: the share or the measurement is wrong",
      ),
    )
  }
  let ratio = match (b.rate, b.limit) {
    (Some(r), Some(l)) => Some(r / l)
    _ => None
  }
  let breaks_limit = ratio.map(r => r > 1.0)
  if breaks_limit is Some(true) {
    findings.push(
      Json::string(
        "the rate is past the hardware limit: the run did less work than it claims, or the limit is wrong",
      ),
    )
  }
  let opt = fn(x : Double?) {
    match x {
      Some(x) => Json::number(x)
      None => Json::null()
    }
  }
  let flag = fn(x : Bool?) {
    match x {
      Some(x) => Json::boolean(x)
      None => Json::null()
    }
  }
  {
    "share": opt(b.share),
    "ceiling": opt(ceil),
    "speedup": opt(b.speedup),
    "breaks_ceiling": flag(breaks_ceiling),
    "rate": opt(b.rate),
    "limit": opt(b.limit),
    "of_limit": opt(ratio),
    "breaks_limit": flag(breaks_limit),
    "findings": Json::array(findings),
  }
}
