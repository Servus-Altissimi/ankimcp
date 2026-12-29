local anki = require("anki")
local util = require("util")
local S = require("rocksmcp").schema

local M = {}

local handlers = {}

function handlers.health()
  local v = anki.request("version")
  return { ok = true, anki_connect_version = v }
end

function handlers.sync()
  anki.request("sync")
  return { synced = true }
end

function handlers.export_apkg(args)
  local ok = anki.request("exportPackage", {
    deck = util.need(args, "deck"),
    path = util.need(args, "path"),
    includeSched = args.include_scheduling and true or false,
  })
  if not ok then
    error("export failed — check the deck name exists and the path is writable", 0)
  end
  return { exported = true, path = args.path }
end

function handlers.import_apkg(args)
  local ok = anki.request("importPackage", { path = util.need(args, "path") })
  if not ok then
    error("import failed — check the .apkg path exists and is readable by Anki", 0)
  end
  return { imported = true, path = args.path }
end

function handlers.deck_stats(args)
  return anki.request("getDeckStats", { decks = util.array(util.need(args, "decks")) })
end

function handlers.review_history(args)
  local res = anki.request("getReviewsOfCards", {
    cards = util.array(util.need(args, "card_ids")),
  }) or {}
  local out = {}
  for card_id, reviews in pairs(res) do
    table.sort(reviews, function(a, b) return (a.id or 0) < (b.id or 0) end)
    local last = reviews[#reviews]
    out[card_id] = {
      count = #reviews,
      last = last and {
        time = math.floor((last.id or 0) / 1000),
        ease = last.ease,
        interval = last.ivl,
      } or nil,
    }
  end
  return { cards = out }
end

function M.register(server)
  server:tool({
    name = "anki",
    description = "Anki app operations: health (is AnkiConnect reachable), sync (AnkiWeb), export_apkg / import_apkg (deck packages by absolute path), deck_stats, review_history (compact per-card review summaries).",
    input = S.obj({
      action = S.enum({ "health", "sync", "export_apkg", "import_apkg", "deck_stats", "review_history" }, "Operation"),
      deck = S.str("Deck name (export_apkg)"),
      path = S.str("Absolute .apkg path (export_apkg/import_apkg)"),
      include_scheduling = S.bool("Include scheduling data in export (default false)"),
      decks = S.arr(S.str(), "Deck names (deck_stats)"),
      card_ids = S.arr(S.num(), "Card ids (review_history)"),
    }, { "action" }),
    handler = util.dispatch(handlers),
  })
end

return M
