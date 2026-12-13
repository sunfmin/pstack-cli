///|
/// The directories a walk never enters: version control's and installed
/// packages', which hold no file of the caller's own.
let never_walked : Array[String] = [".git", "node_modules"]

///|
/// Every regular file under `root`, by its path relative to it, sorted. It
/// follows a link to a directory (a harness's skills are often links) once
/// per real directory, and leaves out what it cannot read.
async fn walk(root : String) -> Array[String] {
  let out = []
  let seen : Map[String, Bool] = Map([])
  walk_into(root, "", out, seen)
  out.sort()
  out
}

///|
async fn walk_into(
  root : String,
  rel : String,
  out : Array[String],
  seen : Map[String, Bool],
) -> Unit {
  let dir = if rel == "" { root } else { "\{root}/\{rel}" }
  let real = @fs.realpath(dir) catch { _ => return }
  if seen.contains(real) {
    return
  }
  seen[real] = true
  let names = @fs.readdir(dir, include_hidden=true, sort=true) catch {
    _ => return
  }
  for name in names {
    if never_walked.contains(name) {
      continue
    }
    let path = if rel == "" { name } else { "\{rel}/\{name}" }
    let kind = @fs.kind("\{root}/\{path}") catch { _ => continue }
    if kind == Regular {
      out.push(path)
    } else if kind == Directory {
      walk_into(root, path, out, seen)
    }
  }
}

///|
/// The refusal when `root` is not a directory; none when it is.
async fn not_a_dir(root : String, option : String) -> @core.Answer? {
  if is_dir(root) {
    return None
  }
  Some(
    @core.Answer::refuse(
      NotFound,
      "no directory `\{root}`",
      "pass `--\{option}` a directory that exists, or run it inside one",
    ),
  )
}

///|
/// The text of `path`, `-` for stdin, or the refusal naming it.
async fn read_or_refuse(path : String) -> Result[String, @core.Answer] {
  let read = @fs.read_text(if path == "-" { "/dev/stdin" } else { path }) catch {
    _ =>
      return Err(
        @core.Answer::refuse(
          NotFound,
          "no file `\{path}`",
          "pass a file that exists",
        ),
      )
  }
  Ok(read)
}
