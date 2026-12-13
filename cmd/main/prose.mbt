///|
/// `prose lint` and `prose inventory`'s help.
fn prose_help() -> @help.CommandHelp {
  @help.CommandHelp::new(
    "prose",
    group=by_the_agent,
    text=(
      #|Finds the lexical tells the writing skills name in a text, and measures the agent-facing files of a tree: the fixed parts of unslop, teach, technical-writing, ketchup and no-prose.
      #|
      #|`prose lint --file <file> --rules <set>` reads the file (`-` for stdin) and answers each tell with its rule's stable id, its line, what matched, and what the rule asks; fenced code, code spans, link targets and URLs are never read as prose. The rule sets:
      #|
      #|- `unslop`, by unslop's own numbers: `unslop-7` AI vocabulary, `unslop-8` "serves as", `unslop-9` "not just X, but Y", `unslop-13` em and en dashes and spaced hyphens, `unslop-17` title-case headings, `unslop-18` emoji, `unslop-19` curly quotes, `unslop-20` chatbot phrases, `unslop-22` praise openers, `unslop-23` filler, `unslop-24` more than one hedge in the text, `unslop-26` metaphor nouns, `unslop-31` "utilize" and "leverage".
      #|- `teach`: `teach-dash` em dashes, `teach-framing` labels such as "TL;DR" and "the key insight", `teach-pacing` pacing theater, `teach-lowercase` an all-lowercase text, `teach-commas` a sentence of more than {const:max_commas} commas.
      #|- `technical-writing`: `tw-banned-word` (please, simply, easy, quickly), `tw-semicolon`, `tw-dash`, `tw-slash`, `tw-plural-s` ("(s)"), `tw-latin` (e.g., i.e., etc.), `tw-heading-case`, `tw-h1` (a second h1), `tw-heading-skip`, `tw-long-instruction` (a sentence opening with a verb of instruction over {const:instruction_words} words), `tw-long-sentence` (another over {const:sentence_words}), `tw-code-indent` (a fenced block with lines indented by spaces), and with `--root`, `tw-missing-path` (a code span naming a relative path that is not under the root).
      #|- `ketchup`: `ketchup-what-happened` (the words before the line naming "action items", pictures, diagrams and code aside, over {const:what_happened_words}), `ketchup-item` (an action item's bullet over about {const:item_words} words), `ketchup-diagram-boxes` (a Mermaid flowchart of more than {const:diagram_boxes} boxes) and `ketchup-diagram-words` (a box of more than {const:label_words} words).
      #|
      #|```json
      #|{"file": "reply.md", "rules": ["unslop"], "findings": [{"rule": "unslop-13", "line": 3, "found": "—", "message": "no dashes: use a period or a comma"}], "unchecked": []}
      #|```
      #|
      #|`prose inventory --root <dir>` measures every agent-facing file under the root: each `AGENTS.md` and `CLAUDE.md` at any depth, and every file under `.cursor/rules`, `.cursor/skills`, `.claude/rules`, `.claude/skills` and `.agents/skills` (links followed), and each file a `--path` glob names, such as an architecture doc; `.git` and `node_modules` are never entered. It answers `{"root", "files": [{"path", "bytes"}], "total"}`. Save that answer before editing, then pass it as `--against <file>` after: `against` gives each file's `before`, `after` and `delta`, and the totals'.
      #|
      #|Both read only, and write nothing. They refuse `usage` without `--file` and `--rules`, or `--root`, `bad_input` for an `--against` that is no inventory, and `not_found` for a file or directory that is not there. Every rewrite, and which tells are deliberate, stay with the agent.
    ),
    args=[
      @help.Arg::positional("verb", help="What to do.", values=[
        ("lint", "Find the tells in a text."),
        ("inventory", "Measure the agent-facing files."),
      ]),
      @help.Arg::option("file", help="For `lint`: the text, `-` for stdin."),
      @help.Arg::option(
        "rules",
        help="For `lint`: a rule set to check; give it again for more.",
        repeatable=true,
        values=@prose.rule_sets.map(s => (s, "The \{s} skill's checks.")),
      ),
      @help.Arg::option(
        "root",
        help="For `lint`, the directory the text's paths are checked under; for `inventory`, the tree to measure.",
      ),
      @help.Arg::option(
        "against",
        help="For `inventory`: an earlier answer, saved, to compare with.",
      ),
      @help.Arg::option(
        "path",
        help="For `inventory`: a glob of more files to measure, relative to the root; give it again for more.",
        repeatable=true,
      ),
    ],
  )
}

