///|
test "a planned command names each skill that needs it once" {
  for p in @audit.planned_commands() {
    let (command, skills) = p
    for i, s in skills {
      assert_eq(skills.search(s), Some(i), msg="\{command}: \{s} twice")
    }
  }
}

///|
test "the report is complete only with no step planned and no fault" {
  let complete = faults => {
    match @audit.report([], faults) {
      Object(o) => o.get("complete")
      _ => None
    }
  }
  assert_eq(@audit.planned(@audit.audits), [])
  assert_eq(complete([]), Some(Json::boolean(true)))
  assert_eq(complete(["a fault"]), Some(Json::boolean(false)))
}
