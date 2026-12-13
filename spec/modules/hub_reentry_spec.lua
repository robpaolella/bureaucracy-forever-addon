local wow = require("spec.support.wow")

local RAE, BO, ZOE = "Rae Quill", "Bo Marsh", "Zoé Brûlé"

describe("Hub's queue when a message is queued while another is sending (#350)", function()
  local ns, Hub, Session

  local function tick(seconds)
    for _ = 1, seconds do
      wow.state.time = wow.state.time + 1
      wow.advance(1)
    end
  end

  -- The whispered messages sent so far, as "text>target".
  local function whispers()
    local list = {}
    for _, message in ipairs(wow.addonMessages) do
      list[#list + 1] = message.text:sub(1, 1) .. ">" .. tostring(message.target)
    end
    return list
  end

  before_each(function()
    ns = wow.start()
    Hub, Session = ns.Hub, ns.Session
    wow.state.player = RAE
    wow.state.group, wow.state.groupIsRaid = { RAE, BO, ZOE }, true
    ns.Presence.muted = true
    wow.fire("PLAYER_ENTERING_WORLD", true, false)
    wow.addonMessages = {}
  end)

  it("sends a message queued from a sent callback once, after the first, which runs sent once", function()
    local calls = 0
    Session.Send("C", {}, { to = BO, sent = function()
      calls = calls + 1
      if calls == 1 then Session.Send("C", {}, { to = ZOE }) end
    end })
    tick(10)
    assert.are.same({ "C>" .. BO, "C>" .. ZOE }, whispers())
    assert.are.equal(1, calls)
  end)

  it("sends a message queued from a Session.OnChange hook during a send once, after the first", function()
    local queued = false
    Session.OnChange(function()
      if queued then return end
      queued = true
      Session.Send("C", {}, { to = ZOE })
    end)
    Session.Send("C", {}, { to = BO, sent = function() Session.Changed() end })
    tick(10)
    assert.are.same({ "C>" .. BO, "C>" .. ZOE }, whispers())
  end)

  it("sends a BFLOOT1 operation queued during a session send once, in order", function()
    local calls = 0
    ns.Raids.Load(assert(ns.Snapshot.Validate({
      formatVersion = 1, raid = "cm9xr2k4a0001", code = "SR2K4A", env = "staging", name = "Molten Core",
      startsAt = 1792000000, durationMin = 240, generated = 1791990000,
      addon = { version = "0.1.0", url = "https://example.invalid/addon" },
      bosses = {}, reserves = {}, awards = {}, officers = { RAE },
    }, "0.1.0")), "pasted")
    wow.addonMessages = {}
    local op = assert(ns.Records.Award({ boss = "lb_lucifron", item = 16805, char = "Ana Vale",
      user = "u_ana",
      method = "HR", roll = 91, id = "aw-00000001" }))
    Session.Send("C", {}, { to = BO, sent = function()
      calls = calls + 1
      Hub.SendOp(op, "cm9xr2k4a0001")
    end })
    tick(10)
    assert.are.equal(1, calls)
    local order = {}
    for _, message in ipairs(wow.addonMessages) do
      if message.prefix == "BFSESS1" and message.target == BO then order[#order + 1] = "session" end
      if message.prefix == "BFLOOT1" and message.text:find(op.id, 1, true) then order[#order + 1] = "op" end
    end
    assert.are.same({ "session", "op" }, order)
  end)

  it("sends every chunk of a multi-piece message in order, each once, when another is queued as it leaves",
    function()
      local built = 0
      Hub.QueueSession({ prefix = "BFSESS1", kind = "B", size = 3, build = function()
        built = built + 1
        -- Queued while the first message is being built, as its first chunk leaves.
        Hub.QueueSession({ prefix = "BFSESS1", kind = "C", size = 1, build = function() return { "b1" } end })
        return { "a1", "a2", "a3" }
      end })
      tick(10)
      local order = {}
      for _, message in ipairs(wow.addonMessages) do order[#order + 1] = message.text end
      assert.are.same({ "a1", "a2", "a3", "b1" }, order)
      assert.are.equal(1, built)
    end)

  it("sends a real K-chunked B message whole, then the message queued from its sent callback", function()
    local names = {}
    for i = 1, 25 do names[i] = "Person " .. string.char(64 + i % 26 + 1) .. string.rep("x", 6) end
    local long = { sid = "abc123", copy = 1, copies = 1, raid = "SR2K4A", boss = "Lucifron", item = 16805,
      answer = "SR", names = names, at = wow.state.time }
    Session.SetLastStamp("copy:abc123:1", wow.state.time - 1)
    local calls = 0
    assert.is_true(Session.Send("B", long, { stamps = { rev = "copy:abc123:1" }, sent = function()
      calls = calls + 1
      Session.Send("C", {}, { to = BO })
    end }))
    tick(10)
    local order = {}
    for _, message in ipairs(wow.addonMessages) do
      order[#order + 1] = message.text:match("^K;%w+;(%d+/%d+);") or message.text:sub(1, 1)
    end
    assert.are.same({ "1/3", "2/3", "3/3", "C" }, order)
    assert.are.equal(1, calls)
  end)

  it("makes a message queued from a left callback wait the usual pace", function()
    Hub.QueueSession({ prefix = "BFSESS1", kind = "C", size = 1, build = function() return { "a" } end,
      left = function()
        Hub.QueueSession({ prefix = "BFSESS1", kind = "C", size = 1, build = function() return { "b" } end })
      end })
    assert.are.equal(1, #wow.addonMessages)
    wow.advance(0.5)
    assert.are.equal(1, #wow.addonMessages)
    wow.state.time = wow.state.time + 1
    wow.advance(0.5)
    assert.are.equal(2, #wow.addonMessages)
    assert.are.equal("b", wow.addonMessages[2].text)
  end)

  it("clears its flag when a callback raises an error, so the queue doesn't stick", function()
    -- The error may surface from the call or the timer; either way the queue works afterwards.
    local failed = false
    pcall(function()
      Session.Send("C", {}, { to = BO, sent = function()
        if not failed then failed = true error("boom") end
      end })
      tick(3)
    end)
    wow.addonMessages = {}
    Session.Send("C", {}, { to = ZOE })
    pcall(tick, 3)
    assert.is_true(failed)
    assert.is_truthy(table.concat(whispers(), " "):find("C>" .. ZOE, 1, true))
  end)
end)

describe("Hub's queue after a callback raises (#350)", function()
  it("goes on to the message the callback queued, with no later enqueue", function()
    local ns = wow.start()
    wow.state.player = "Rae Quill"
    wow.state.group, wow.state.groupIsRaid = { "Rae Quill", "Bo Marsh", "Zoé Brûlé" }, true
    ns.Presence.muted = true
    wow.fire("PLAYER_ENTERING_WORLD", true, false)
    wow.addonMessages = {}
    pcall(function()
      ns.Session.Send("C", {}, { to = "Bo Marsh", sent = function()
        ns.Session.Send("C", {}, { to = "Zoé Brûlé" })
        error("boom")
      end })
    end)
    for _ = 1, 5 do
      wow.state.time = wow.state.time + 1
      wow.advance(1)
    end
    assert.are.equal(1, #wow.addonMessages)
    assert.are.equal("Zoé Brûlé", wow.addonMessages[1].target)
  end)

  it("keeps the message a raising left callback queued", function()
    local ns = wow.start()
    wow.state.player = "Rae Quill"
    wow.state.group, wow.state.groupIsRaid = { "Rae Quill", "Bo Marsh" }, true
    ns.Presence.muted = true
    wow.fire("PLAYER_ENTERING_WORLD", true, false)
    wow.addonMessages = {}
    pcall(function()
      ns.Hub.QueueSession({ prefix = "BFSESS1", kind = "C", size = 1, build = function() return { "a" } end,
        left = function()
          ns.Hub.QueueSession({ prefix = "BFSESS1", kind = "C", size = 1,
            build = function() return { "b" } end })
          error("boom")
        end })
    end)
    for _ = 1, 5 do
      wow.state.time = wow.state.time + 1
      wow.advance(1)
    end
    assert.are.same({ "a", "b" }, { wow.addonMessages[1].text, wow.addonMessages[2].text })
  end)
end)
