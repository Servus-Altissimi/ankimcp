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

local function handler()
  local server = mcp.server({ name = "t", version = "0" })
  require("tools.cards").register(server)
  return server.registry.tools.cards.handler
end

local function fake_card(id)
  return {
    cardId = id, note = id * 10, deckName = "D", queue = 2,
    due = 123, interval = 30, factor = 2500,
    question = "<b>Q?</b>",
  }
end

describe("cards tool", function()
  it("finds cards with pagination and compact info", function()
    stub({
      findCards = { 1, 2, 3 },
      cardsInfo = function(params)
        local out = {}
        for i, id in ipairs(params.cards) do out[i] = fake_card(id) end
        return out
      end,
    })
    local res = handler()({ action = "find", query = "is:due", limit = 2 })
    assert.equal(3, res.total)
    assert.equal(2, res.returned)
    assert.equal("review", res.items[1].state)
    assert.equal("Q?", res.items[1].question)
  end)

  it("moves cards", function()
    stub({ changeDeck = true })
    local res = handler()({ action = "move", card_ids = { 1, 2 }, deck = "Target" })
    assert.equal(2, res.moved)
    assert.equal("Target", calls[1].params.deck)
  end)

  it("duplicates notes into a target deck", function()
    stub({
      notesInfo = {
        {
          noteId = 5, modelName = "Basic", tags = { "t" },
          fields = { Front = { value = "F", order = 0 }, Back = { value = "B", order = 1 } },
        },
      },
      addNotes = { 99 },
    })
    local res = handler()({ action = "duplicate", note_ids = { 5 }, deck = "Copy" })
    assert.same({ 99 }, res.new_note_ids)
    local sent = calls[2].params.notes[1]
    assert.equal("Copy", sent.deckName)
    assert.equal("F", sent.fields.Front)
    assert.is_true(sent.options.allowDuplicate)
  end)

  it("clamps negative limit and offset in find", function()
    stub({
      findCards = { 1, 2, 3 },
      cardsInfo = function(params)
        local out = {}
        for i, id in ipairs(params.cards) do out[i] = fake_card(id) end
        return out
      end,
    })
    local res = handler()({ action = "find", query = "is:due", limit = -2, offset = -5 })
    assert.equal(1, res.limit)
    assert.equal(0, res.offset)
    assert.equal(1, res.returned)
  end)

  it("reports failed duplicates instead of leaking nulls", function()
    stub({
      notesInfo = {
        { noteId = 5, modelName = "Basic", tags = {},
          fields = { Front = { value = "F", order = 0 } } },
        { noteId = 6, modelName = "Basic", tags = {},
          fields = { Front = { value = "G", order = 0 } } },
      },
      addNotes = function() return { 99, require("anki").NULL } end,
    })
    local res = handler()({ action = "duplicate", note_ids = { 5, 6 }, deck = "Copy" })
    assert.equal(1, res.duplicated)
    assert.equal(1, res.failed)
    assert.same({ 99 }, res.new_note_ids)
  end)

  it("suspends and unsuspends", function()
    stub({ suspend = true, unsuspend = true })
    assert.is_true(handler()({ action = "suspend", card_ids = { 1 } }).done)
    assert.is_true(handler()({ action = "unsuspend", card_ids = { 1 } }).done)
  end)

  it("sets due dates with day spec strings", function()
    stub({ setDueDate = true })
    handler()({ action = "set_due", card_ids = { 1 }, days = "3-7" })
    assert.equal("3-7", calls[1].params.days)
  end)

  it("forgets cards", function()
    stub({ forgetCards = true })
    assert.equal(1, handler()({ action = "forget", card_ids = { 1 } }).forgotten)
  end)

  it("gets card info chunked", function()
    local ids = {}
    for i = 1, 150 do ids[i] = i end
    stub({
      cardsInfo = function(params)
        local out = {}
        for i, id in ipairs(params.cards) do out[i] = fake_card(id) end
        return out
      end,
    })
    local res = handler()({ action = "info", card_ids = ids })
    assert.equal(150, res.count)
    assert.equal(2, #calls)
  end)
end)
