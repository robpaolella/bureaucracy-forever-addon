-- The game's fonts lack many characters, and a missing one draws as an empty square (#191). Only
-- characters seen to show in the WoW Forever client may sit in text the add-on draws or sends;
-- anything else is a texture escape (frames) or plain ASCII (chat).
local ALLOWED = { ["\194\183"] = "middle dot", ["\226\128\148"] = "em dash" }

local function files()
  local list = { "Core.lua", "Inbox.lua" }
  local p = io.popen("ls Modules/*.lua")
  for path in p:lines() do list[#list + 1] = path end
  p:close()
  return list
end

describe("glyphs in the add-on's text", function()
  it("keeps strings to ASCII and the allowed characters", function()
    local bad = {}
    for _, path in ipairs(files()) do
      local n = 0
      for line in io.lines(path) do
        n = n + 1
        local comment = line:find("--", 1, true)
        local code = comment and line:sub(1, comment - 1) or line
        for char in code:gmatch("[\194-\244][\128-\191]*") do
          if not ALLOWED[char] then bad[#bad + 1] = path .. ":" .. n .. " " .. char end
        end
      end
    end
    assert.are.same({}, bad)
  end)

  it("catches a character the fonts lack", function()
    local code = 'x:SetText("Pick \226\150\190")'
    local found = code:match("[\194-\244][\128-\191]*")
    assert.is_truthy(found and not ALLOWED[found])
  end)
end)
