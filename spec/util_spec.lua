local util = require("util")
local json = require("dkjson")

describe("util", function()
  it("array forces [] encoding", function()
    assert.equal("[]", json.encode(util.array()))
    assert.equal("[1,2]", json.encode(util.array({ 1, 2 })))
  end)

  it("object forces {} encoding", function()
    assert.equal("{}", json.encode(util.object()))
  end)

  it("chunks splits a list", function()
    local got = {}
    for c in util.chunks({ 1, 2, 3, 4, 5 }, 2) do got[#got + 1] = c end
    assert.same({ { 1, 2 }, { 3, 4 }, { 5 } }, got)
  end)

  it("map transforms a list", function()
    assert.same({ 2, 4 }, util.map({ 1, 2 }, function(v) return v * 2 end))
  end)

  it("need returns present values and rejects missing ones", function()
    assert.equal("x", util.need({ a = "x" }, "a"))
    assert.error_matches(function() util.need({}, "deck") end, "missing required param: deck")
  end)

  it("chunks rejects size <= 0", function()
    assert.error(function() util.chunks({ 1 }, 0) end)
  end)
end)
