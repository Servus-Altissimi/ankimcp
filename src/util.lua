local M = {}

function M.array(t)
  return setmetatable(t or {}, { __jsontype = "array" })
end

function M.object(t)
  return setmetatable(t or {}, { __jsontype = "object" })
end

-- iterate a list in chunks of `size`
function M.chunks(list, size)
  assert(size and size >= 1, "chunks: size must be >= 1")
  local i = 0
  return function()
    if i >= #list then return nil end
    local chunk = {}
    for j = i + 1, math.min(i + size, #list) do
      chunk[#chunk + 1] = list[j]
    end
    i = i + size
    return chunk
  end
end

function M.map(list, fn)
  local out = {}
  for i, v in ipairs(list) do out[i] = fn(v, i) end
  return out
end

function M.need(args, key)
  local v = args[key]
  if v == nil or v == "" then
    error("missing required param: " .. key, 0)
  end
  return v
end

-- one handler that picks from `handlers` by args.action
function M.dispatch(handlers)
  return function(args)
    local h = handlers[args.action]
    if not h then error("unknown action: " .. tostring(args.action), 0) end
    return h(args)
  end
end

function M.count_ok(results)
  local n = 0
  for _, r in ipairs(results) do
    if r.ok then n = n + 1 end
  end
  return n
end

return M
