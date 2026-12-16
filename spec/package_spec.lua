-- Builds the release zip with release/build.sh, unpacks it and loads it in the game stand-in.
local wow = require("spec.support.wow")

local function shell(command)
  local handle = assert(io.popen(command .. " 2>&1; printf '\\n%s' $?"))
  local text = handle:read("*a")
  handle:close()
  local out, status = text:match("^(.*)\n(%d+)$")
  return out, status == "0"
end

describe("the release zip", function()
  local dir, zip

  setup(function()
    dir = shell("mktemp -d"):gsub("%s+$", "")
    local ok
    zip, ok = shell("sh release/build.sh 1.3.0 " .. dir)
    assert(ok, zip)
    zip = zip:gsub("%s+$", "")
  end)

  teardown(function() shell("rm -rf " .. dir) end)

  it("is named with the version", function()
    assert.equal(dir .. "/BureaucracyForever-1.3.0.zip", zip)
  end)

  it("holds one add-on folder with the .toc and exactly the files it lists and the Media folder", function()
    local _, files = wow.readToc()
    local expected = { ["BureaucracyForever/BureaucracyForever.toc"] = true }
    for _, file in ipairs(files) do expected["BureaucracyForever/" .. file:gsub("\\", "/")] = true end
    for file in shell("find Media -type f"):gmatch("[^\n]+") do
      expected["BureaucracyForever/" .. file] = true
    end
    local listing = shell("unzip -Z1 " .. zip)
    for path in listing:gmatch("[^\n]+") do
      if not path:match("/$") then
        assert.is_true(expected[path], path .. " should not be in the zip")
        expected[path] = nil
      end
    end
    assert.same({}, expected)
  end)

  it("holds the toolkit's fonts, their licences, its images and its files (#226)", function()
    local listing = "\n" .. shell("unzip -Z1 " .. zip) .. "\n"
    local files = {
      "Fonts/Archivo-Regular.ttf", "Fonts/Archivo-Medium.ttf", "Fonts/Archivo-SemiBold.ttf",
      "Fonts/Newsreader-Regular.ttf", "Fonts/Newsreader-SemiBold.ttf", "Fonts/Cinzel-SemiBold.ttf",
      "Fonts/archivo-OFL.txt", "Fonts/newsreader-OFL.txt", "Fonts/cinzel-OFL.txt",
      "Wordmark.tga", "Mark.tga", "Logo.tga", "RoundedSquare.tga", "Circle.tga", "Icons/Tick.tga",
      "Icons/Caret.tga",
    }
    for _, file in ipairs(files) do
      assert.truthy(listing:find("\nBureaucracyForever/Media/" .. file .. "\n", 1, true), file)
    end
    for _, file in ipairs({ "Kit", "KitControls", "KitData", "KitOverlays" }) do
      assert.truthy(listing:find("\nBureaucracyForever/Modules/" .. file .. ".lua\n", 1, true), file)
    end
    assert.is_nil(listing:find("Variable", 1, true))
  end)

  it("loads in the stand-in and reports the stamped version", function()
    local _, ok = shell("cd " .. dir .. " && unzip -q " .. zip)
    assert.is_true(ok)
    local root = shell("pwd"):gsub("%s+$", "")
    local script = [[local wow = require("spec.support.wow"); wow.start(); wow.slash("/bf version");]]
      .. [[ io.write(wow.printed[1], "\n")]]
    local out = shell("cd " .. dir .. "/BureaucracyForever && LUA_PATH='" .. root .. "/?.lua;;' lua5.1 -e '"
      .. script .. "'")
    assert.equal("|cff33ff99Bureaucracy:|r version 1.3.0.\n", out)
  end)

  it("leaves the .toc in git at the development version", function()
    assert.equal("0.0.0-dev", wow.readToc().Version)
  end)
end)

