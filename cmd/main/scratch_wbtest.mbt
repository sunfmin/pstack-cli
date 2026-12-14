///|
/// A test's scratch directories: each made in the system's temporary
/// directory by `dir`, all removed by `remove`. A test makes one, and defers
/// its removal on the next line, so its directories go when it ends, passed
/// or failed:
///
///   let scratch = Scratch::new()
///   defer scratch.remove()
///
/// One per test, never shared: the tests of a package run side by side.
struct Scratch {
  dirs : Array[String]
}

///|
fn Scratch::new() -> Scratch {
  { dirs: [], }
}

///|
/// A new, empty directory named from `prefix`, removed with the others.
async fn Scratch::dir(self : Scratch, prefix : String) -> String {
  let dir = @fs.tmpdir(prefix~)
  self.dirs.push(dir)
  dir
}

///|
/// Removes every directory `dir` made, whole, even when the test is
/// cancelled: a test defers it.
async fn Scratch::remove(self : Scratch) -> Unit nocancel {
  @async.protect_from_cancel(() => {
    for dir in self.dirs {
      @fs.remove(dir, recursive=true, allow_missing=true) catch {
        _ => ()
      }
    }
  })
}

///|
async test "a test's scratch directories go when it fails" {
  let made = []
  let failing = async fn() -> Unit {
    let scratch = Scratch::new()
    defer scratch.remove()
    made.push(scratch.dir("pstack-scratch-"))
    made.push(scratch.dir("pstack-scratch-"))
    @fs.write_text("\{made[0]}/kept", "x")
    fail("fails on purpose")
  }
  let failed = try {
    failing()
    false
  } catch {
    _ => true
  }
  assert_true(failed)
  assert_eq(made.length(), 2)
  for dir in made {
    assert_false(@fs.exists(dir), msg=dir)
  }
}
