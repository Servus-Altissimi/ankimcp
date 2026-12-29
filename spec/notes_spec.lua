local anki = require("anki")
local notes = require("tools.notes")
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

local function server_with_tools()
  local server = mcp.server({ name = "t", version = "0" })
  notes.register(server)
  return server
end

-- builds fake notesInfo responses: one Basic note per id
function util_map_ids(ids)
  local out = {}
  for i, id in ipairs(ids) do
    out[i] = {
      noteId = id,
      modelName = "Basic",
      tags = { "t" },
      cards = { id * 10 },
      fields = {
        Front = { value = "<b>Hi</b>", order = 0 },
        Back = { value = "World", order = 1 },
      },
    }
  end
  return out
end

describe("add_notes", function()
  it("bulk-adds valid notes via canAdd pre-check + addNotes", function()
    stub({
      canAddNotesWithErrorDetail = { { canAdd = true }, { canAdd = true } },
      addNotes = { 111, 222 },
    })
    local server = server_with_tools()
    local res = server.registry.tools.add_notes.handler({
      notes = {
        { deck = "D", fields = { Front = "a", Back = "b" } },
        { deck = "D", model = "Cloze", fields = { Text = "{{c1::x}}" }, tags = { "t1" } },
      },
    })
    assert.equal(2, res.added)
    assert.equal(0, res.failed)
    assert.same({ ok = true, id = 111 }, res.results[1])
    -- payload shape sent to AnkiConnect
    local sent = calls[2].params.notes
    assert.equal("Basic", sent[1].modelName)
    assert.equal("Cloze", sent[2].modelName)
    assert.equal("D", sent[1].deckName)
    assert.is_false(sent[1].options.allowDuplicate)
  end)

  it("reports per-note failures without losing the batch", function()
    stub({
      canAddNotesWithErrorDetail = {
        { canAdd = true },
        { canAdd = false, error = "duplicate" },
        { canAdd = true },
      },
      addNotes = { 111, 333 },
    })
    local res = server_with_tools().registry.tools.add_notes.handler({
      notes = {
        { deck = "D", fields = { Front = "a" } },
        { deck = "D", fields = { Front = "a" } },
        { deck = "D", fields = { Front = "c" } },
      },
    })
    assert.equal(2, res.added)
    assert.equal(1, res.failed)
    assert.is_false(res.results[2].ok)
    assert.equal("duplicate", res.results[2].error)
    assert.same({ ok = true, id = 333 }, res.results[3])
  end)

  it("maps null ids from addNotes to per-note errors", function()
    stub({
      canAddNotesWithErrorDetail = { { canAdd = true } },
      addNotes = { anki.NULL },
    })
    local res = server_with_tools().registry.tools.add_notes.handler({
      notes = { { deck = "D", fields = { Front = "a" } } },
    })
    assert.equal(0, res.added)
    assert.is_false(res.results[1].ok)
  end)

  it("rejects empty input", function()
    stub({})
    assert.error_matches(function()
      server_with_tools().registry.tools.add_notes.handler({ notes = {} })
    end, "non%-empty")
  end)

  it("passes allow_duplicates through", function()
    stub({
      canAddNotesWithErrorDetail = { { canAdd = true } },
      addNotes = { 1 },
    })
    server_with_tools().registry.tools.add_notes.handler({
      notes = { { deck = "D", fields = { Front = "a" } } },
      allow_duplicates = true,
    })
    assert.is_true(calls[1].params.notes[1].options.allowDuplicate)
  end)

  it("gap-fills results when AnkiConnect returns short arrays", function()
    stub({
      canAddNotesWithErrorDetail = { { canAdd = true } }, -- short: 1 entry for 2 notes
      addNotes = { 111 },
    })
    local res = server_with_tools().registry.tools.add_notes.handler({
      notes = {
        { deck = "D", fields = { Front = "a" } },
        { deck = "D", fields = { Front = "b" } },
      },
    })
    assert.equal(1, res.added)
    assert.equal(1, res.failed)
    assert.is_false(res.results[2].ok)
    assert.matches("no response", res.results[2].error)
  end)

  it("rejects non-array tags with a clear message", function()
    stub({})
    assert.error_matches(function()
      server_with_tools().registry.tools.add_notes.handler({
        notes = { { deck = "D", fields = { Front = "a" }, tags = "oops" } },
      })
    end, "tags must be an array")
  end)
end)