-- The game on Windows finds a file whatever the case of its name; the zip is built on Linux, where
-- case counts, so a name that differs only in case would ship a file the game can't find on a
-- Mac, or none at all. Every name the .toc and the code use must match a file's exactly.
describe("file names", function()
  local files = {}

  setup(function()
    for path in shell("find . -type f -not -path './.git/*'"):gmatch("[^\n]+") do
      files[path:sub(3)] = true
    end
  end)

  -- Whether a path the game is given (backslashes; an image may leave out its extension) is a file.
  local function found(path)
    path = path:gsub("\\", "/")
    return files[path] or files[path .. ".tga"] or files[path .. ".blp"] or false
  end

  it("match the files the .toc lists exactly", function()
    local _, list = wow.readToc()
    for _, file in ipairs(list) do assert.is_true(found(file), file) end
  end)

  -- A font's family, full and PostScript names (name table IDs 1, 4 and 6), as the game reads them.
  local function fontNames(file)
    local data = assert(io.open("Media/Fonts/" .. file .. ".ttf", "rb")):read("*a")
    local function u16(at) return data:byte(at) * 256 + data:byte(at + 1) end
    local function u32(at) return u16(at) * 65536 + u16(at + 2) end
    local names
    for i = 0, u16(5) - 1 do
      local entry = 13 + 16 * i
      if data:sub(entry, entry + 3) == "name" then
        local base = u32(entry + 8) + 1
        local count, strings = u16(base + 2), u16(base + 4)
        names = {}
        for r = 0, count - 1 do
          local rec = base + 6 + 12 * r
          local id = u16(rec + 6)
          if u16(rec) == 3 and (id == 1 or id == 4 or id == 6) then
            local from = base + strings + u16(rec + 10)
            names[#names + 1] = id .. ":" .. data:sub(from, from + u16(rec + 8) - 1):gsub("%z", "")
          end
        end
      end
    end
    return table.concat(names, "|")
  end

  it("name each font file differently: the game keeps only one of fonts that share a name (#375)", function()
    local ns = wow.start()
    local seen = {}
    for _, file in ipairs(ns.Kit.fonts) do
      local names = fontNames(file)
      assert.is_truthy(names:find("6:" .. file, 1, true), file .. " " .. names)
      assert.is_nil(seen[names], file .. " shares its names with " .. tostring(seen[names]))
      seen[names] = file
    end
  end)

  it("match the media the code names exactly, the toolkit's fonts and images included", function()
    local ns = wow.start()
    local names = {}
    for _, file in ipairs(ns.Kit.fonts) do names[#names + 1] = ns.Kit.FontFile(file) end
    for _, file in ipairs(ns.Kit.images) do names[#names + 1] = ns.Kit.MEDIA .. file end
    local _, list = wow.readToc()
    for _, file in ipairs(list) do
      local text = assert(io.open((file:gsub("\\", "/")))):read("*a")
      -- Paths in the add-on's folder, and media files named on their own (as Kit.Image takes them);
      -- not a folder (Kit.MEDIA ends in a backslash) or the game's own files (Interface, Fonts).
      for name in text:gmatch('"(Interface\\\\AddOns\\\\[^"]+[^"\\])"') do names[#names + 1] = name end
      for name in text:gmatch('"([^"]+%.[tT][gGtT][aAfF])"') do
        if not name:find("^Interface") and not name:find("^Fonts") then
          names[#names + 1] = "Interface\\AddOns\\BureaucracyForever\\Media\\" .. name
        end
      end
    end
    assert.is_true(#names > 13)
    for _, name in ipairs(names) do
      local path = name:gsub("\\\\", "\\")
      local inAddon = path:match("^Interface\\AddOns\\BureaucracyForever\\(.+)$")
      assert.truthy(inAddon, name .. " is not in the add-on's folder")
      assert.is_true(found(inAddon), name)
    end
  end)

  it("would catch a name that differs only in case", function()
    assert.is_false(found("Media\\wordmark.tga"))
    assert.is_false(found("modules\\Kit.lua"))
    assert.is_truthy(found("Media\\Logo"))
  end)
end)
