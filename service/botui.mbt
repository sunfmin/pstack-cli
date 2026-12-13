///|
/// The refusal of a webhook URL that is not the routine's.
fn bad_url(url : String, faults : Array[String]) -> @core.Answer {
  @core.Answer::refuse(
    BadInput,
    "`\{url}` is not a routine's webhook URL: \{faults.join("; ")}",
    "copy the URL again from the routine's panel (Cmd+Shift+I, Routines): it is `\{@botui.webhook_prefix}<id>` with no query string",
  )
}

///|
/// `botui config`: reads the sender key from the connector's credential
/// file and writes `{url, key}` into the UI's directory, private to the
/// user, only with `--write`. The key is never in the answer. A config
/// already there with other content is refused, never overwritten.
async fn botui_config(
  dir : String,
  url : String,
  key_file : String,
  write : Bool,
) -> @core.Answer {
  let faults = @botui.url_faults(url)
  if faults.length() > 0 {
    return bad_url(url, faults)
  }
  let is_dir = (@fs.kind(dir) catch { _ => Unknown }) is Directory
  if !is_dir {
    return @core.Answer::refuse(
      NotFound,
      "no UI directory `\{dir}`",
      "pass `--dir` the directory the UI's server runs from",
    )
  }
  let credential = @fs.read_text(key_file) catch {
    _ =>
      return @core.Answer::refuse(
        NotFound,
        "no credential file `\{key_file}`",
        "send the secret-request card and wait for the user to submit the key, then pass `--key-file` the connector's credential file",
      )
  }
  let key = match @botui.key_of(credential) {
    Ok(key) => key
    Err(why) =>
      return @core.Answer::refuse(
        BadInput,
        "`\{key_file}`: \{why}",
        "pass `--key-file` the connector's credential file once the user has submitted the key",
      )
  }
  let path = "\{dir}/\{@botui.config_file}"
  let text = @botui.config_text(url, key)
  let before = @fs.read_text(path) catch { _ => "" }
  let existed = @fs.exists(path)
  if existed && before != text {
    return @core.Answer::refuse(
      Conflict,
      "`\{path}` is already there with another URL or key: it is not overwritten",
      "remove it (`\{@botui.undo_config(path)}`) once the server no longer needs it, then run this again",
    )
  }
  let changed = !existed
  if changed && write {
    @fs.write_text(path, text, create_mode=CreateNew, permission=0o600) catch {
      e => return write_failed(path, e)
    }
  }
  @core.Answer::report({
    "config": js(path),
    "url": js(url),
    "fields": js(["url", "key"]),
    "mode": js("0600"),
    "written": js(changed && write),
    "changed": js(changed),
    "undo": if changed {
      Json::array([js(@botui.undo_config(path))])
    } else {
      Json::null()
    },
  })
}

///|
/// `botui wake`: the fields of the body a wake's `<webhook_event>` carries,
/// read from the file the agent saved it to.
async fn botui_wake(event : String) -> @core.Answer {
  let text = @fs.read_text(event) catch {
    _ =>
      return @core.Answer::refuse(
        NotFound,
        "no event file `\{event}`",
        "save the wake's `<webhook_event>` block to a file and pass `--event` its path",
      )
  }
  match @botui.wake(text) {
    Ok(w) => @core.Answer::report(w)
    Err(why) =>
      @core.Answer::refuse(
        BadInput,
        "`\{event}`: \{why}",
        "save the whole `<webhook_event>` block, whose `body` is the JSON object as a string",
      )
  }
}

///|
/// How the skill brings a node up, for an answer that has none online.
let tailnet_up : String = "start the node once: `sudo tailscale up --hostname=<short-name> --accept-dns=false --ssh=false`, and send the user the login URL it prints; never a second hostname on a node already online"

///|
/// `tailnet urls`: this node's two URLs for a page on `port`, read from
/// `tailscale status --json`; with `probe`, one `curl` GET of the 100.x
/// URL's `/`, the node's own address. Without tailscale on PATH it says so,
/// and without curl the probe is unchecked.
async fn tailnet_urls(port : Int32, probe : Bool) -> @core.Answer {
  if !on_path("tailscale") {
    return @core.Answer::report({
      "tailscale": js(false),
      "online": js(false),
      "urls": Json::array([]),
      "probe": Json::null(),
      "next": js(
        "`tailscale` is not on PATH: install it (`curl -fsSL https://tailscale.com/install.sh | sudo sh`), then \{tailnet_up}",
      ),
    })
  }
  let (code, out) = tool("tailscale", ["status", "--json"]) catch {
    Missing(_) => (127, "")
  }
  let parsed = (Some(@json.parse(out)) catch { _ => None }).map(@botui.node)
  guard parsed is Some(Ok(node)) else {
    return @core.Answer::refuse(
      BadInput,
      "`tailscale status --json` exited \{code} without the status it prints",
      "run `tailscale status` yourself to see why; if the daemon is not running, start it, then \{tailnet_up}",
    )
  }
  let urls = node.urls(port)
  let unchecked = []
  let probed = if probe && node.online() && node.ipv4 != "" {
    let target = "http://\{node.ipv4}:\{port}/"
    if on_path("curl") {
      let (_, said) = tool("curl", [
        "-sS", "-o", "/dev/null", "-w", "%{http_code}", "--max-time", "8", "--noproxy",
        "*", target,
      ]) catch {
        Missing(_) => (127, "")
      }
      let status = @botui.http_status(said)
      (
        {
          "url": js(target),
          "status": @core.optional_json(status),
          "ok": js(status == Some(200)),
        } : Json)
    } else {
      unchecked.push("`curl` is not on PATH: \{target} was not probed")
      Json::null()
    }
  } else {
    if probe {
      unchecked.push(
        "the node is not online with a 100.x address: nothing was probed",
      )
    }
    Json::null()
  }
  @core.Answer::report({
    "tailscale": js(true),
    "online": js(node.online()),
    "backend_state": js(node.backend_state),
    "host_name": js(node.host_name),
    "dns_name": js(node.dns_name),
    "ipv4": js(node.ipv4),
    "urls": Json::array(urls.map(js)),
    "probe": probed,
    "next": if node.online() {
      Json::null()
    } else {
      js(tailnet_up)
    },
    "unchecked": Json::array(unchecked.map(js)),
  })
}

///|
/// `botui slug`: the routine's folder slug, the secret's `connector`.
fn botui_slug(name : String) -> @core.Answer {
  let slug = @botui.slug(name)
  if slug == "" {
    return @core.Answer::refuse(
      BadInput,
      "the name `\{name}` has no ASCII letter or digit to make a slug of",
      "read the folder slug from the routine `update_state` created",
    )
  }
  @core.Answer::report({ "name": js(name), "slug": js(slug) })
}

///|
/// `botui check-url`: whether the pasted URL is the routine's webhook URL. A
/// wrong one is an answer, exit 0; nothing is fetched.
fn botui_check_url(url : String) -> @core.Answer {
  let faults = @botui.url_faults(url)
  @core.Answer::report({
    "url": js(url),
    "ok": js(faults.length() == 0),
    "id": @core.optional_json(@botui.webhook_id(url)),
    "faults": Json::array(faults.map(js)),
  })
}
