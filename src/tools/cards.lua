local anki = require("anki")
local render = require("render")
local util = require("util")
local S = require("rocksmcp").schema

local M = {}

local CHUNK = 100

local QUEUE = {
  [-3] = "user buried", [-2] = "sched buried", [-1] = "suspended",
  [0] = "new", [1] = "learning", [2] = "review", [3] = "day learning",
  [4] = "preview",
}

local function card_compact(c)
  return {
    id = c.cardId,
    note = c.note,
    deck = c.deckName,
    state = QUEUE[c.queue] or tostring(c.queue),
    due = c.due,
    interval = c.interval,
    ease = c.factor,
    question = render.truncate(render.strip_html(c.question or ""), 100),
  }
end

local handlers = {}

function handlers.find(args)
  local query = util.need(args, "query")
  local limit = math.min(200, math.max(1, args.limit or 50))
  local offset = math.max(0, args.offset or 0)
  local ids = anki.request("findCards", { query = query }) or {}
  local total = #ids
  local page_ids = {}
  for i = offset + 1, math.min(offset + limit, total) do
    page_ids[#page_ids + 1] = ids[i]
  end
  local items = {}
  if #page_ids > 0 then
    local infos = anki.request("cardsInfo", { cards = util.array(page_ids) })
    items = util.map(infos, card_compact)
  end
  return render.page(items, total, limit, offset)
end

function handlers.move(args)
  local ids = util.need(args, "card_ids")
  anki.request("changeDeck", { cards = util.array(ids), deck = util.need(args, "deck") })
  return { moved = #ids, deck = args.deck }
end

function handlers.duplicate(args)
  local ids = util.need(args, "note_ids")
  local deck = util.need(args, "deck")
  local infos = anki.request("notesInfo", { notes = util.array(ids) }) or {}
  local new_notes = {}
  for _, n in ipairs(infos) do
    if n.noteId then
      local fields = {}
      for name, f in pairs(n.fields) do fields[name] = f.value end
      new_notes[#new_notes + 1] = {
        deckName = deck,
        modelName = n.modelName,
        fields = fields,
        tags = util.array(n.tags or {}),
        options = { allowDuplicate = true },
      }
    end
  end
  if #new_notes == 0 then error("no notes found for given note_ids", 0) end
  local new_ids = anki.request("addNotes", { notes = util.array(new_notes) }) or {}
  local ok_ids, failed = {}, 0
  for _, id in ipairs(new_ids) do
    if id == nil or id == anki.NULL then
      failed = failed + 1
    else
      ok_ids[#ok_ids + 1] = id
    end
  end
  return { duplicated = #ok_ids, failed = failed, new_note_ids = util.array(ok_ids), deck = deck }
end

function handlers.suspend(args)
  anki.request("suspend", { cards = util.array(util.need(args, "card_ids")) })
  return { done = true, suspended = #args.card_ids }
end

function handlers.unsuspend(args)
  anki.request("unsuspend", { cards = util.array(util.need(args, "card_ids")) })
  return { done = true, unsuspended = #args.card_ids }
end

function handlers.set_due(args)
  anki.request("setDueDate", {
    cards = util.array(util.need(args, "card_ids")),
    days = tostring(util.need(args, "days")),
  })
  return { rescheduled = #args.card_ids, days = args.days }
end

function handlers.forget(args)
  anki.request("forgetCards", { cards = util.array(util.need(args, "card_ids")) })
  return { forgotten = #args.card_ids }
end

function handlers.info(args)
  local ids = util.need(args, "card_ids")
  local out = {}
  for chunk in util.chunks(ids, CHUNK) do
    local infos = anki.request("cardsInfo", { cards = util.array(chunk) })
    for _, c in ipairs(infos) do
      out[#out + 1] = card_compact(c)
    end
  end
  return { count = #out, cards = util.array(out) }
end

function M.register(server)
  server:tool({
    name = "cards",
    description = "Card operations: find (paginated, Anki query syntax), move between decks, duplicate (copies the underlying notes into a deck), suspend/unsuspend, set_due (days spec: '0' today, '3-7' random range, '1!' reset interval), forget (back to new), info (compact, chunked).",
    input = S.obj({
      action = S.enum({ "find", "move", "duplicate", "suspend", "unsuspend", "set_due", "forget", "info" }, "Operation"),
      query = S.str("Anki search query (find)"),
      limit = S.num("Page size (find, default 50, max 200)"),
      offset = S.num("Page start (find, default 0)"),
      card_ids = S.arr(S.num(), "Card ids (move/suspend/unsuspend/set_due/forget/info)"),
      note_ids = S.arr(S.num(), "Note ids to duplicate (duplicate)"),
      deck = S.str("Target deck (move/duplicate)"),
      days = S.str("Due date spec (set_due)"),
    }, { "action" }),
    handler = util.dispatch(handlers),
  })
end

return M
