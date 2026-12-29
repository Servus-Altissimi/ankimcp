local json = require("dkjson")
local anki = require("anki")

local function rpc(engine, line)
  local outs = engine:feed(line)
  return outs[1] and json.decode(outs[1], 1, json.null)
end

describe("full server", function()
  local anki_mod = require("anki")
  local real_request = anki_mod.request
  after_each(function() anki_mod.request = real_request end)

  it("registers all 11 tools and answers a tools/call end to end", function()
    local engine = require("main"):engine()
    local init = rpc(engine,
      '{"jsonrpc":"2.0","id":0,"method":"initialize","params":{"protocolVersion":"2025-06-18","capabilities":{},"clientInfo":{"name":"t","version":"0"}}}')
    assert.equal("ankimcp", init.result.serverInfo.name)
    assert.is_table(init.result.capabilities.tools)
    rpc(engine, '{"jsonrpc":"2.0","method":"notifications/initialized"}')

    local r = rpc(engine, '{"jsonrpc":"2.0","id":1,"method":"tools/list"}')
    local names = {}
    for _, t in ipairs(r.result.tools) do names[t.name] = true end
    for _, expected in ipairs({
      "add_notes", "find_notes", "get_notes", "update_notes", "delete_notes",
      "decks", "cards", "tags", "models", "media", "anki",
    }) do
      assert.is_true(names[expected], "missing tool: " .. expected)
    end
    assert.equal(11, #r.result.tools)

    anki.request = function(action)
      assert.equal("version", action)
      return 6
    end
    local call = rpc(engine,
      '{"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"anki","arguments":{"action":"health"}}}')
    local payload = json.decode(call.result.content[1].text)
    assert.is_true(payload.ok)

    anki.request = function() error("Cannot reach AnkiConnect", 0) end
    local failed = rpc(engine,
      '{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"anki","arguments":{"action":"health"}}}')
    assert.is_true(failed.result.isError)
    assert.equal("Cannot reach AnkiConnect", failed.result.content[1].text)
  end)
end)
