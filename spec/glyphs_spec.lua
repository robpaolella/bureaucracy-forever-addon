-- The game's fonts lack many characters, and a missing one draws as an empty square (#191). Only
-- characters seen to show in the WoW Forever client may sit in text the add-on draws or sends;
-- anything else is a texture escape (frames) or plain ASCII (chat). Comments count too, so the scan
-- never has to tell a comment from a string.
local ALLOWED = { ["\194\183"] = "middle dot", ["\226\128\148"] = "em dash" }
-- The toolkit's files (Modules/Kit*.lua) and the screens built only from it (SITE_FILES) draw only in
-- the site's fonts, which also draw these (BF Probe v7 part one; design/212-addon-look/DESIGN.md,
-- Limits).
local SITE_FONTS = {
  ["\195\151"] = "times", ["\226\128\166"] = "ellipsis", ["\226\128\147"] = "en dash",
  ["\194\171"] = "left guillemet", ["\194\187"] = "right guillemet", ["\226\128\162"] = "bullet",
}

local SITE_FILES = { ["Modules/Loot.lua"] = true, ["Modules/Settings.lua"] = true,
  ["Modules/Group.lua"] = true }

local function files()
  local list = { "Core.lua", "Inbox.lua" }
  local p = io.popen("ls Modules/*.lua")
  for path in p:lines() do list[#list + 1] = path end
  p:close()
  return list
end

-- The characters in a line of a file that may not be drawn there.
local function bad(path, line)
  local found = {}
  local kit = path:match("^Modules/Kit%w*%.lua$") or SITE_FILES[path]
  for char in line:gmatch("[\194-\244][\128-\191]*") do
    if not ALLOWED[char] and not (kit and SITE_FONTS[char]) then found[#found + 1] = char end
  end
  return found
end

describe("glyphs in the add-on's text", function()
  it("keeps strings to ASCII and the allowed characters", function()
    local found = {}
    for _, path in ipairs(files()) do
      local n = 0
      for line in io.lines(path) do
        n = n + 1
        for _, char in ipairs(bad(path, line)) do found[#found + 1] = path .. ":" .. n .. " " .. char end
      end
    end
    assert.are.same({}, found)
  end)

  it("allows the site fonts' characters only in the toolkit's files", function()
    local line = 'x:SetText("\195\151")'
    assert.are.same({}, bad("Modules/KitData.lua", line))
    assert.are.same({ "\195\151" }, bad("Modules/Popup.lua", line))
    assert.are.same({ "\226\134\145" }, bad("Modules/Kit.lua", 'x:SetText("\226\134\145")'))
  end)

  it("catches a character the fonts lack", function()
    assert.are.same({ "\226\150\190" }, bad("Modules/Popup.lua", 'x:SetText("Pick \226\150\190")'))
  end)
end)
