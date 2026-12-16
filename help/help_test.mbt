///|
/// Two commands that are requests: one without verbs, and one whose verbs
/// share a field.
priv enum Sample {
  Show
  Note
}

///|
impl @help.Command for Sample with fn help(self) {
  match self {
    Show =>
      @help.CommandHelp::new(
        "show",
        group="Run by the agent",
        text="Shows one.",
        args=[
          @help.Arg::positional("id", help="Which one.", field=Text),
          @help.Arg::option("format", help="How.", default="json"),
          @help.Arg::option("title", help="Its title.", default=""),
        ],
      )
    Note =>
      @help.CommandHelp::new(
        "note",
        group="Run by the agent",
        text="Keeps notes.",
        args=[
          @help.Arg::positional("verb", help="What to do.", values=[
            ("add", "Adds a note."),
            ("list", "Lists the notes."),
          ]),
          @help.Arg::option("text", help="The note.", field=Text, verbs=["add"]),
          @help.Arg::option("since", help="From when.", field=Optional(Text)),
        ],
      )
  }
}

///|
fn sample() -> @help.Help[Sample] {
  @help.Help::new("tool", text="A tool.", commands=[Show, Note])
}

///|
/// The request `argv` asks of [sample], as JSON text, or the refusal.
fn requested(argv : Array[String]) -> String raise {
  let help = sample()
  guard help.parse(argv) is Run(command, matches) else {
    fail("not a command to run: \{argv.join(" ")}")
  }
  match help.request(command, matches) {
    Ok(json) => json.stringify()
    Err(why) => why
  }
}

///|
test "a page shows a default that says something, and no empty one" {
  let page = sample().command_help("show")
  assert_true(page.contains("  - Default: `json`\n"), msg=page)
  assert_false(page.contains("Default: ``"), msg=page)
}

///|
test "a verb's request holds its own fields and those beside every verb, no other verb's" {
  assert_eq(
    requested(["note", "add", "--text", "x", "--since", "today"]),
    (
      #|{"command":"note","verb":"add","text":"x","since":"today"}
    ),
  )
  assert_eq(
    requested(["note", "list"]),
    (
      #|{"command":"note","verb":"list","since":null}
    ),
  )
}

///|
test "a field given empty is not given: needed, it is refused" {
  assert_eq(requested(["show", "7"]), "{\"command\":\"show\",\"id\":\"7\"}")
  assert_eq(requested(["show", ""]), "`tool show` takes `<id>`")
}

///|
test "the generated Request has an enum of verbs only for a command with verbs, each field in its place" {
  let source = sample().request_source(rewrite="tool rewrite")
  for
    expected in [
      "  Show(id~ : String)\n", "  Note(NoteVerb, since~ : String?)\n", "pub(all) enum NoteVerb {\n  /// `note add`: Adds a note.\n  Add(text~ : String)\n  /// `note list`: Lists the notes.\n  List\n}\n",
      // an arm that fits in 80 columns is one line; a longer one is two
       "    (\"show\", None) => Show(id=fields.need(\"id\"))\n", "    Note(Add(text~), since~) =>\n      @help.tagged(\"note\", [(\"text\", ToJson::to_json(text)), (\"since\", @help.nullable(since))], verb=\"add\")\n",
      "    (\"note\", Some(\"list\")) => Note(List, since=fields.optional(\"since\"))\n",
    ] {
    assert_true(source.contains(expected), msg="no \{expected} in:\n\{source}")
  }
  assert_false(source.contains("ShowVerb"), msg=source)
}

///|
/// A command whose arguments are the test's.
priv struct Taking(Array[@help.Arg])

///|
impl @help.Command for Taking with fn help(self) {
  @help.CommandHelp::new(
    "note",
    group="Run by the agent",
    text="Keeps notes.",
    args=self.0,
  )
}

///|
/// The faults of a command with verbs `add` and `list` and two options of
/// one key, the first for `first`, the second for `second`.
fn key_faults(first : Array[String], second : Array[String]) -> Array[String] {
  let args = [
    @help.Arg::positional("verb", help="What to do.", values=[
      ("add", "Adds."),
      ("list", "Lists."),
    ]),
    @help.Arg::option("text", help="The note.", field=Text, verbs=first),
    @help.Arg::option(
      "body",
      help="The note.",
      field=Text,
      key="text",
      verbs=second,
    ),
  ]
  try
    @help.check(
      @help.Help::new("tool", text="A tool.", commands=[Taking(args)]),
    )
  catch {
    Faults(faults) => faults
  } noraise {
    _ => []
  }
}

///|
test "two fields of one key are a fault where one verb takes both" {
  let fault = ["`--body <body>` of `tool note`: a second field `text`"]
  assert_eq(key_faults([], ["add"]), fault)
  assert_eq(key_faults(["add"], []), fault)
  assert_eq(key_faults(["add"], ["list", "add"]), fault)
  assert_eq(key_faults(["add"], ["list"]), [])
}
