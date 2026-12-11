local wow = require("spec.support.wow")

describe("the game stand-in", function()
  before_each(function() wow.start() end)

  it("has no global GetItemInfo, like WoW Forever, and reads items through C_Item", function()
    assert.is_nil(_G.GetItemInfo)
    wow.state.items[12930] = { name = "Ring", link = "|Hitem:12930|h[Ring]|h", icon = 99 }
    local name, link, _, _, _, _, _, _, _, icon = wow.ns.GetItemInfo(12930)
    assert.are.equal("Ring", name)
    assert.are.equal("|Hitem:12930|h[Ring]|h", link)
    assert.are.equal(99, icon)
  end)

  it("allows a chat line from a click", function()
    wow.click(function() C_ChatInfo.SendChatMessage("hello", "RAID") end)
    assert.are.same({ { text = "hello", channel = "RAID" } }, wow.sent)
    assert.are.same({}, wow.blocked)
  end)

  it("blocks a chat line sent from a timer, as the game does", function()
    local blockedEvents = {}
    wow.ns.On("ADDON_ACTION_BLOCKED", function(...) blockedEvents[#blockedEvents + 1] = { ... } end)
    C_Timer.After(3, function() SendChatMessage("too late", "SAY") end)
    wow.advance(2)
    assert.are.same({}, wow.blocked)
    wow.advance(1)
    assert.are.same({}, wow.sent)
    assert.are.same({ "SendChatMessage" }, wow.blocked)
    assert.are.same({ { "BureaucracyForever", "SendChatMessage" } }, blockedEvents)
  end)

  it("lets hidden add-on messages through from a timer", function()
    C_Timer.After(1, function() C_ChatInfo.SendAddonMessage("BF", "ping", "RAID") end)
    wow.advance(1)
    assert.are.same({ { prefix = "BF", text = "ping", channel = "RAID" } }, wow.addonMessages)
  end)

  it("switches the chat log on and off", function()
    assert.is_false(LoggingChat())
    LoggingChat(true)
    assert.is_true(LoggingChat())
  end)

  it("fakes a master loot window", function()
    local opened = 0
    wow.ns.On("LOOT_OPENED", function() opened = opened + 1 end)
    wow.openLoot({ { link = "[Ephemeral Choker]", name = "Ephemeral Choker", quality = 3,
      sourceGuid = "Creature-1", candidates = { "Holyhek Waifu", "Shootier Hek" } } })
    assert.are.equal(1, opened)
    assert.are.equal(1, GetNumLootItems())
    assert.are.equal("[Ephemeral Choker]", GetLootSlotLink(1))
    assert.are.equal(3, select(5, GetLootSlotInfo(1)))
    assert.are.equal("Creature-1", (GetLootSourceInfo(1)))
    assert.are.equal("Shootier Hek", GetMasterLootCandidate(1, 2))
    assert.is_nil(GetMasterLootCandidate(1, 3))
    GiveMasterLoot(1, 2)
    assert.are.same({ { slot = 1, candidate = 2 } }, wow.gives)
    wow.closeLoot()
    assert.are.equal(0, GetNumLootItems())
  end)
  it("fakes the game's error line for a failed give, with its named texts", function()
    wow.start()
    local heard
    local frame = CreateFrame("Frame")
    frame:RegisterEvent("UI_ERROR_MESSAGE")
    frame:SetScript("OnEvent", function(_, event, code, text) heard = { event, code, text } end)
    wow.uiError(_G.ERR_INV_FULL)
    assert.are.same({ "UI_ERROR_MESSAGE", 0, _G.ERR_INV_FULL }, heard)
    for _, name in ipairs({ "ERR_INV_FULL", "ERR_LOOT_MASTER_INV_FULL", "ERR_ITEM_MAX_COUNT",
      "ERR_LOOT_MASTER_UNIQUE_ITEM", "ERR_LOOT_CANT_LOOT_THAT_NOW" }) do
      assert.are.equal("string", type(_G[name]), name)
    end
  end)
end)
