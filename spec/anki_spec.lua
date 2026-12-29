local json = require("dkjson")
local anki = require("anki")

describe("anki client", function()
  local real_post = anki._post
  local real_sleep = anki.SLEEP
  after_each(function()
    anki._post = real_post
    anki.SLEEP = real_sleep
  end)

  it("posts action/version/params and returns result", function()
    local sent
    anki._post = function(body)
      sent = json.decode(body)
      return json.encode({ result = { "Default" }, error = json.null })
    end
    local res = anki.request("deckNames")
    assert.same({ "Default" }, res)
    assert.equal("deckNames", sent.action)
    assert.equal(6, sent.version)
  end)

  it("raises on AnkiConnect API error without retrying", function()
    local calls = 0
    anki._post = function()
      calls = calls + 1
      return json.encode({ result = json.null, error = "deck was not found" })
    end
    assert.error_matches(function() anki.request("x") end, "deck was not found")
    assert.equal(1, calls)
  end)

  it("retries connection failures then raises friendly error", function()
    local sleeps = {}
    anki.SLEEP = function(d) sleeps[#sleeps + 1] = d end
    local calls = 0
    anki._post = function()
      calls = calls + 1
      return nil, "connection refused", true
    end
    assert.error_matches(function() anki.request("x") end, "Is Anki running")
    assert.equal(3, calls)
    assert.same({ 0.5, 1.0 }, sleeps)
  end)

  it("does not retry timeouts and hints at modal dialogs", function()
    local calls = 0
    anki._post = function()
      calls = calls + 1
      return nil, "timeout", false
    end
    assert.error_matches(function() anki.request("x") end, "modal dialog")
    assert.equal(1, calls)
  end)

  it("encodes empty params as a JSON object", function()
    local sent_raw
    anki._post = function(body)
      sent_raw = body
      return json.encode({ result = true, error = json.null })
    end
    anki.request("sync")
    assert.truthy(sent_raw:find('"params":{}', 1, true))
  end)

  it("does not retry HTTP-level errors", function()
    local calls = 0
    anki._post = function()
      calls = calls + 1
      return nil, "AnkiConnect HTTP error 500", false
    end
    assert.error_matches(function() anki.request("x") end, "HTTP error 500")
    assert.equal(1, calls)
  end)

  it("maps top-level null result to nil and exposes NULL sentinel", function()
    anki._post = function()
      return json.encode({ result = json.null, error = json.null })
    end
    assert.is_nil(anki.request("sync"))
    assert.equal(json.null, anki.NULL)
  end)
end)
