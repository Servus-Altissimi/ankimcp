local anki = require("anki")
local util = require("util")
local S = require("rocksmcp").schema

local M = {}

local function deck_query(name)
  -- escape backslash first, then Anki search specials: " * _
  local escaped = name:gsub("\\", "\\\\"):gsub('"', '\\"'):gsub("%*", "\\*"):gsub("_", "\\_")
  return ('deck:"%s"'):format(escaped)
end

local handlers = {}

local function multi_result(entry)
  if type(entry) ~= "table" then return {} end
  if entry.result ~= nil and type(entry.result) == "table" then return entry.result end
  return entry
end

function handlers.list()
  local names = anki.request("deckNames") or {}
  local stats = anki.request("getDeckStats", { decks = util.array(names) }) or {}
  local by_name = {}
  for _, s in pairs(stats) do
    by_name[s.name] = s
  end
  local actions = util.map(names, function(name)
    return { action = "findCards", params = { query = deck_query(name) } }
  end)
  local counts = {}
  if #actions > 0 then
    local multi = anki.request("multi", { actions = util.array(actions) }) or {}
    for i, entry in ipairs(multi) do
      counts[names[i]] = #multi_result(entry)
    end
  end
  local out = {}
  for _, name in ipairs(names) do
    local s = by_name[name] or {}
    out[#out + 1] = {
      name = name,
      total = counts[name] or 0,
      new_count = s.new_count or 0,
      learn_count = s.learn_count or 0,
      review_count = s.review_count or 0,
    }
  end
  table.sort(out, function(a, b) return a.name < b.name end)
  return { decks = util.array(out) }
end

function handlers.create(args)
  local name = util.need(args, "name")
  local id = anki.request("createDeck", { deck = name })
  return { created = name, id = id }
end

function handlers.rename(args)
  local old = util.need(args, "name")
  local new = util.need(args, "new_name")
  if old:lower() == new:lower() then
    error("rename target is the same deck (deck names are case-insensitive in Anki); nothing to do", 0)
  end
  -- deleting the old deck takes its subdecks along, the renamed one included
  if new:lower():sub(1, #old + 2) == old:lower() .. "::" then
    error("cannot rename a deck to its own subdeck", 0)
  end
  local cards = anki.request("findCards", { query = deck_query(old) }) or {}
  anki.request("createDeck", { deck = new })
  if #cards > 0 then
    anki.request("changeDeck", { cards = util.array(cards), deck = new })
  end
  anki.request("deleteDecks", { decks = util.array({ old }), cardsToo = true })
  return {
    renamed = old,
    to = new,
    cards_moved = #cards,
    note = "Emulated rename: cards moved to a new deck. Deck options reset; subdecks flattened.",
  }
end

function handlers.delete(args)
  local name = util.need(args, "name")
  local cards = anki.request("findCards", { query = deck_query(name) }) or {}
  anki.request("deleteDecks", { decks = util.array({ name }), cardsToo = true })
  return { deleted = name, cards_deleted = #cards }
end

function handlers.get_config(args)
  return anki.request("getDeckConfig", { deck = util.need(args, "name") })
end

function handlers.set_config(args)
  if type(args.config) ~= "table" then error("config object required", 0) end
  local ok = anki.request("saveDeckConfig", { config = args.config })
  return { saved = ok and true or false }
end

function M.register(server)
  server:tool({
    name = "decks",
    description = "Deck operations: list (with card counts), create, rename (emulated — resets deck options, flattens subdecks), delete (irreversible, deletes cards too), get_config, set_config.",
    input = S.obj({
      action = S.enum({ "list", "create", "rename", "delete", "get_config", "set_config" }, "Operation"),
      name = S.str("Deck name"),
      new_name = S.str("New deck name (rename)"),
      config = { type = "object", description = "Full deck config object as returned by get_config (set_config)" },
    }, { "action" }),
    handler = util.dispatch(handlers),
  })
end

return M
