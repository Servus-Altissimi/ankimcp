# AnkiMCP

MCP server for [Anki](https://apps.ankiweb.net), in Lua, on
[RocksMCP](https://github.com/Servus-Altissimi/rocksmcp).

It is built for big decks. One call adds or updates hundreds of notes and
reports which ones failed and why, searches come back in short pages, and card
HTML is stripped, so a large collection does not fill up the agent's context.

It talks to the running Anki app through
[AnkiConnect](https://ankiweb.net/shared/info/2055492159), so Anki has to be
open.

## Install

You need Lua 5.4, luarocks, and Anki with the AnkiConnect add-on (code
`2055492159`).

```sh
git clone https://github.com/Servus-Altissimi/ankimcp.git
cd ankimcp
luarocks --lua-version 5.4 --tree .rocks make --deps-only
claude mcp add --scope user ankimcp -- "$PWD/bin/ankimcp"
```

`bin/ankimcp` starts `lua5.4`. If your Lua 5.4 has another name, change its
first line.

| Variable | Effect | Default |
|---|---|---|
| `ANKI_CONNECT_URL` | Where AnkiConnect listens | `http://127.0.0.1:8765` |
| `ANKI_CONNECT_TIMEOUT` | Seconds to wait for a reply | `10` |

## Tools

| Tool | |
|---|---|
| `add_notes` | Add notes of any note type |
| `find_notes` | Search with Anki's own query syntax, in pages of previews |
| `get_notes` | Full notes by id |
| `update_notes` | Change fields and tags |
| `delete_notes` | Delete notes and their cards, and show what was deleted |
| `decks` | List, create, rename, delete, read and change options |
| `cards` | Find, move, duplicate, suspend, unsuspend, set due, forget, info |
| `tags` | List, add, remove, replace, rename |
| `models` | List note types, read their fields, templates and styling, create one |
| `media` | Store, retrieve and delete media files |
| `anki` | Health check, sync, import and export `.apkg`, deck stats, review history |

Deletes cannot be undone, so back up your collection before you let an agent
clean it up.

Renaming a deck makes a new one, moves the cards over and deletes the old one.
That resets the deck options and flattens its subdecks.

## Development

```sh
luarocks --lua-version 5.4 --tree .rocks install busted
scripts/test.sh
```

The tests use a fake AnkiConnect and never touch your collection.
