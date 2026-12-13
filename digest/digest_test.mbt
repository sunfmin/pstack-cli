///|
test "git_blob is git hash-object's id" {
  // `printf 'hello\n' | git hash-object --stdin`
  assert_eq(
    @digest.git_blob("hello\n"),
    "ce013625030ba8dba906f756967f9e9ca394464a",
  )
  // `git hash-object /dev/null`
  assert_eq(@digest.git_blob(""), "e69de29bb2d1d6434b8b29ae775ad8c2e48c5391")
  // `printf 'é' | git hash-object --stdin`: its length is its UTF-8 bytes'.
  assert_eq(@digest.git_blob("é"), "4b04fff51468d8ab5201ab02b725dc477bc7cb45")
}

///|
test "sha1 pads a message past one block" {
  // `printf '%0100d' 0 | git hash-object --stdin`
  assert_eq(
    @digest.git_blob(String::make(100, '0')),
    "e70fee9a9884d3e9064955a9dd3e5638f3f72612",
  )
}
