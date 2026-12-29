local util = require("util")

local M = {}

local ENTITIES = {
  ["&amp;"] = "&", ["&lt;"] = "<", ["&gt;"] = ">",
  ["&quot;"] = '"', ["&#39;"] = "'", ["&nbsp;"] = " ",
}

function M.strip_html(s)
  if type(s) ~= "string" then return s end
  s = s:gsub("<[Ss][Tt][Yy][Ll][Ee].-</[Ss][Tt][Yy][Ll][Ee]>", "")
  s = s:gsub("<[Ss][Cc][Rr][Ii][Pp][Tt].-</[Ss][Cc][Rr][Ii][Pp][Tt]>", "")
  s = s:gsub("<br%s*/?>", "\n")
  s = s:gsub("</div>%s*<div>", "\n")
  s = s:gsub("<[^>]->", "")
  s = s:gsub("&[%w#]+;", ENTITIES)
  return s
end

function M.truncate(s, max)
  if type(s) ~= "string" or not max or max <= 0 then return s end
  local ok, len = pcall(utf8.len, s)
  if not ok or not len then
    -- invalid UTF-8: fall back to byte truncation
    if #s <= max then return s end
    return s:sub(1, max) .. ("…[+%d chars]"):format(#s - max)
  end
  if len <= max then return s end
  local byte_end = utf8.offset(s, max + 1) - 1
  return s:sub(1, byte_end) .. ("…[+%d chars]"):format(len - max)
end

-- fields: AnkiConnect shape {Name = {value=..., order=...}}
-- opts: fields (list filter), html (keep html), max_field_length
function M.fields_compact(fields, opts)
  opts = opts or {}
  local only
  if opts.fields then
    only = {}
    for _, f in ipairs(opts.fields) do only[f] = true end
  end
  local out = {}
  for name, fld in pairs(fields or {}) do
    if not only or only[name] then
      local v = fld.value or ""
      if not opts.html then v = M.strip_html(v) end
      out[name] = M.truncate(v, opts.max_field_length)
    end
  end
  return out
end

function M.first_field(fields)
  local best, bestord
  for _, f in pairs(fields or {}) do
    local o = f.order or 0
    if bestord == nil or o < bestord then best, bestord = f.value, o end
  end
  return best or ""
end

function M.page(items, total, limit, offset)
  return {
    total = total,
    limit = limit,
    offset = offset,
    returned = #items,
    items = util.array(items),
  }
end

return M
