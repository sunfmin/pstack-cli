///|
test "a diff is read into files, hunks and numbered lines" {
  let diff =
    #|diff --git a/a.ts b/a.ts
    #|index 1..2 100644
    #|--- a/a.ts
    #|+++ b/a.ts
    #|@@ -1,3 +1,4 @@ function pick(kind) {
    #|   if (kind === "a") {
    #|-    return 1
    #|+    return 2 // why: the new rate
    #|+  } else if (kind === "b") {
    #|   }
    #|diff --git a/run.sh b/run.sh
    #|new file mode 100755
    #|index 0000000..4163036
    #|--- /dev/null
    #|+++ b/run.sh
    #|@@ -0,0 +1,2 @@
    #|+#!/bin/sh
    #|+echo hi
    #|diff --git a/old.md b/old.md
    #|deleted file mode 100644
    #|--- a/old.md
    #|+++ /dev/null
    #|@@ -1 +0,0 @@
    #|-<!-- TODO: see #12 -->
  let files = @changes.parse(diff)
  assert_eq(files.map(f => (f.path, f.status)), [
    ("a.ts", "modified"),
    ("run.sh", "added"),
    ("old.md", "deleted"),
  ])
  let h = files[0].hunks[0]
  assert_eq(h.symbol, "function pick(kind) {")
  assert_eq(h.lines.length(), 5)
  assert_eq(h.lines[1].number, 2)
  assert_eq(h.lines[2].number, 2)
  assert_eq(h.lines[3].number, 3)
  let s = @changes.stat(files)
  assert_eq(s.counts.added, 4)
  assert_eq(s.counts.deleted, 2)
  assert_eq(s.counts.files_added, 1)
  assert_eq(s.counts.files_deleted, 1)
  assert_eq(s.chain_growth.length(), 1)
  assert_eq(s.chain_growth[0].line, 3)
  assert_eq(s.new_scripts.length(), 1)
  let added = @changes.added_comments(files)
  assert_eq(added.length(), 1)
  assert_eq(added[0].text, "// why: the new rate")
  assert_eq(@changes.removed_comments(files), [("old.md", 1)])
  assert_eq(@changes.tags("<!-- TODO: see #12 -->"), [
    "issue-link", "constraint",
  ])
}

///|
test "the log's reverts and fixups are paired with what they undo" {
  let log = [
    "c3\u{1f}2026-01-03\u{1f}Revert \"Add x\"\u{1f}This reverts commit a1.\n\u{1e}",
    "b2\u{1f}2026-01-02\u{1f}fixup! Add x\u{1f}\u{1e}", "a1\u{1f}2026-01-01\u{1f}Add x\u{1f}\u{1e}",
    "d0\u{1f}2025-12-31\u{1f}Add y (#7)\u{1f}\u{1e}",
  ].join("\n")
  let cs = @changes.commits(log)
  assert_eq(cs.map(c => (c.sha, c.pr)), [
    ("c3", 0),
    ("b2", 0),
    ("a1", 0),
    ("d0", 7),
  ])
  let ps = @changes.pairs(cs)
  assert_eq(ps.map(p => (p.sha, p.kind, p.target)), [
    ("c3", "revert", "a1"),
    ("b2", "fixup", "a1"),
  ])
}

///|
test "a mode-only change takes its path from the diff --git header" {
  let diff =
    #|diff --git a/bin/run.sh b/bin/run.sh
    #|old mode 100644
    #|new mode 100755
  let files = @changes.parse(diff)
  assert_eq(files.map(f => (f.path, f.status, f.mode)), [
    ("bin/run.sh", "modified", "100755"),
  ])
}
