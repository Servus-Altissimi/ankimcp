# Setup: ankimcp

Set this up for me. This is a Lua MCP server for my Anki collection. Do the following from the directory this file is in.

## 1. Prerequisites

- Lua 5.4 and luarocks. The program is `lua5.4`; if it has another name here, change the
  first line of `bin/ankimcp`.
- A C compiler, which luarocks needs to build LuaSocket.
- Anki with the AnkiConnect add-on. If it is missing, ask me to install it: Tools, Add-ons,
  Get Add-ons, code `2055492159`, then restart Anki.

## 2. Install

```sh
luarocks --lua-version 5.4 --tree .rocks make --deps-only
```

## 3. Register

Add it to the config of the MCP client I use, as a server started with a command:

```json
"anki": {
  "command": "/path/to/ankimcp/bin/ankimcp"
}
```

Back up the config first and leave the other servers as they are. Use full paths.

If AnkiConnect is not on `http://127.0.0.1:8765`, set `ANKI_CONNECT_URL`.


## 4. Verify

With Anki open, restart the client and call the `anki` tool with the action `health`, then
`decks` with `list`. Do not test with anything that writes: this is my real collection.
