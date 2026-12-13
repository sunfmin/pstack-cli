///|
test "slug kebab-cases a routine name" {
  assert_eq(@botui.slug("Kitchen Lights"), "kitchen-lights")
  assert_eq(@botui.slug("  Deploy  Bot!! v2 "), "deploy-bot-v2")
  assert_eq(@botui.slug("myRoutineName"), "my-routine-name")
  assert_eq(@botui.slug("HTTP server"), "http-server")
  assert_eq(@botui.slug("a_b.c--d"), "a-b-c-d")
  assert_eq(@botui.slug("日報"), "")
}

///|
test "url_faults takes only the routine's webhook URL" {
  let good = "https://api2.cursor.sh/automations/webhook/abc_DEF-123"
  assert_eq(@botui.url_faults(good), [])
  assert_eq(@botui.webhook_id(good), Some("abc_DEF-123"))
  assert_eq(@botui.url_faults(good + "?x=1").length(), 1)
  assert_eq(@botui.url_faults(good + "#f").length(), 1)
  assert_eq(@botui.webhook_id(good + "?x=1"), None)
  assert_eq(
    @botui.url_faults("http://api2.cursor.sh/automations/webhook/abc").length(),
    1,
  )
  assert_eq(@botui.url_faults(@botui.webhook_prefix).length(), 1)
  assert_eq(@botui.url_faults(good + "/more").length(), 1)
}

///|
test "key_of reads a JSON key or one bare line, never quoting the file" {
  assert_eq(@botui.key_of("{\"key\": \"s3cret\"}\n"), Ok("s3cret"))
  assert_eq(@botui.key_of("s3cret\n"), Ok("s3cret"))
  for bad in ["", "{\"key\": \"\"}", "{\"other\": 1}", "two words", "{nope"] {
    guard @botui.key_of(bad) is Err(why) else { fail(bad) }
    assert_false(why.contains("s3cret"))
  }
}

///|
test "wake parses the body of a webhook_event block as the fields" {
  let text =
    #|[routine] kitchen
    #|<webhook_event>
    #|{"headers": {"content-type": "application/json"}, "body_digest": "ab12", "body": "{\"action\":\"on\",\"room\":\"kitchen\"}", "timestamp_ms": 1765600000000}
    #|</webhook_event>
  guard @botui.wake(text) is Ok(w) else { fail("no wake") }
  guard w is Object(w) else { fail("not an object") }
  w.remove("trust")
  assert_eq(Json::object(w), {
    "fields": { "action": "on", "room": "kitchen" },
    "body_digest": "ab12",
    "timestamp_ms": Json::number(1765600000000),
    "headers": { "content-type": "application/json" },
  })
  assert_true(@botui.wake("{\"body\": \"[1]\"}") is Err(_))
  assert_true(@botui.wake("{\"body\": {}}") is Err(_))
  assert_true(@botui.wake("<webhook_event>{}") is Err(_))
  assert_true(@botui.wake("{\"body\": \"{}\"}") is Ok(_))
}

///|
test "node reads tailscale status --json and answers both URLs" {
  let status : Json = {
    "BackendState": "Running",
    "Self": {
      "HostName": "studio",
      "DNSName": "studio.tail1234.ts.net.",
      "TailscaleIPs": ["fd7a:115c::1", "100.101.102.103"],
    },
  }
  guard @botui.node(status) is Ok(n) else { fail("no node") }
  assert_true(n.online())
  assert_eq(n.urls(8080), [
    "http://studio.tail1234.ts.net:8080", "http://100.101.102.103:8080",
  ])
  guard @botui.node({ "BackendState": "NeedsLogin" }) is Ok(off) else {
    fail("no node")
  }
  assert_false(off.online())
  assert_eq(off.urls(1), [])
  assert_true(@botui.node({ "Self": {} }) is Err(_))
}

///|
test "http_status reads curl's code, 000 as none" {
  assert_eq(@botui.http_status("200"), Some(200))
  assert_eq(@botui.http_status("000"), None)
  assert_eq(@botui.http_status("oops"), None)
  assert_true(@botui.valid_port(65535))
  assert_false(@botui.valid_port(0))
}
