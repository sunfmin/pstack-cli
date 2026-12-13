///|
/// The commit `rev` names in `repo`, in full; empty when it names none.
async fn commit_of(repo : String, rev : String) -> String raise Missing {
  git_out(repo, ["rev-parse", "--verify", "--quiet", "\{rev}^{commit}"])
}

///|
/// `verify coverage`, `sync-diff` and `scope`: reads the skill's
/// `SKILL.md` and its repository with git (local objects only, never a
/// fetch), asks the verify package, and writes the coverage record only
/// with `--write`.
async fn verify(ask : @verify.Ask) -> @core.Answer raise Missing {
  let skill_md = "\{ask.skill}/SKILL.md"
  let text = @fs.read_text(skill_md) catch {
    _ =>
      return @core.Answer::refuse(
        NotFound,
        "no `\{skill_md}`",
        "pass `--skill` the folder of the project's verify skill, the one holding its SKILL.md",
      )
  }
  let root = git_out(ask.skill, ["rev-parse", "--show-toplevel"])
  if root == "" {
    return @core.Answer::refuse(
      NotFound,
      "`\{ask.skill}` is in no git repository",
      "pass `--skill` a skill folder inside the repository it verifies",
    )
  }
  let real = @fs.realpath(ask.skill) catch { _ => ask.skill }
  let real_root = @fs.realpath(root) catch { _ => root }
  let skill_rel = if real.has_prefix(real_root + "/") {
    real[real_root.length() + 1:].to_owned()
  } else {
    ""
  }
  let old = @verify.read(text)
  match ask.verb {
    "coverage" => verify_coverage(ask, skill_md, text, root, old)
    "sync-diff" => verify_sync_diff(ask, root, skill_rel, old)
    _ => verify_scope(ask, root, skill_rel, old)
  }
}

///|
/// `verify coverage`: answers the record, or with `--record` or `--remove`
/// previews (and with `--write` makes) the edit, answering its undo.
async fn verify_coverage(
  ask : @verify.Ask,
  skill_md : String,
  text : String,
  root : String,
  old : @verify.Coverage?,
) -> @core.Answer raise Missing {
  if !ask.record && !ask.remove {
    return @core.Answer::report({
      "skill": js(ask.skill),
      "coverage": match old {
        Some(c) => js(c)
        None => Json::null()
      },
      "findings": if old is None {
        js([
          "no coverage record in `\{skill_md}`: record it with `verify coverage --record --files <path> --commit HEAD --write`",
        ])
      } else {
        Json::array([])
      },
    })
  }
  let after = if ask.remove {
    @verify.remove(text)
  } else {
    let sync = if ask.change.commit != "" {
      let sha = commit_of(root, ask.change.commit)
      if sha == "" {
        return @core.Answer::refuse(
          NotFound,
          "`\{root}` has no commit `\{ask.change.commit}`",
          "pass `--commit` a commit the repository holds, such as HEAD; this tool never fetches",
        )
      }
      sha
    } else {
      ""
    }
    match @verify.record(old, ask.change, sync) {
      Ok(c) => @verify.write(text, c)
      Err(why) =>
        return @core.Answer::refuse(
          Conflict,
          why,
          "record the check's outcome first: run it, then `--unblock` with the new `--commit`; nothing was written",
        )
    }
  }
  let changed = after != text
  if changed && ask.write {
    write_whole(skill_md, after) catch {
      e => return write_failed(skill_md, e)
    }
  }
  @core.Answer::report({
    "skill": js(ask.skill),
    "before": match old {
      Some(c) => js(c)
      None => Json::null()
    },
    "after": match @verify.read(after) {
      Some(c) => js(c)
      None => Json::null()
    },
    "changed": js(changed),
    "written": js(changed && ask.write),
    "undo": if changed {
      Json::array([js(@verify.undo(@core.binary, ask.skill, old))])
    } else {
      Json::null()
    },
  })
}

