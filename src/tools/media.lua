local anki = require("anki")
local util = require("util")
local S = require("rocksmcp").schema

local M = {}

local handlers = {}

local MAX_RETRIEVE_BASE64 = 512 * 1024 -- ~384 KB raw; larger blobs would flood LLM context

function handlers.store(args)
  local filename = util.need(args, "filename")
  local sources = 0
  for _, k in ipairs({ "data", "path", "url" }) do
    if args[k] then sources = sources + 1 end
  end
  if sources ~= 1 then
    error("provide exactly one of: data (base64), path (absolute file path), url", 0)
  end
  local stored = anki.request("storeMediaFile", {
    filename = filename,
    data = args.data,
    path = args.path,
    url = args.url,
  })
  return { stored = stored }
end

function handlers.retrieve(args)
  local filename = util.need(args, "filename")
  local res = anki.request("retrieveMediaFile", { filename = filename })
  if res == false or res == nil then
    error("media file not found: " .. filename, 0)
  end
  if #res > MAX_RETRIEVE_BASE64 then
    error(("media file too large to return inline (%d KB base64, limit %d KB)"):format(
      math.floor(#res / 1024), math.floor(MAX_RETRIEVE_BASE64 / 1024)), 0)
  end
  return { filename = filename, base64 = res }
end

function handlers.delete(args)
  local filename = util.need(args, "filename")
  anki.request("deleteMediaFile", { filename = filename })
  return { deleted = filename }
end

function M.register(server)
  server:tool({
    name = "media",
    description = "Media file operations in Anki's collection: store (from base64 data, local path, or url — reference as <img src=\"name.png\"> or [sound:name.mp3] in fields), retrieve (returns base64; errors if over 512 KB), delete.",
    input = S.obj({
      action = S.enum({ "store", "retrieve", "delete" }, "Operation"),
      filename = S.str("Filename inside Anki's media folder"),
      data = S.str("Base64-encoded contents (store)"),
      path = S.str("Absolute path to a local file (store)"),
      url = S.str("URL to download (store)"),
    }, { "action", "filename" }),
    handler = util.dispatch(handlers),
  })
end

return M
