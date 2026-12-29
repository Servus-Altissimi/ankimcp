local anki = require("anki")
local util = require("util")
local S = require("rocksmcp").schema

local M = {}

local handlers = {}

function handlers.list()
  return { models = util.array(anki.request("modelNames") or {}) }
end

function handlers.get_fields(args)
  local fields = anki.request("modelFieldNames", { modelName = util.need(args, "model") })
  return { model = args.model, fields = util.array(fields or {}) }
end

function handlers.get_templates(args)
  return anki.request("modelTemplates", { modelName = util.need(args, "model") })
end

function handlers.get_styling(args)
  return anki.request("modelStyling", { modelName = util.need(args, "model") })
end

function handlers.create(args)
  local templates = util.need(args, "templates")
  anki.request("createModel", {
    modelName = util.need(args, "model"),
    inOrderFields = util.array(util.need(args, "fields")),
    css = args.css,
    isCloze = args.is_cloze and true or false,
    cardTemplates = util.array(templates),
  })
  return { created = args.model }
end

function M.register(server)
  server:tool({
    name = "models",
    description = "Note model (note type) operations: list, get_fields, get_templates, get_styling, create. Check a model's fields before add_notes with unfamiliar models.",
    input = S.obj({
      action = S.enum({ "list", "get_fields", "get_templates", "get_styling", "create" }, "Operation"),
      model = S.str("Model name"),
      fields = S.arr(S.str(), "Field names in order (create)"),
      templates = S.arr(S.obj({
        Name = S.str("Template name"),
        Front = S.str("Front template HTML"),
        Back = S.str("Back template HTML"),
      }, { "Front", "Back" }), "Card templates (create)"),
      css = S.str("Model CSS (create, optional)"),
      is_cloze = S.bool("Create as cloze model (default false)"),
    }, { "action" }),
    handler = util.dispatch(handlers),
  })
end

return M