describe("find_notes", function()
  it("paginates and previews", function()
    local ids = {}
    for i = 1, 120 do ids[i] = 1000 + i end
    stub({
      findNotes = ids,
      notesInfo = function(params)
        return util_map_ids(params.notes)
      end,
    })
    local res = server_with_tools().registry.tools.find_notes.handler({ query = "deck:D" })
    assert.equal(120, res.total)
    assert.equal(50, res.returned)
    assert.equal(1001, res.items[1].id)
    assert.equal("Hi", res.items[1].fields.Front)
  end)

  it("honors limit and offset", function()
    stub({
      findNotes = { 1, 2, 3, 4, 5 },
      notesInfo = function(params) return util_map_ids(params.notes) end,
    })
    local res = server_with_tools().registry.tools.find_notes.handler({
      query = "deck:D", limit = 2, offset = 3,
    })
    assert.equal(5, res.total)
    assert.equal(2, res.returned)
    assert.equal(4, res.items[1].id)
  end)

  it("requires query", function()
    stub({})
    assert.error_matches(function()
      server_with_tools().registry.tools.find_notes.handler({})
    end, "query is required")
  end)

  it("clamps negative limit and offset", function()
    stub({
      findNotes = { 1, 2, 3 },
      notesInfo = function(params) return util_map_ids(params.notes) end,
    })
    local res = server_with_tools().registry.tools.find_notes.handler({
      query = "deck:D", limit = -3, offset = -10,
    })
    assert.equal(1, res.limit)
    assert.equal(0, res.offset)
    assert.equal(1, res.returned)
  end)

  it("applies preview_length truncation", function()
    stub({
      findNotes = { 1 },
      notesInfo = function(params) return util_map_ids(params.notes) end,
    })
    local res = server_with_tools().registry.tools.find_notes.handler({
      query = "deck:D", preview_length = 3,
    })
    assert.equal("Wor…[+2 chars]", res.items[1].fields.Back)
  end)

  it("returns empty page without fetching previews when nothing matches", function()
    stub({ findNotes = {} }) -- notesInfo NOT stubbed: a call would error
    local res = server_with_tools().registry.tools.find_notes.handler({ query = "deck:Empty" })
    assert.equal(0, res.total)
    assert.equal(0, res.returned)
  end)

  it("handles offset beyond total", function()
    stub({ findNotes = { 1, 2, 3 } })
    local res = server_with_tools().registry.tools.find_notes.handler({
      query = "deck:D", offset = 200,
    })
    assert.equal(3, res.total)
    assert.equal(0, res.returned)
    assert.equal(200, res.offset)
  end)
end)

describe("get_notes", function()
  it("chunks notesInfo calls at 100 ids", function()
    local ids = {}
    for i = 1, 150 do ids[i] = i end
    stub({
      notesInfo = function(params) return util_map_ids(params.notes) end,
    })
    local res = server_with_tools().registry.tools.get_notes.handler({ ids = ids })
    assert.equal(150, res.count)
    assert.equal(2, #calls)
    assert.equal(100, #calls[1].params.notes)
    assert.equal(50, #calls[2].params.notes)
  end)

  it("marks missing notes per-item", function()
    stub({
      notesInfo = function(params)
        local out = util_map_ids(params.notes)
        out[2] = {} -- AnkiConnect returns {} for missing notes
        return out
      end,
    })
    local res = server_with_tools().registry.tools.get_notes.handler({ ids = { 1, 2 } })
    assert.is_nil(res.notes[1].error)
    assert.equal("note not found", res.notes[2].error)
    assert.equal(2, res.notes[2].id)
  end)
end)

describe("update_notes", function()
  it("updates fields and tags per note with per-item results", function()
    stub({
      updateNoteFields = true,
      updateNoteTags = true,
    })
    local res = server_with_tools().registry.tools.update_notes.handler({
      notes = {
        { id = 1, fields = { Front = "new" } },
        { id = 2, tags = { "a", "b" } },
      },
    })
    assert.equal(2, res.updated)
    assert.equal("updateNoteFields", calls[1].action)
    assert.equal(1, calls[1].params.note.id)
    assert.equal("updateNoteTags", calls[2].action)
    assert.same({ "a", "b" }, calls[2].params.tags)
    assert.equal(2, calls[2].params.note)
  end)

  it("isolates per-note failures", function()
    stub({
      updateNoteFields = function(params)
        if params.note.id == 1 then error("note was not found: 1", 0) end
        return true
      end,
    })
    local res = server_with_tools().registry.tools.update_notes.handler({
      notes = {
        { id = 1, fields = { Front = "x" } },
        { id = 2, fields = { Front = "y" } },
      },
    })
    assert.equal(1, res.updated)
    assert.equal(1, res.failed)
    assert.is_false(res.results[1].ok)
    assert.matches("not found", res.results[1].error)
    assert.is_true(res.results[2].ok)
  end)

  it("rejects notes with neither fields nor tags", function()
    stub({})
    local res = server_with_tools().registry.tools.update_notes.handler({
      notes = { { id = 1 } },
    })
    assert.equal(0, res.updated)
    assert.is_false(res.results[1].ok)
    assert.matches("fields, tags, or both", res.results[1].error)
  end)

  it("flags partial failure when fields succeed but tags fail", function()
    stub({
      updateNoteFields = true,
      updateNoteTags = function() error("AnkiConnect: tag explosion", 0) end,
    })
    local res = server_with_tools().registry.tools.update_notes.handler({
      notes = { { id = 1, fields = { Front = "x" }, tags = { "t" } } },
    })
    assert.is_false(res.results[1].ok)
    assert.matches("fields were updated but tags update failed", res.results[1].error)
  end)
end)

describe("delete_notes", function()
  it("echoes destroyed previews then deletes", function()
    stub({
      notesInfo = function(params) return util_map_ids(params.notes) end,
      deleteNotes = true,
    })
    local res = server_with_tools().registry.tools.delete_notes.handler({ ids = { 1, 2 } })
    assert.equal(2, res.deleted)
    assert.equal("Hi", res.notes[1].preview)
    assert.equal("deleteNotes", calls[#calls].action)
    assert.same({ 1, 2 }, calls[#calls].params.notes)
  end)

  it("counts only real notes when some ids do not exist", function()
    stub({
      notesInfo = function(params)
        local out = util_map_ids(params.notes)
        out[2] = {} -- AnkiConnect placeholder for missing note
        return out
      end,
      deleteNotes = true,
    })
    local res = server_with_tools().registry.tools.delete_notes.handler({ ids = { 1, 999 } })
    assert.equal(1, res.deleted)
    assert.equal(2, res.requested)
  end)
end)
