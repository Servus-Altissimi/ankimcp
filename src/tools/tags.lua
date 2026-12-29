local anki = require("anki")
local util = require("util")
local S = require("rocksmcp").schema

local M = {}

local handlers = {}

function handlers.list()
  return { tags = util.array(anki.request("getTags") or {}) }
end

local function joined_tags(args)
  local tags = util.need(args, "tags")
  return table.concat(tags, " ")
end

function handlers.add(args)
  local ids = util.need(args, "note_ids")
  anki.request("addTags", { notes = util.array(ids), tags = joined_tags(args) })
  return { tagged = #ids }
end

function handlers.remove(args)
  local ids = util.need(args, "note_ids")
  anki.request("removeTags", { notes = util.array(ids), tags = joined_tags(args) })
  return { untagged = #ids }
end

function handlers.replace(args)
  local ids = util.need(args, "note_ids")
  local tags = util.need(args, "tags")
  local results = util.map(ids, function(id)
    local ok, err = pcall(anki.request, "updateNoteTags", { note = id, tags = util.array(tags) })
    if ok then return { ok = true, id = id } end
    return { ok = false, id = id, error = tostring(err) }
  end)
  local replaced = util.count_ok(results)
  return { replaced = replaced, failed = #ids - replaced, results = util.array(results) }
end

function handlers.rename(args)
  anki.request("replaceTagsInAllNotes", {
    tag_to_replace = util.need(args, "tag"),
    replace_with_tag = util.need(args, "new_tag"),
  })
  return { renamed = args.tag, to = args.new_tag }
end

function M.register(server)
  server:tool({
    name = "tags",
    description = "Tag operations: list all tags; add/remove tags on notes; replace a note's full tag set; rename a tag collection-wide.",
    input = S.obj({
      action = S.enum({ "list", "add", "remove", "replace", "rename" }, "Operation"),
      note_ids = S.arr(S.num(), "Note ids (add/remove/replace)"),
      tags = S.arr(S.str(), "Tags (add/remove/replace)"),
      tag = S.str("Existing tag (rename)"),
      new_tag = S.str("New tag name (rename)"),
    }, { "action" }),
    handler = util.dispatch(handlers),
  })
end

return M
