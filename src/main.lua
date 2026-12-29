local mcp = require("rocksmcp")

local server = mcp.server({ name = "ankimcp", version = "0.1.0" })

for _, mod in ipairs({
  "tools.notes",
  "tools.decks",
  "tools.cards",
  "tools.tags",
  "tools.models",
  "tools.media",
  "tools.admin",
}) do
  require(mod).register(server)
end

return server
