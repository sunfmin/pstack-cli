///|
/// The lockfiles `deps pin` reads at a root, each by its own grammar.
pub let lockfiles : Array[String] = [
  "package-lock.json", "npm-shrinkwrap.json", "pnpm-lock.yaml", "yarn.lock", "Cargo.lock",
  "uv.lock", "poetry.lock", "go.sum",
]

///|
/// Every version of `pkg` the lockfile `name` (its text `text`) pins,
/// in the order met, each once.
pub fn pinned(name : String, text : String, pkg : String) -> Array[String] {
  let out = []
  let add = fn(v : String) {
    let v = v.trim(chars=" \"',").to_owned()
    if v != "" && !out.contains(v) {
      out.push(v)
    }
  }
  match name {
    "package-lock.json" | "npm-shrinkwrap.json" => {
      let json = @json.parse(text) catch { _ => return out }
      if json is Object(o) {
        if o.get("packages") is Some(Object(ps)) {
          for k, v in ps {
            if (
                k == "node_modules/" + pkg ||
                k.has_suffix("/node_modules/" + pkg)
              ) &&
              v is Object(p) &&
              p.get("version") is Some(String(ver)) {
              add(ver)
            }
          }
        }
        if o.get("dependencies") is Some(Object(ds)) &&
          ds.get(pkg) is Some(Object(d)) &&
          d.get("version") is Some(String(ver)) {
          add(ver)
        }
      }
    }
    "pnpm-lock.yaml" =>
      for line in text.split("\n") {
        let t = line.trim(chars=" ").to_owned().trim(chars="'\"/").to_owned()
        for prefix in [pkg + "@", pkg + "/"] {
          if t.has_prefix(prefix) && t.has_suffix(":") {
            let rest = t[prefix.length():t.length() - 1]
              .to_owned()
              .trim(chars="'\"")
              .to_owned()
            let v = match rest.find("(") {
              Some(i) => rest[:i].to_owned()
              None => rest
            }
            if v != "" && v[0] >= '0' && v[0] <= '9' {
              add(v)
            }
          }
        }
      }
    "yarn.lock" => {
      let lines = text.split("\n").map(s => s.to_owned()).collect()
      for i, line in lines {
        if line.has_prefix(" ") || !line.has_suffix(":") {
          continue
        }
        let heads = line[:line.length() - 1]
          .split(",")
          .map(h => h.to_owned().trim(chars=" \"").to_owned())
        if heads.any(h => h.has_prefix(pkg + "@")) {
          for l in lines[i + 1:] {
            let t = l.trim(chars=" ").to_owned()
            if !l.has_prefix(" ") {
              break
            }
            if t.has_prefix("version ") || t.has_prefix("version:") {
              add(t[8:].to_owned())
              break
            }
          }
        }
      }
    }
    "Cargo.lock" | "uv.lock" | "poetry.lock" => {
      let lines = text.split("\n").map(s => s.to_owned()).collect()
      for i, line in lines {
        if line.trim(chars=" ") == "name = \"\{pkg}\"" {
          for l in lines[i + 1:] {
            let t = l.trim(chars=" ").to_owned()
            if t.has_prefix("[") || t == "" {
              break
            }
            if t.has_prefix("version = ") {
              add(t[10:].to_owned())
              break
            }
          }
        }
      }
    }
    _ =>
      // go.sum: `<module> <version>[/go.mod] h1:…`
      for line in text.split("\n") {
        let ws = line.split(" ").map(s => s.to_owned()).collect()
        if ws.length() >= 2 && ws[0] == pkg {
          add(
            if ws[1].has_suffix("/go.mod") {
              ws[1][:ws[1].length() - 7].to_owned()
            } else {
              ws[1]
            },
          )
        }
      }
  }
  out
}

///|
/// Whether a patch file's name says it patches `pkg`: patch-package's
/// `<name>+<version>.patch` (a scope's `/` as `+`), Yarn's
/// `<name>-npm-<version>-….patch`, or `<name>@<version>.patch`.
pub fn patches_package(file : String, pkg : String) -> Bool {
  let name = match file.rev_find("/") {
    Some(i) => file[i + 1:].to_owned()
    None => file
  }
  let flat = pkg.replace_all(old="/", new="+")
  let yarn = pkg.replace_all(old="/", new="-")
  name.has_prefix(flat + "+") ||
  name.has_prefix(yarn + "-npm-") ||
  name.has_prefix(pkg.replace_all(old="/", new="__") + "@") ||
  name.has_prefix(pkg + "@")
}

///|
/// The patches a manifest's text declares for `pkg`: pnpm's
/// `patchedDependencies` and Yarn's `patch:` resolutions in a
/// `package.json`, a `pnpm-lock.yaml`'s `patchedDependencies`, and a
/// `Cargo.toml`'s `[patch.*]` sections; each as the line that says it.
pub fn declared_patches(
  name : String,
  text : String,
  pkg : String,
) -> Array[String] {
  let out = []
  let mut in_patch = false
  for line in text.split("\n") {
    let t = line.trim(chars=" ").to_owned()
    if name == "Cargo.toml" {
      if t.has_prefix("[") {
        in_patch = t.has_prefix("[patch")
        continue
      }
      if in_patch && (t.has_prefix(pkg + " ") || t.has_prefix(pkg + "=")) {
        out.push(t)
      }
      continue
    }
    if name == "pnpm-lock.yaml" {
      if !line.has_prefix(" ") && t != "" {
        in_patch = t == "patchedDependencies:"
        continue
      }
      if in_patch && t.trim(chars="'\"").has_prefix(pkg + "@") {
        out.push(t)
      }
      continue
    }
    // package.json
    let key = t.trim(chars="\"")
    if (key.has_prefix(pkg + "@") && t.contains(".patch")) ||
      t.contains("patch:" + pkg + "@") ||
      t.contains("patch:" + pkg + "%40") {
      out.push(t.trim(chars=",").to_owned())
    }
  }
  out
}
