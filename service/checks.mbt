///|
/// `harness detect`: which of each harness's transcript, settings and skill
/// paths exist for the workspace.
async fn harness_detect(workspace : String, home : String) -> @core.Answer {
  let rows : Array[Json] = []
  let present = []
  let each = @harness.Harness::all().map(h => {
    (
      h,
      h.transcripts(home, workspace).map(p => ("transcripts", p)) +
      [
        ("settings", h.settings(home)),
        ("project_skills", "\{workspace}/\{h.project_skills()}"),
        ("user_skills", "\{home}/\{h.user_skills()}"),
      ],
    )
  })
  // a path more harnesses than one keep (`~/.agents/`) names none of them
  let shared = fn(path : String) {
    each.iter().filter(e => e.1.iter().any(p => p.1 == path)).count() > 1
  }
  for e in each {
    let (h, paths) = e
    let found : Array[Json] = []
    let mut any = false
    for p in paths {
      let exists = @fs.exists(p.1)
      let shared = shared(p.1)
      any = any || (exists && !shared)
      found.push({
        "kind": js(p.0),
        "path": js(p.1),
        "exists": js(exists),
        "shared": js(shared),
      })
    }
    if any {
      present.push(h.name())
    }
    rows.push({
      "harness": js(h.name()),
      "present": js(any),
      "paths": Json::array(found),
    })
  }
  @core.Answer::report({
    "workspace": js(workspace),
    "home": js(home),
    "present": js(present),
    "harnesses": Json::array(rows),
  })
}

///|
/// `featuremap check`: a verify skill's `features/` directory, or a Benny
/// feature map file, against its shape.
async fn featuremap_check(path : String, shape : String) -> @core.Answer {
  let findings = if shape == "verify" {
    let readme = @fs.read_text("\{path}/README.md") catch {
      _ =>
        return @core.Answer::refuse(
          NotFound,
          "no feature map at `\{path}`: it holds no README.md",
          "pass the skill's `features` directory",
        )
    }
    let files = []
    for f in files_under(path, 0) {
      if f.0.has_suffix(".md") && f.0 != "README.md" {
        files.push((f.0, @fs.read_text("\{path}/\{f.0}") catch { _ => "" }))
      }
    }
    @skillcheck.verify_map(readme, files)
  } else {
    let text = @fs.read_text(path) catch {
      _ =>
        return @core.Answer::refuse(
          NotFound,
          "no feature map `\{path}`",
          "pass the path `control.feature_map_path` names",
        )
    }
    @skillcheck.benny_map(@skillcheck.base_name(path), text)
  }
  @core.Answer::report({
    "path": js(path),
    "shape": js(shape),
    "findings": js(findings),
    "ok": js(findings.length() == 0),
  })
}

///|
/// `evidence check`: the files at an evidence location against the globs it
/// must hold; with `--each`, every candidate directory in it, the empty
/// ones dropouts.
async fn evidence_check(
  dir : String,
  expect : FixedArray[String],
  each : String,
) -> @core.Answer {
  if !is_dir(dir) {
    return @core.Answer::refuse(
      NotFound,
      "no evidence location `\{dir}`",
      "capture the evidence again, at the location the skill names: a cleanup must leave it",
    )
  }
  let expect = expect.iter().collect()
  if each == "" {
    let files = files_under(dir, 16)
    let findings = @skillcheck.evidence(files, expect)
    return @core.Answer::report({
      "dir": js(dir),
      "files": Json::array(
        files.map(f => { "path": js(f.0), "size": js(f.1.to_double()) }),
      ),
      "findings": js(findings),
      "ok": js(findings.length() == 0),
    })
  }
  let rows : Array[Json] = []
  let dropouts = []
  let names = @fs.readdir(dir, include_hidden=false, sort=true) catch {
    _ => []
  }
  for name in names {
    let path = "\{dir}/\{name}"
    if !is_dir(path) || !@skillcheck.glob(each, name) {
      continue
    }
    let files = files_under(path, 16)
    let bytes = files.fold(init=0L, (a, f) => a + f.1)
    let findings = @skillcheck.evidence(files, expect)
    if bytes == 0L {
      dropouts.push(name)
    }
    rows.push({
      "candidate": js(name),
      "path": js(path),
      "files": js(files.length()),
      "bytes": js(bytes.to_double()),
      "findings": js(findings),
    })
  }
  @core.Answer::report({
    "dir": js(dir),
    "each": js(each),
    "candidates": Json::array(rows),
    "dropouts": js(dropouts),
    "ok": js(rows.length() > 0 && dropouts.length() == 0),
  })
}
