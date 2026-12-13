///|
/// `bench compare`: reads the runs file and asks the bench package.
async fn bench_compare(path : String) -> @core.Answer {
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
    Ok(runs) => @core.Answer::report(@bench.compare(runs).to_json(runs))
    Err(why) =>
      @core.Answer::refuse(
        BadInput,
        "`\{path}`: \{why}",
        "write the runs as `bench compare --help` shows",
      )
  }
}