///|
/// `verify sync-diff`: the commits and the diff of the covered files from
/// the sync commit (or, with none recorded, the last commit that changed the
/// verification's files) to `--to`; with `--follow`, covered files git sees
/// renamed or copied, and covered function names found elsewhere.
async fn verify_sync_diff(
  ask : @verify.Ask,
  root : String,
  skill_rel : String,
  old : @verify.Coverage?,
) -> @core.Answer raise Missing {
  guard old is Some(cov) && cov.files.length() > 0 else {
    return @core.Answer::refuse(
      BadInput,
      "`\{ask.skill}` records no covered files",
      "record them first: `pstack-cli verify coverage --skill <dir> --record --files <path> --commit <sha> --write`",
    )
  }
  let to = commit_of(root, if ask.to == "" { "HEAD" } else { ask.to })
  if to == "" {
    return @core.Answer::refuse(
      NotFound,
      "`\{root}` has no commit `\{ask.to}`",
      "pass `--to` a commit the repository holds",
    )
  }
  let recorded = if cov.sync != "" { commit_of(root, cov.sync) } else { "" }
  let (sync, source) = if recorded != "" {
    (recorded, "recorded")
  } else {
    let owned = [skill_rel] + cov.verification
    let last = git_out(root, ["log", "-1", "--format=%H", to, "--"] + owned)
    (
      last,
      if cov.sync == "" {
        "the skill records no sync commit: the last commit that changed its verification files"
      } else {
        "the recorded sync commit \{cov.sync} is not in this repository: the last commit that changed its verification files"
      },
    )
  }
  if sync == "" {
    return @core.Answer::refuse(
      NotFound,
      "no sync commit: none recorded, and no commit changed `\{skill_rel}`",
      "record one: `pstack-cli verify coverage --skill <dir> --record --commit <sha> --write`",
    )
  }
  let log = git_out(
    root,
    ["log", "--format=%H%x09%s", "\{sync}..\{to}", "--"] + cov.files,
  )
  let (_, diff) = git(root, ["diff", sync, to, "--"] + cov.files)
  let out = {
    "skill": js(ask.skill),
    "sync": js(sync),
    "sync_source": js(source),
    "to": js(to),
    "files": js(cov.files),
    "commits": js(@verify.commits(log)),
    "diff": js(diff),
  }
  if ask.follow {
    let names = git_out(root, ["diff", "--name-status", "-M", "-C", sync, to])
    out["moved"] = js(@verify.moved(names, cov.files))
    let found = []
    for symbol in cov.symbols {
      let (_, grep) = git(root, ["grep", "-n", "-w", "-F", symbol, to, "--"])
      found.append(
        @verify.found_outside(
          symbol,
          grep,
          to,
          cov.files,
          [skill_rel] + cov.verification,
        ),
      )
    }
    out["found"] = js(found)
  }
  @core.Answer::report(Json::object(out))
}

///|
/// `verify scope`: each path `--diff` changes, inside the verification's
/// own files (the skill folder and the record's `verification` paths) or
/// outside them.
async fn verify_scope(
  ask : @verify.Ask,
  root : String,
  skill_rel : String,
  old : @verify.Coverage?,
) -> @core.Answer raise Missing {
  let (code, names) = git(root, ["diff", "--name-only", ask.diff, "--"])
  if code != 0 {
    return @core.Answer::refuse(
      NotFound,
      "`\{root}` cannot diff `\{ask.diff}`",
      "pass `--diff <base>..<head>` of commits the repository holds; this tool never fetches",
    )
  }
  let owned = [skill_rel] +
    (match old {
      Some(c) => c.verification
      None => []
    })
  let changed = names.split("\n").map(n => n.to_owned()).collect()
  let (inside, outside) = @verify.scope(changed, owned)
  @core.Answer::report({
    "skill": js(ask.skill),
    "diff": js(ask.diff),
    "owned": js(owned),
    "inside": js(inside),
    "outside": js(outside),
    "ok": js(outside.length() == 0),
  })
}
