///|
/// Answers every command: the one function the binary carries a `Request` to.
/// It reads the machine it runs on, the caller's: each command's help says
/// what.
pub async fn handle(request : @core.Request) -> @core.Answer {
  match request {
    Doctor => Doctor(findings=[])
    RecallSearch(query) => @core.Answer::report(recall_search(query))
  }
}