///|
/// `text repeats`'s help.
fn text_help() -> @help.CommandHelp {
  @help.CommandHelp::new(
    "text",
    group=by_the_agent,
    text=(
      #|Finds the lines and sentences that instruction files say twice, across files and within one, and the files with nothing of their own: the fixed part of the principles that ask to say a thing once.
      #|
      #|It reads each file under `--root` (the current directory unless given) that a `--files` glob names: `*` and `?` within a segment, `**` across segments, `{a,b}` for either, and a glob with no `/` at any depth. `.git` and `node_modules` are never entered. Each line outside fenced code and front matter is split at `. ` into units; a unit is compared lowercase, its Markdown marks, list marker and end punctuation taken off and its blanks collapsed, and one under {const:min_repeat_chars} characters is left out.
      #|
      #|```json
      #|{"root": "/r", "files": ["AGENTS.md", "skills/a/SKILL.md"],
      #| "repeats": [{"text": "always run the gate before you land", "places": [{"file": "AGENTS.md", "line": 4}, {"file": "skills/a/SKILL.md", "line": 9}]}],
      #| "nothing_new": ["skills/a/SKILL.md"]}
      #|```
      #|
      #|`nothing_new` names each file whose every unit stands in another file too: a reference with no novel content. It reads only. It refuses `usage` without `--files` and `not_found` for a root that is not there. Which copy to keep, and whether a file goes, stay with the agent.
    ),
    args=[
      @help.Arg::positional("verb", help="What to do.", values=[
        ("repeats", "Find the repeated texts."),
      ]),
      @help.Arg::option(
        "files",
        help="A glob of the files to compare, relative to the root; give it again for more.",
        repeatable=true,
      ),
      @help.Arg::option(
        "root",
        help="The directory the globs are relative to; the current directory when not given.",
      ),
    ],
  )
}

///|
/// The request of `prose lint`, `prose inventory` or `text repeats`, or the
/// refusal naming what it lacks.
fn prose_request(
  command : Command,
  args : @argparse.Matches,
) -> Result[@core.Request, @core.Answer] {
  let list = fn(name : String) { FixedArray::from_array(values(args, name)) }
  match (command, value(args, "verb")) {
    (Prose, "lint") => {
      if value(args, "file") == "" || values(args, "rules").is_empty() {
        return Err(
          @core.Answer::usage(
            "`prose lint` takes `--file <file>` and `--rules <set>`",
          ),
        )
      }
      Ok(
        ProseLint(
          file=value(args, "file"),
          rules=list("rules"),
          root=if value(args, "root") == "" {
            ""
          } else {
            or_cwd(value(args, "root"))
          },
        ),
      )
    }
    (Prose, _) => {
      if value(args, "root") == "" {
        return Err(
          @core.Answer::usage("`prose inventory` takes `--root <dir>`"),
        )
      }
      Ok(
        ProseInventory(
          root=or_cwd(value(args, "root")),
          against=value(args, "against"),
          paths=list("path"),
        ),
      )
    }
    _ => {
      if values(args, "files").is_empty() {
        return Err(@core.Answer::usage("`text repeats` takes `--files <glob>`"))
      }
      Ok(TextRepeats(root=or_cwd(value(args, "root")), files=list("files")))
    }
  }
}
