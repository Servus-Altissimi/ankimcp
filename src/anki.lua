local http = require("socket.http")
local ltn12 = require("ltn12")
local socket = require("socket")
local json = require("dkjson")
local util = require("util")

http.TIMEOUT = tonumber(os.getenv("ANKI_CONNECT_TIMEOUT")) or 10

local M = {}

M.url = os.getenv("ANKI_CONNECT_URL") or "http://127.0.0.1:8765"
M.RETRIES = 3
M.NULL = json.null
M.SLEEP = socket.sleep

function M._post(body)
  local chunks = {}
  local ok, code = http.request({
    url = M.url,
    method = "POST",
    headers = {
      ["content-type"] = "application/json",
      ["content-length"] = tostring(#body),
    },
    source = ltn12.source.string(body),
    sink = ltn12.sink.table(chunks),
  })
  if not ok then
    local err = tostring(code)
    local retryable = (err:find("refused", 1, true) or err:find("unreachable", 1, true)) ~= nil
    return nil, err, retryable
  end
  if code ~= 200 then
    return nil, "AnkiConnect HTTP error " .. tostring(code), false
  end
  return table.concat(chunks)
end

local function friendly(err)
  return ("Cannot reach AnkiConnect at %s (%s). Is Anki running with the " ..
    "AnkiConnect add-on installed (add-on code 2055492159)?"):format(M.url, err)
end

function M.request(action, params)
  local body = json.encode({ action = action, version = 6, params = params or util.object() })
  local resp
  local delay = 0.5
  for attempt = 1, M.RETRIES do
    local err, retryable
    resp, err, retryable = M._post(body)
    if resp then break end
    if not retryable then
      if err:find("^AnkiConnect HTTP error") then
        error(err, 0)
      else
        error(("AnkiConnect request failed (%s). If Anki is open, close any modal dialog (sync/profile prompts block AnkiConnect)."):format(err), 0)
      end
    end
    if attempt == M.RETRIES then
      error(friendly(err), 0)
    end
    M.SLEEP(delay)
    delay = delay * 2
  end
  local data = json.decode(resp, 1, json.null)
  if type(data) ~= "table" then
    error("Invalid JSON from AnkiConnect: " .. tostring(resp), 0)
  end
  if data.error ~= nil and data.error ~= json.null then
    error("AnkiConnect: " .. tostring(data.error), 0)
  end
  if data.result == json.null then return nil end
  return data.result
end

return M
