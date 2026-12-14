///|
async test "eval blind previews, then copies each run blinded under a shuffled label, the key apart" {
  let scratch = Scratch::new()
  defer scratch.remove()
  let dir = scratch.dir("pstack-blind-")
  put(
    "\{dir}/runs/opus-arm/change.diff",
    "From 3a9f1c2d4e Mon Sep 17 00:00:00 2001\nFrom: bot\nSubject: fix\n--- a/x\n+++ b/x\n+fixed on branch feat/opus-arm at 3a9f1c2d4e\nCo-Authored-By: Claude <noreply@anthropic.com>\n",
  )
  put("\{dir}/runs/gemini-arm/notes.md", "gemini-arm says: done in deadbee1\n")
  let out = "\{dir}/blinded"
  let args = [
    "eval",
    "blind",
    "--runs",
    "\{dir}/runs",
    "--out",
    out,
    "--seed",
    "s1",
    "--strip",
    "feat/opus-arm",
  ]
  let (code, out_text, err) = run_isolated(args, dir)
  assert_eq((code, err), (0, ""))
  assert_false(@fs.exists(out))
  let a = answer_of(out_text)
  assert_eq(a.get("written"), Some(Json::boolean(false)))
  let (code, _, _) = run_isolated(args + ["--write"], dir)
  assert_eq(code, 0)
  let key = @json.parse(@fs.read_text("\{out}.key.json"))
  guard key is Object(k) && k.get("labels") is Some(Object(labels)) else {
    fail(key.stringify())
  }
  guard labels.get("run-1") is Some(String(first)) else { fail("no run-1") }
  let opus = if first == "opus-arm" { "run-1" } else { "run-2" }
  let diff = @fs.read_text("\{out}/\{opus}/change.diff")
  assert_eq(diff, "--- a/x\n+++ b/x\n+fixed on branch \{opus} at <sha>\n")
  assert_false(@fs.exists("\{out}/run-1/run-1.key.json"))
  // the same seed shuffles the same; a second write is a conflict
  let (code, _, _) = run_isolated(args + ["--write"], dir)
  assert_eq(code, 4)
  guard answer_of(out_text).get("undo") is Some(Array([String(undo)])) else {
    fail(out_text)
  }
  let _ = sh(dir, undo)
  assert_false(@fs.exists(out))
  assert_false(@fs.exists("\{out}.key.json"))
}

///|
async test "eval blind-check finds banned words in paths, contents and the prompt" {
  let scratch = Scratch::new()
  defer scratch.remove()
  let dir = scratch.dir("pstack-bcheck-")
  put("\{dir}/cand/src/parser.ts", "export const latest = 1\n")
  put("\{dir}/cand/tests/myTest.ts", "it works\n")
  put("\{dir}/prompt.md", "Please fix the parser.\nThis is an eval of you.\n")
  let (code, out, err) = run_isolated(
    [
      "eval",
      "blind-check",
      "--dir",
      "\{dir}/cand",
      "--prompt",
      "\{dir}/prompt.md",
    ],
    dir,
  )
  assert_eq((code, err), (0, ""))
  let a = answer_of(out)
  assert_eq(a.get("clean"), Some(Json::boolean(false)))
  guard a.get("hits") is Some(Array(hits)) else { fail(out) }
  let found = hits
    .iter()
    .filter_map(h => {
      guard h is Object(h) &&
        h.get("found_in") is Some(String(w)) &&
        h.get("word") is Some(String(word)) else {
        return None
      }
      Some("\{w}:\{word}")
    })
    .collect()
  assert_eq(found, ["path:test", "prompt:eval"])
  let (code, out, _) = run_isolated(
    ["eval", "blind-check", "--dir", "\{dir}/cand/src"],
    dir,
  )
  assert_eq(code, 0)
  assert_eq(answer_of(out).get("clean"), Some(Json::boolean(true)))
  let (code, _, _) = run_isolated(
    ["eval", "blind-check", "--dir", "\{dir}/none"],
    dir,
  )
  assert_eq(code, 6)
}

///|
async test "eval scorecard sums up each condition and prunes what fails the rule" {
  let scratch = Scratch::new()
  defer scratch.remove()
  let dir = scratch.dir("pstack-score-")
  let run = fn(c : String, s : Double, p : Int32) {
    "{\"condition\":\"\{c}\",\"score\":\{s},\"probes_passed\":\{p},\"probes\":5}"
  }
  put(
    "\{dir}/scores.json",
    "{\"runs\":[\{run("A", 8.0, 5)},\{run("A", 7.0, 5)},\{run("A", 9.0, 4)},\{run("B", 7.0, 5)},\{run("B", 6.5, 5)},\{run("B", 7.5, 5)},\{run("C", 3.0, 2)}],\"bytes\":{\"A\":{\"before\":18000,\"after\":9000}}}",
  )
  put(
    "\{dir}/rule.json",
    "{\"rules\":[{\"candidate\":\"A\",\"baseline\":\"B\",\"min_margin\":2,\"no_probe_regression\":true},{\"candidate\":\"B\",\"baseline\":\"C\",\"min_margin\":2}]}",
  )
  let (code, out, err) = run_isolated(
    [
      "eval",
      "scorecard",
      "--scores",
      "\{dir}/scores.json",
      "--rule",
      "\{dir}/rule.json",
    ],
    dir,
  )
  assert_eq((code, err), (0, ""))
  let a = answer_of(out)
  guard a.get("scorecard") is Some(Array([Object(line_a), _, _])) else {
    fail(out)
  }
  assert_eq(line_a.get("median"), Some(Json::number(8.0)))
  assert_eq(line_a.get("spread"), Some(Json::number(2.0)))
  assert_eq(line_a.get("bytes_after"), Some(Json::number(9000.0)))
  // A beats B by 1, under 2: pruned; B beats C by 4: kept
  assert_eq(a.get("prune"), Some(Json::array([Json::string("A")])))
  put("\{dir}/rule.json", "{\"candidate\":\"A\"}")
  let (code, _, _) = run_isolated(
    [
      "eval",
      "scorecard",
      "--scores",
      "\{dir}/scores.json",
      "--rule",
      "\{dir}/rule.json",
    ],
    dir,
  )
  assert_eq(code, 3)
  let (code, _, _) = run_isolated(
    ["eval", "scorecard", "--scores", "\{dir}/scores.json"],
    dir,
  )
  assert_eq(code, 2)
}
