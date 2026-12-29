local anki = require("anki")
local render = require("render")
local util = require("util")
local S = require("rocksmcp").schema

local M = {}

local CHUNK = 100

local NOTE_INPUT = S.obj({
  deck = S.str("Target deck name"),
  model = S.str('Note model name (default "Basic"). Use the models tool to discover models and their fields.'),
  fields = { type = "object", description = 'Field name -> value, e.g. {"Front": "...", "Back": "..."}' },
  tags = S.arr(S.str(), "Tags for the note"),
}, { "deck", "fields" })

local function to_anki_note(n, allow_duplicates)
  if n.tags ~= nil and type(n.tags) ~= "table" then
    error("tags must be an array of strings", 0)
  end
  return {
    deckName = n.deck,
    modelName = n.model or "Basic",
    fields = n.fields,
    tags = util.array(n.tags or {}),
    options = { allowDuplicate = allow_duplicates and true or false },
  }
end

local function add_notes(args)
  local notes = args.notes
  if type(notes) ~= "table" or #notes == 0 then
    error("notes must be a non-empty array", 0)
  end
  local anki_notes = util.map(notes, function(n)
    if type(n.fields) ~= "table" then error("each note needs a fields object", 0) end
    return to_anki_note(n, args.allow_duplicates)
  end)

  local checks = anki.request("canAddNotesWithErrorDetail", { notes = util.array(anki_notes) })
  local results, addable, slots = {}, {}, {}
  for i, check in ipairs(checks) do
    if check.canAdd then
      addable[#addable + 1] = anki_notes[i]
      slots[#slots + 1] = i
    else
      results[i] = { ok = false, error = check.error or "cannot add" }
    end
  end

  if #addable > 0 then
    local ids = anki.request("addNotes", { notes = util.array(addable) })
    for j, slot in ipairs(slots) do
      local id = ids and ids[j]
      if id == nil or id == anki.NULL then
        results[slot] = { ok = false, error = "Anki rejected the note (likely duplicate)" }
      else
        results[slot] = { ok = true, id = id }
      end
    end
  end

  for i = 1, #notes do
    if not results[i] then
      results[i] = { ok = false, error = "no response from AnkiConnect for this note" }
    end
  end

  local added = util.count_ok(results)
  return { added = added, failed = #notes - added, results = util.array(results) }
end

local function find_notes(args)
  if type(args.query) ~= "string" or args.query == "" then
    error("query is required, e.g. 'deck:Spanish tag:verb added:7'", 0)
  end
  local limit = math.min(200, math.max(1, args.limit or 50))
  local offset = math.max(0, args.offset or 0)
  local ids = anki.request("findNotes", { query = args.query }) or {}
  local total = #ids
  local page_ids = {}
  for i = offset + 1, math.min(offset + limit, total) do
    page_ids[#page_ids + 1] = ids[i]
  end
  local previews = {}
  if #page_ids > 0 then
    local infos = anki.request("notesInfo", { notes = util.array(page_ids) })
    previews = util.map(infos, function(n)
      return {
        id = n.noteId,
        model = n.modelName,
        tags = util.array(n.tags or {}),
        fields = render.fields_compact(n.fields, {
          max_field_length = args.preview_length or 100,
        }),
      }
    end)
  end
  return render.page(previews, total, limit, offset)
end

local function get_notes(args)
  local ids = args.ids
  if type(ids) ~= "table" or #ids == 0 then
    error("ids must be a non-empty array of note ids", 0)
  end
  local out = {}
  for chunk in util.chunks(ids, CHUNK) do
    local infos = anki.request("notesInfo", { notes = util.array(chunk) })
    for i, n in ipairs(infos) do
      if n.noteId == nil then
        out[#out + 1] = { id = chunk[i], error = "note not found" }
      else
        out[#out + 1] = {
          id = n.noteId,
          model = n.modelName,
          tags = util.array(n.tags or {}),
          cards = util.array(n.cards or {}),
          fields = render.fields_compact(n.fields, {
            fields = args.fields,
            html = args.html,
            max_field_length = args.max_field_length or 2000,
          }),
        }
      end
    end
  end
  return { count = #out, notes = util.array(out) }
end

local function update_one(n)
  if type(n.id) ~= "number" then
    error("each note needs a numeric id", 0)
  end
  if not n.fields and not n.tags then
    error("each note must include fields, tags, or both", 0)
  end
  if n.fields then
    anki.request("updateNoteFields", { note = { id = n.id, fields = n.fields } })
  end
  if n.tags then
    local ok, err = pcall(anki.request, "updateNoteTags", { note = n.id, tags = util.array(n.tags) })
    if not ok then
      if n.fields then
        error("fields were updated but tags update failed: " .. tostring(err), 0)
      end
      error(tostring(err), 0)
    end
  end
end

local function update_notes(args)
  local notes = args.notes
  if type(notes) ~= "table" or #notes == 0 then
    error("notes must be a non-empty array", 0)
  end
  local results = util.map(notes, function(n)
    local ok, err = pcall(update_one, n)
    if ok then return { ok = true, id = n.id } end
    return { ok = false, id = n.id, error = tostring(err) }
  end)
  local updated = util.count_ok(results)
  return { updated = updated, failed = #notes - updated, results = util.array(results) }
end

local function delete_notes(args)
  local ids = args.ids
  if type(ids) ~= "table" or #ids == 0 then
    error("ids must be a non-empty array of note ids", 0)
  end
  local destroyed = {}
  for chunk in util.chunks(ids, CHUNK) do
    local infos = anki.request("notesInfo", { notes = util.array(chunk) })
    for _, n in ipairs(infos) do
      if n.noteId then
        destroyed[#destroyed + 1] = {
          id = n.noteId,
          preview = render.truncate(render.strip_html(render.first_field(n.fields)), 80),
        }
      end
    end
  end
  anki.request("deleteNotes", { notes = util.array(ids) })
  return { deleted = #destroyed, requested = #ids, notes = util.array(destroyed) }
end

function M.register(server)
  server:tool({
    name = "add_notes",
    description = "Add one or many notes to Anki in a single call (bulk-first: pass all notes in one array, never one call per note). Any note model. Returns per-note results: note id or error.",
    input = S.obj({
      notes = S.arr(NOTE_INPUT, "Notes to add"),
      allow_duplicates = S.bool("Allow duplicate notes (default false)"),
    }, { "notes" }),
    handler = add_notes,
  })

  server:tool({
    name = "find_notes",
    description = "Search notes with full Anki query syntax (deck:, tag:, added:, is:due, field content...). Returns total count plus a paginated page of compact previews (HTML stripped, fields truncated). Use get_notes for full content.",
    input = S.obj({
      query = S.str('Anki search query, e.g. \'deck:"Spanish" tag:verb\''),
      limit = S.num("Page size (default 50, max 200)"),
      offset = S.num("Page start (default 0)"),
      preview_length = S.num("Max chars per field in previews (default 100)"),
    }, { "query" }),
    handler = find_notes,
  })

  server:tool({
    name = "get_notes",
    description = "Fetch full note content by ids (internally chunked, safe for hundreds of ids). HTML stripped unless html=true; fields truncated at max_field_length.",
    input = S.obj({
      ids = S.arr(S.num(), "Note ids"),
      fields = S.arr(S.str(), "Only return these fields"),
      html = S.bool("Keep raw HTML (default false)"),
      max_field_length = S.num("Max chars per field (default 2000, 0 = unlimited)"),
    }, { "ids" }),
    handler = get_notes,
  })

  server:tool({
    name = "update_notes",
    description = "Bulk-update notes: per note pass id plus new fields (partial ok) and/or tags (replaces the tag set). Per-note results; one failure does not abort the batch.",
    input = S.obj({
      notes = S.arr(S.obj({
        id = S.num("Note id"),
        fields = { type = "object", description = "Field name -> new value (only the fields to change)" },
        tags = S.arr(S.str(), "Full replacement tag set"),
      }, { "id" }), "Notes to update"),
    }, { "notes" }),
    handler = update_notes,
  })

  server:tool({
    name = "delete_notes",
    description = "Bulk-delete notes by id (and all their cards). Irreversible. Returns previews of what was destroyed.",
    input = S.obj({
      ids = S.arr(S.num(), "Note ids to delete"),
    }, { "ids" }),
    handler = delete_notes,
  })
end

return M
