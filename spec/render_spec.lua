local render = require("render")

describe("render", function()
  it("removes style and script blocks entirely", function()
    assert.equal("Front text", render.strip_html("<style>.card { color: red; }</style>Front text"))
    assert.equal("x", render.strip_html("<script>alert(1)</script>x"))
  end)

  it("strips html and decodes entities", function()
    assert.equal("bold\nline", render.strip_html("<b>bold</b><br>line"))
    assert.equal('a < b & "c"', render.strip_html('a &lt; b &amp; &quot;c&quot;'))
  end)

  it("converts div boundaries to newlines", function()
    assert.equal("one\ntwo", render.strip_html("<div>one</div><div>two</div>"))
  end)

  it("truncates long strings with a marker", function()
    assert.equal("abcde…[+3 chars]", render.truncate("abcdefgh", 5))
    assert.equal("short", render.truncate("short", 10))
    assert.equal("nocap", render.truncate("nocap", 0))
  end)

  it("truncates by codepoints, not bytes", function()
    assert.equal("日本語…[+5 chars]", render.truncate("日本語のテキスト", 3))
    assert.equal("日本語", render.truncate("日本語", 5))
  end)

  it("compacts note fields", function()
    local fields = {
      Front = { value = "<b>Hi</b>", order = 0 },
      Back = { value = "World", order = 1 },
    }
    assert.same({ Front = "Hi", Back = "World" }, render.fields_compact(fields, {}))
    assert.same({ Front = "Hi" }, render.fields_compact(fields, { fields = { "Front" } }))
    assert.same(
      { Front = "<b>Hi</b>", Back = "World" },
      render.fields_compact(fields, { html = true })
    )
  end)

  it("builds page envelopes", function()
    local p = render.page({ "a" }, 10, 50, 0)
    assert.equal(10, p.total)
    assert.equal(1, p.returned)
    assert.equal(50, p.limit)
    assert.equal(0, p.offset)
  end)

  it("extracts first field by order", function()
    local fields = {
      Back = { value = "B", order = 1 },
      Front = { value = "F", order = 0 },
    }
    assert.equal("F", render.first_field(fields))
  end)
end)
