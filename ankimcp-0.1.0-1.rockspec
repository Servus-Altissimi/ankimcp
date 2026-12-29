package = "ankimcp"
version = "0.1.0-1"
source = { url = "git+https://github.com/Servus-Altissimi/ankimcp.git" }
description = {
  summary = "MCP server for Anki via AnkiConnect, built for bulk operations and large decks",
  homepage = "https://github.com/Servus-Altissimi/ankimcp",
  license = "MIT",
}
dependencies = {
  "lua >= 5.4",
  "dkjson >= 2.5",
  "luasocket >= 3.0",
  "rocksmcp >= 0.1.0",
}
build = {
  type = "builtin",
  modules = {
    ["util"] = "src/util.lua",
    ["render"] = "src/render.lua",
    ["anki"] = "src/anki.lua",
    ["main"] = "src/main.lua",
    ["tools.notes"] = "src/tools/notes.lua",
    ["tools.decks"] = "src/tools/decks.lua",
    ["tools.cards"] = "src/tools/cards.lua",
    ["tools.tags"] = "src/tools/tags.lua",
    ["tools.models"] = "src/tools/models.lua",
    ["tools.media"] = "src/tools/media.lua",
    ["tools.admin"] = "src/tools/admin.lua",
  },
  install = { bin = { ankimcp = "bin/ankimcp" } },
}
