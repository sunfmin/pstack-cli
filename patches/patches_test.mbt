///|
test "per_file normalizes what a restack moves: index lines, hunk positions, whitespace" {
  let a =
    #|diff --git a/x.ts b/x.ts
    #|index 111..222 100644
    #|--- a/x.ts
    #|+++ b/x.ts
    #|@@ -1,3 +1,4 @@ fn
    #| a
    #|+b
    #|diff --git a/y.md b/y.md
    #|index 333..444 100644
    #|@@ -9 +9 @@
    #|-old
    #|+new
  let b =
    #|diff --git a/x.ts b/x.ts
    #|index 999..888 100644
    #|--- a/x.ts
    #|+++ b/x.ts
    #|@@ -10,3 +10,4 @@ fn
    #|  a
    #|+b
    #|diff --git a/y.md b/y.md
    #|index 333..444 100644
    #|@@ -9 +9 @@
    #|-old
    #|+newer
    #|diff --git a/z b/z
    #|@@ -0,0 +1 @@
    #|+z
  // the same file last in one diff and not in the other
  assert_eq(
    @patches.per_file(a + "\n").get("y.md"),
    @patches.per_file(a).get("y.md"),
  )
  let pa = @patches.per_file(a)
  let pb = @patches.per_file(b)
  assert_eq(pa.length(), 2)
  assert_eq(pa.get("x.ts"), pb.get("x.ts"))
  assert_eq(@patches.differing(pa, pb), ["y.md", "z"])
  assert_eq(@patches.differing(pa, pa), [])
}

///|
test "numstat and log rows" {
  assert_eq(@patches.numstat("3\t1\ta.mbt\n-\t-\timg.png\n"), [
    ("a.mbt", 3, 1),
    ("img.png", -1, -1),
  ])
  assert_eq(@patches.commits("abc\tfix(x): y\ndef\tz\n"), [
    ("abc", "fix(x): y"),
    ("def", "z"),
  ])
}
