///|
test "git_history names the git subcommand that reads history, past -C and -c" {
  assert_eq(@evals.git_history("git -C /r -c a=b log -3"), Some("git log"))
  assert_eq(
    @evals.git_history("cd x && /usr/bin/git show HEAD~1"),
    Some("git show"),
  )
  assert_eq(@evals.git_history("git status && git diff"), None)
  assert_eq(@evals.git_history("echo git log"), Some("git log"))
}

///|
test "inventory takes a files object or a list of paths, and refuses an empty one" {
  assert_eq(
    @evals.inventory(@json.parse("{\"files\":[{\"path\":\"A.md\"},\"b.md\"]}")),
    Ok(["A.md", "b.md"]),
  )
  assert_true(@evals.inventory(@json.parse("[]")) is Err(_))
  assert_true(@evals.inventory(@json.parse("{\"x\":1}")) is Err(_))
}
