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

local function server_with(mod)
  local server = mcp.server({ name = "t", version = "0" })
  require(mod).register(server)
  return server
end

describe("decks tool", function()
  it("lists decks with counts sorted by name", function()
    stub({
      deckNames = { "B", "A" },
      getDeckStats = {
        ["1"] = { name = "B", total_in_deck = 5, new_count = 1, learn_count = 0, review_count = 2 },
        ["2"] = { name = "A", total_in_deck = 9, new_count = 0, learn_count = 1, review_count = 3 },
      },
      multi = { { 1, 2, 3, 4, 5 }, { 1, 2, 3, 4, 5, 6, 7, 8, 9 } },
    })
    local res = server_with("tools.decks").registry.tools.decks.handler({ action = "list" })
    assert.equal("A", res.decks[1].name)
    assert.equal(9, res.decks[1].total)
  end)

  it("creates a deck", function()
    stub({ createDeck = 42 })
    local res = server_with("tools.decks").registry.tools.decks.handler({ action = "create", name = "New" })
    assert.equal(42, res.id)
  end)

  it("emulates rename via create+changeDeck+delete", function()
    stub({
      findCards = { 7, 8 },
      createDeck = 42,
      changeDeck = true,
      deleteDecks = true,
    })
    local res = server_with("tools.decks").registry.tools.decks.handler({
      action = "rename", name = "Old", new_name = "New",
    })
    assert.equal(2, res.cards_moved)
    assert.equal("findCards", calls[1].action)
    assert.equal("createDeck", calls[2].action)
    assert.equal("changeDeck", calls[3].action)
    assert.equal("New", calls[3].params.deck)
    assert.equal("deleteDecks", calls[4].action)
  end)

  it("refuses to rename a deck into itself", function()
    stub({})
    local rename = server_with("tools.decks").registry.tools.decks.handler
    assert.error_matches(function()
      rename({ action = "rename", name = "Spanish", new_name = "spanish::Verbs" })
    end, "own subdeck")
    assert.equal(0, #calls)
  end)

  it("renames to a longer name", function()
    stub({ findCards = { 1 }, createDeck = 1, changeDeck = true, deleteDecks = true })
    local res = server_with("tools.decks").registry.tools.decks.handler({
      action = "rename", name = "Spanish", new_name = "Spanish 2",
    })
    assert.equal(1, res.cards_moved)
  end)

  it("deletes a deck and reports card count", function()
    stub({ findCards = { 1, 2, 3 }, deleteDecks = true })
    local res = server_with("tools.decks").registry.tools.decks.handler({ action = "delete", name = "X" })
    assert.equal(3, res.cards_deleted)
    assert.is_true(calls[2].params.cardsToo)
  end)

  it("rejects unknown actions", function()
    stub({})
    assert.error_matches(function()
      server_with("tools.decks").registry.tools.decks.handler({ action = "explode" })
    end, "unknown action")
  end)

  it("escapes quotes in deck names for queries", function()
    stub({
      findCards = function(params)
        assert.equal('deck:"my \\"deck\\""', params.query)
        return {}
      end,
      deleteDecks = true,
    })
    server_with("tools.decks").registry.tools.decks.handler({ action = "delete", name = 'my "deck"' })
  end)

  it("lists decks even when stats are missing", function()
    stub({
      deckNames = { "Empty", "Full" },
      getDeckStats = {
        ["9"] = { name = "Full", total_in_deck = 4, new_count = 1, learn_count = 0, review_count = 1 },
      },
      multi = { {}, { 1, 2, 3, 4 } },
    })
    local res = server_with("tools.decks").registry.tools.decks.handler({ action = "list" })
    assert.equal(2, #res.decks)
    assert.equal("Empty", res.decks[1].name)
    assert.equal(0, res.decks[1].total)
  end)
end)

describe("tags tool", function()
  it("lists tags", function()
    stub({ getTags = { "a", "b" } })
    local res = server_with("tools.tags").registry.tools.tags.handler({ action = "list" })
    assert.same({ "a", "b" }, res.tags)
  end)

  it("adds space-joined tags to notes", function()
    stub({ addTags = true })
    server_with("tools.tags").registry.tools.tags.handler({
      action = "add", note_ids = { 1, 2 }, tags = { "x", "y" },
    })
    assert.equal("x y", calls[1].params.tags)
    assert.same({ 1, 2 }, calls[1].params.notes)
  end)

  it("replaces tag sets per note via updateNoteTags", function()
    stub({ updateNoteTags = true })
    server_with("tools.tags").registry.tools.tags.handler({
      action = "replace", note_ids = { 1, 2 }, tags = { "only" },
    })
    assert.equal(2, #calls)
    assert.equal(1, calls[1].params.note)
    assert.same({ "only" }, calls[1].params.tags)
  end)

  it("renames a tag collection-wide", function()
    stub({ replaceTagsInAllNotes = true })
    server_with("tools.tags").registry.tools.tags.handler({
      action = "rename", tag = "old", new_tag = "new",
    })
    assert.equal("old", calls[1].params.tag_to_replace)
    assert.equal("new", calls[1].params.replace_with_tag)
  end)

  it("isolates per-note failures in replace", function()
    stub({
      updateNoteTags = function(params)
        if params.note == 1 then error("AnkiConnect: note was not found: 1", 0) end
        return true
      end,
    })
    local res = server_with("tools.tags").registry.tools.tags.handler({
      action = "replace", note_ids = { 1, 2 }, tags = { "only" },
    })
    assert.equal(1, res.replaced)
    assert.equal(1, res.failed)
    assert.is_false(res.results[1].ok)
    assert.is_true(res.results[2].ok)
  end)
end)
