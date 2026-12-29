local anki = require("anki")
local mcp = require("rocksmcp")

local calls

local function stub(map)
  calls = {}
  anki.request = function(action, params)
    calls[#calls + 1] = { action = action, params = params }
    local r = map[action]
    if r == nil then error("unstubbed action: " .. action, 0) end
    if type(r) == "function" then return r(params) end
    return r
  end
end

local function handler(mod, tool)
  local server = mcp.server({ name = "t", version = "0" })
  require(mod).register(server)
  return server.registry.tools[tool].handler
end

describe("models tool", function()
  it("lists models", function()
    stub({ modelNames = { "Basic", "Cloze" } })
    assert.same({ "Basic", "Cloze" }, handler("tools.models", "models")({ action = "list" }).models)
  end)

  it("gets fields", function()
    stub({ modelFieldNames = { "Front", "Back" } })
    local res = handler("tools.models", "models")({ action = "get_fields", model = "Basic" })
    assert.same({ "Front", "Back" }, res.fields)
    assert.equal("Basic", calls[1].params.modelName)
  end)

  it("creates a model", function()
    stub({ createModel = { id = 1 } })
    handler("tools.models", "models")({
      action = "create", model = "MyModel",
      fields = { "A", "B" },
      templates = { { Name = "Card 1", Front = "{{A}}", Back = "{{B}}" } },
      is_cloze = false,
    })
    local p = calls[1].params
    assert.equal("MyModel", p.modelName)
    assert.same({ "A", "B" }, p.inOrderFields)
    assert.equal("{{A}}", p.cardTemplates[1].Front)
  end)
end)

describe("media tool", function()
  it("stores a file from base64", function()
    stub({ storeMediaFile = "img.png" })
    local res = handler("tools.media", "media")({
      action = "store", filename = "img.png", data = "aGk=",
    })
    assert.equal("img.png", res.stored)
    assert.equal("aGk=", calls[1].params.data)
  end)

  it("requires exactly one source for store", function()
    stub({})
    assert.error_matches(function()
      handler("tools.media", "media")({ action = "store", filename = "x.png" })
    end, "exactly one of")
  end)

  it("errors when retrieving a missing file", function()
    stub({ retrieveMediaFile = false })
    assert.error_matches(function()
      handler("tools.media", "media")({ action = "retrieve", filename = "nope.png" })
    end, "not found")
  end)

  it("refuses to return oversized media inline", function()
    stub({ retrieveMediaFile = string.rep("A", 600 * 1024) })
    assert.error_matches(function()
      handler("tools.media", "media")({ action = "retrieve", filename = "big.mp3" })
    end, "too large")
  end)
end)

describe("anki admin tool", function()
  it("reports health", function()
    stub({ version = 6 })
    local res = handler("tools.admin", "anki")({ action = "health" })
    assert.is_true(res.ok)
    assert.equal(6, res.anki_connect_version)
  end)

  it("syncs", function()
    stub({ sync = anki.NULL })
    assert.is_true(handler("tools.admin", "anki")({ action = "sync" }).synced)
  end)

  it("compacts review history", function()
    stub({
      getReviewsOfCards = {
        ["77"] = {
          { id = 1700000000000, ease = 3, ivl = 10 },
          { id = 1700100000000, ease = 2, ivl = 5 },
        },
      },
    })
    local res = handler("tools.admin", "anki")({ action = "review_history", card_ids = { 77 } })
    assert.equal(2, res.cards["77"].count)
    assert.equal(2, res.cards["77"].last.ease)
  end)

  it("raises when export fails", function()
    stub({ exportPackage = false })
    assert.error_matches(function()
      handler("tools.admin", "anki")({ action = "export_apkg", deck = "D", path = "/tmp/x.apkg" })
    end, "export failed")
  end)

  it("sorts review history before picking the last review", function()
    stub({
      getReviewsOfCards = {
        ["77"] = {
          { id = 1700100000000, ease = 2, ivl = 5 },  -- newer, listed first
          { id = 1700000000000, ease = 3, ivl = 10 }, -- older
        },
      },
    })
    local res = handler("tools.admin", "anki")({ action = "review_history", card_ids = { 77 } })
    assert.equal(2, res.cards["77"].last.ease)
  end)
end)
