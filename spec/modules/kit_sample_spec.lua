-- The toolkit sample page, /bf toolkit, and how the toolkit's parts add their pages to it (#226).
local wow = require("spec.support.wow")

local PREFIX = "|cff33ff99Bureaucracy:|r "

describe("the toolkit sample page (#226)", function()
  local ns, Kit, KitSample

  before_each(function()
    ns = wow.start()
    Kit, KitSample = ns.Kit, ns.KitSample
  end)

  local function click(button) wow.click(function() button.scripts.OnClick(button) end) end

  it("opens with /bf toolkit on its first page, and closes with it again", function()
    assert.is_nil(KitSample.Frame())
    wow.slash("/bf toolkit")
    local sheet = KitSample.Frame()
    assert.is_true(sheet:IsShown())
    assert.equal(sheet, _G.BureaucracyForeverToolkit)
    assert.equal("Toolkit sample page (/bf toolkit, until the old screens go)", sheet.title.text)
    assert.equal("kit-controls", KitSample.current)
    assert.is_true(KitSample.pages["kit-controls"]:IsShown())
    assert.is_false(KitSample.pages["kit-data"]:IsShown())
    wow.slash("/bf toolkit")
    assert.is_false(sheet:IsShown())
  end)

  it("has the design's three pages, each empty until its part adds it", function()
    wow.slash("/bf toolkit")
    local titles = {}
    for _, key in ipairs(Kit.pageKeys) do titles[#titles + 1] = KitSample.links[key].text.text end
    assert.same({ "kit-controls", "kit-data", "kit-overlays" }, Kit.pageKeys)
    assert.same({ "Controls", "Data", "Overlays" }, titles)
    assert.equal("Nothing is on this page yet: its pieces come in a later update.",
      KitSample.pages["kit-controls"].empty.text)
    click(KitSample.links["kit-overlays"])
    assert.equal("kit-overlays", KitSample.current)
    assert.is_true(KitSample.pages["kit-overlays"]:IsShown())
    assert.is_false(KitSample.pages["kit-controls"]:IsShown())
    assert.is_true(KitSample.links["kit-overlays"].underline:IsShown())
    assert.is_false(KitSample.links["kit-controls"].underline:IsShown())
    assert.same({ Kit.Color("fg") }, KitSample.links["kit-overlays"].text.textColor)
    assert.same({ Kit.Color("fg-2") }, KitSample.links["kit-controls"].text.textColor)
  end)

  it("scales the whole sheet to 60%, 100% and 140%", function()
    wow.slash("/bf toolkit")
    local sheet = KitSample.Frame()
    assert.equal(1, sheet:GetScale())
    for _, scale in ipairs({ 0.6, 1.4, 1.0 }) do
      click(KitSample.scaleLinks[scale])
      assert.equal(scale, sheet:GetScale())
      assert.is_true(KitSample.scaleLinks[scale].underline:IsShown())
    end
    local words = {}
    for _, scale in ipairs({ 0.6, 1.0, 1.4 }) do words[#words + 1] = KitSample.scaleLinks[scale].text.text end
    assert.same({ "60%", "100%", "140%" }, words)
    local count = 0
    for _ in pairs(KitSample.scaleLinks) do count = count + 1 end
    assert.equal(3, count)
  end)

  it("closes with its × and with Esc", function()
    wow.slash("/bf toolkit")
    local sheet = KitSample.Frame()
    assert.equal("×", sheet.close.text.text)
    click(sheet.close)
    assert.is_false(sheet:IsShown())
    local listed = false
    for _, name in ipairs(UISpecialFrames) do listed = listed or name == "BureaucracyForeverToolkit" end
    assert.is_true(listed)
  end)

  it("draws a page a part added the first time it's shown, and lists its pieces", function()
    local drawn = {}
    Kit.AddPage("kit-data", "Type, pills, tables", function(page)
      drawn[#drawn + 1] = page
      return { "pill:ok", "pill:warn" }
    end)
    assert.same({}, Kit.Pieces("kit-data"))
    wow.slash("/bf toolkit")
    assert.equal("Type, pills, tables", KitSample.links["kit-data"].text.text)
    assert.same({}, drawn)
    click(KitSample.links["kit-data"])
    assert.same({ KitSample.pages["kit-data"] }, drawn)
    assert.is_nil(KitSample.pages["kit-data"].empty)
    assert.same({ "pill:ok", "pill:warn" }, Kit.Pieces("kit-data"))
    click(KitSample.links["kit-controls"])
    click(KitSample.links["kit-data"])
    assert.equal(1, #drawn)
    assert.same({}, Kit.Pieces("kit-controls"))
  end)

  it("refuses an unknown page, one added twice, or one with no build", function()
    assert.has_error(function() Kit.AddPage("kit-forms", "Forms", function() return {} end) end,
      "Kit.AddPage: no page kit-forms")
    Kit.AddPage("kit-controls", "Controls", function() return {} end)
    assert.has_error(function() Kit.AddPage("kit-controls", "Controls", function() return {} end) end,
      "Kit.AddPage: page kit-controls was added already")
    assert.has_error(function() Kit.AddPage("kit-data", "Data") end,
      "Kit.AddPage: page kit-data needs a title and a build function")
  end)

  it("says so when a page's build returns no list of pieces", function()
    -- A page only this test adds, as the three parts' pages are taken by their parts.
    Kit.pageKeys[#Kit.pageKeys + 1] = "kit-broken"
    Kit.AddPage("kit-broken", "Broken", function() end)
    assert.has_error(function() Kit.DrawPage("kit-broken", CreateFrame("Frame")) end,
      "Kit: page kit-broken returned no list of pieces")
  end)
end)

describe("the /bf command with the toolkit page (#226)", function()
  local ns

  before_each(function() ns = wow.start() end)

  it("lists /bf toolkit in its help", function()
    wow.slash("/bf nonsense")
    assert.truthy(wow.printed[1]:find("/bf toolkit to open or close the toolkit sample page", 1, true))
  end)

  it("still opens the window and gives the version, minimap button, log and practice mode", function()
    wow.slash("/bf")
    assert.is_true(_G.BureaucracyForeverWindow:IsShown())
    wow.slash("/bf version")
    assert.equal(PREFIX .. "version 0.0.0-dev.", wow.printed[#wow.printed])
    local shown = ns.UI.button:IsShown()
    wow.slash("/bf minimap")
    assert.equal(not shown, ns.UI.button:IsShown())
    wow.slash("/bf log")
    assert.equal(PREFIX .. "nothing has been logged this session.", wow.printed[#wow.printed])
    wow.slash("/bf practice")
    assert.is_true(ns.Practice())
  end)
end)
