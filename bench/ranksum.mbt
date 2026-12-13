///|
/// The most runs, both sides together, whose p `rank_sum` counts exactly;
/// past it, or with any tie, it uses the normal approximation.
pub let exact_max_runs : Int32 = 40

///|
/// A two-sided Mann-Whitney U test of side A against side B: each side's
/// finite values, `u_a` the pairs where A's value is larger (a tie counts
/// half) and `u_b` the rest, how many values share their value with another
/// (`ties`), whether `p` is `exact` or the normal approximation, and `p`.
#derive(Eq, Debug)
pub(all) struct RankSum {
  n_a : Int32
  n_b : Int32
  u_a : Double
  u_b : Double
  ties : Int32
  exact : Bool
  p : Double
}

///|
/// The two-sided Mann-Whitney U test of `a` against `b`, a value that is not
/// finite left out; `None` when a side has no finite value. Without a tie and
/// with at most `exact_max_runs` values, `p` is exact: twice the share of the
/// orderings whose smaller U is at most this one, at most 1. Else it is the
/// normal approximation, its variance corrected for ties and its |U - mean|
/// lessened by 0.5 (continuity); p is 1 when every value is equal.
pub fn rank_sum(a : Array[Double], b : Array[Double]) -> RankSum? {
  let finite = fn(x : Double) { !x.is_nan() && !x.is_inf() }
  let a = a.filter(finite)
  let b = b.filter(finite)
  let n_a = a.length()
  let n_b = b.length()
  if n_a == 0 || n_b == 0 {
    return None
  }
  let mut u_a = 0.0
  for x in a {
    for y in b {
      if x > y {
        u_a += 1.0
      } else if x == y {
        u_a += 0.5
      }
    }
  }
  let pairs = (n_a * n_b).to_double()
  let u_b = pairs - u_a
  // the sizes of the groups of equal values
  let all = a + b
  all.sort_by((x, y) => x.compare(y))
  let groups = []
  let mut i = 0
  while i < all.length() {
    let mut j = i + 1
    while j < all.length() && all[j] == all[i] {
      j += 1
    }
    groups.push(j - i)
    i = j
  }
  let ties = groups.fold(init=0, (acc, t) => if t > 1 { acc + t } else { acc })
  let n = n_a + n_b
  let u = if u_a < u_b { u_a } else { u_b }
  if ties == 0 && n <= exact_max_runs {
    let counts = u_counts(n_a, n_b)
    let total = counts.fold(init=0.0, (s, c) => s + c)
    let mut below = 0.0
    for k in 0..<=u.to_int() {
      below += counts[k]
    }
    let p = 2.0 * below / total
    return Some({
      n_a,
      n_b,
      u_a,
      u_b,
      ties,
      exact: true,
      p: if p > 1.0 {
        1.0
      } else {
        p
      },
    })
  }
  let nn = n.to_double()
  let tie_sum = groups.fold(init=0.0, (s, t) => {
    let t = t.to_double()
    s + (t * t * t - t)
  })
  let variance = pairs / 12.0 * (nn + 1.0 - tie_sum / (nn * (nn - 1.0)))
  let p = if variance <= 0.0 {
    1.0
  } else {
    let z = (pairs / 2.0 - u - 0.5) / variance.sqrt()
    let p = if z <= 0.0 { 1.0 } else { erfc(z / 2.0.sqrt()) }
    if p > 1.0 {
      1.0
    } else {
      p
    }
  }
  Some({ n_a, n_b, u_a, u_b, ties, exact: false, p, })
}

///|
/// How many orderings of `m` values of A and `n` of B, all distinct, give
/// each U from 0 to m·n: the largest value is A's, beating all n of B, or
/// B's, beating none.
fn u_counts(m : Int32, n : Int32) -> Array[Double] {
  // row[j] holds the counts for i values of A and j of B, i the outer loop
  let mut prev : Array[Array[Double]] = Array::makei(n + 1, _ => [1.0])
  for i in 1..<=m {
    let row : Array[Array[Double]] = [Array::make(1, 1.0)]
    for j in 1..<=n {
      let c = Array::make(i * j + 1, 0.0)
      // the largest is A's: U grows by j
      for k, x in prev[j] {
        c[k + j] += x
      }
      // the largest is B's: U is as it was
      for k, x in row[j - 1] {
        c[k] += x
      }
      row.push(c)
    }
    prev = row
  }
  prev[n]
}

///|
/// The complementary error function: a positive series for |x| under 2,
/// a continued fraction (Lentz's method) from 2 on, where 1 - erf would lose
/// its digits; erfc(-x) is 2 - erfc(x).
fn erfc(x : Double) -> Double {
  if x < 0.0 {
    return 2.0 - erfc(-x)
  }
  let pi = 3.141592653589793
  if x < 2.0 {
    // erf(x) = 2/sqrt(pi) e^(-x²) Σ 2ⁿ x^(2n+1) / (1·3·…·(2n+1))
    let mut term = x
    let mut sum = x
    let mut k = 0
    while term > 1.0e-17 * sum {
      k += 1
      term = term * 2.0 * x * x / (2 * k + 1).to_double()
      sum += term
    }
    return 1.0 - 2.0 / pi.sqrt() * @math.exp(-x * x) * sum
  }
  // erfc(x) = e^(-x²)/sqrt(pi) · 1/(x + (1/2)/(x + 1/(x + (3/2)/(x + …))))
  let tiny = 1.0e-300
  let mut f = x
  let mut c = x
  let mut d = 0.0
  let mut k = 1
  while k < 500 {
    let a = k.to_double() / 2.0
    d = x + a * d
    d = if d.abs() < tiny { tiny } else { d }
    c = x + a / c
    c = if c.abs() < tiny { tiny } else { c }
    d = 1.0 / d
    let delta = c * d
    f = f * delta
    if (delta - 1.0).abs() < 1.0e-16 {
      break
    }
    k += 1
  }
  @math.exp(-x * x) / pi.sqrt() / f
}

///|
/// The rank-sum test of the runs' side A against side B, every run kept.
pub fn Runs::rank_sum(self : Runs) -> RankSum? {
  rank_sum(
    self.samples.iter().filter(s => s.side == "A").map(s => s.value).collect(),
    self.samples.iter().filter(s => s.side == "B").map(s => s.value).collect(),
  )
}

///|
/// The test as `bench compare --test rank-sum` answers it; null when a side
/// has no finite value.
pub fn rank_sum_json(r : RankSum?) -> Json {
  guard r is Some(r) else { return Json::null() }
  let n = fn(x : Int32) { Json::number(x.to_double()) }
  {
    "test": "mann-whitney-u",
    "alternative": "two-sided",
    "method": if r.exact {
      "exact"
    } else {
      "normal"
    },
    "n_a": n(r.n_a),
    "n_b": n(r.n_b),
    "u_a": Json::number(r.u_a),
    "u_b": Json::number(r.u_b),
    "ties": n(r.ties),
    "p": Json::number(r.p),
  }
}
