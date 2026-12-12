/* Design #215 (design D): the Group section. Sample data only: every name, raid and time below is made up.
   Built on design A's toolkit and window (work/212-addon-look/src). The three versions share the content,
   wording and states; they differ only in how the section is laid out (body.a, body.b, body.c). */
(function () {
  "use strict";
  var V = window.BF_VERSION; // "a", "b" or "c"
  var IMG = window.BF_IMG;

  // ── Design A's toolkit pieces ────────────────────────────────────────
  var CLASS = { // the site's on-ink class colours (lib/design/class-colors.ts)
    warrior: "#C79C6E", paladin: "#F58CBA", hunter: "#ABD473", rogue: "#FFF569", priest: "#F2F2F2",
    shaman: "#3A9BE8", mage: "#69CCF0", warlock: "#9C8BD8", druid: "#FF7D0A"
  };
  function esc(s) { return String(s).replace(/[&<>"]/g, function (c) { return { "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" }[c]; }); }
  var CARET = '<svg class="caret" viewBox="0 0 8 8" aria-hidden="true"><path d="M1 2.5 4 5.5 7 2.5" fill="none" stroke="currentColor" stroke-width="1.5"/></svg>';
  var TICK = '<svg width="10" height="10" viewBox="0 0 10 10" aria-hidden="true"><path d="M1.5 5.2 4 7.5 8.5 2.5" fill="none" stroke="currentColor" stroke-width="1.6"/></svg>';
  function btn(kind, label, o) {
    o = o || {};
    var cls = "btn " + kind + (o.sm ? " sm" : "") + (o.hover ? " hover" : "") + (o.disabled ? " disabled" : "") + (o.cls ? " " + o.cls : "");
    return '<button type="button" class="' + cls + '"' + (o.disabled ? ' aria-disabled="true" tabindex="-1"' : "") + (o.title ? ' title="' + esc(o.title) + '"' : "") +
      (o.act ? ' data-act="' + o.act + '"' : "") + (o.val ? ' data-val="' + esc(o.val) + '"' : "") + ">" + esc(label) + (o.caret ? CARET : "") + "</button>";
  }
  function pill(tone, word, dot) { return '<span class="pill ' + tone + '">' + (dot ? '<span class="dot"></span>' : "") + esc(word) + "</span>"; }
  function check(on, label, o) {
    o = o || {};
    return '<span class="check' + (on ? " on" : "") + (o.disabled ? " disabled" : "") + '" role="checkbox" ' +
      (o.disabled ? 'tabindex="-1" aria-disabled="true"' : 'tabindex="0" data-act="' + o.act + '"') + ' aria-checked="' + on + '"><span class="box">' +
      (on ? '<span style="color:var(--ink-950);display:flex">' + TICK + "</span>" : "") + "</span>" + esc(label) + "</span>";
  }
  function who(name, cls) { return '<span class="cls" style="color:' + CLASS[cls] + '">' + esc(name) + "</span>"; }
  function empty(title, text, action) {
    return '<div class="empty"><img src="' + IMG.mark + '" alt=""><div class="t">' + esc(title) + '</div><div class="d">' + text + "</div>" + (action || "") + "</div>";
  }
  function note(tone, html, action) { return '<div class="note ' + tone + '"><div style="flex:1">' + html + "</div>" + (action || "") + "</div>"; }
  function tip(t1, t2, t3, style) {
    return '<div class="tip" style="' + style + '"><div class="t1">' + esc(t1) + "</div>" + (t2 ? '<div class="t2">' + esc(t2) + "</div>" : "") + (t3 ? '<div class="t3">' + esc(t3) + "</div>" : "") + "</div>";
  }

  // ── Sample data ──────────────────────────────────────────────────────
  var ME = "Ashla Brightwater";
  var VERSION = "2.0.0";
  var RAIDS = { // the loaded raids; Onyxia's Lair and Barrow Deeps run at the same time
    ony: { name: "Onyxia's Lair", when: "Thu 20:00", asOf: "19:28" },
    bd: { name: "Barrow Deeps", when: "Thu 20:00", asOf: "19:31" },
    hyj: { name: "Hyjal Summit", when: "Fri 19:30", asOf: "19:28" }
  };
  // The site's lists (ADDON-SPEC 3.1): roster in the raid page's order (tank, healer, dps), stand-by in place-in-line order.
  var ONY = {
    roster: [
      ["Corwin Ashdown", "tank", "warrior"], ["Bram Ironvein", "tank", "warrior"], ["Maelis Thornbury", "tank", "druid"], ["Doran Fairweather", "tank", "paladin"],
      ["Ashla Brightwater", "healer", "priest"], ["Seraphine Vale", "healer", "priest"], ["Mirel Stone", "healer", "druid"], ["Rhona Teague", "healer", "paladin"],
      ["Sefa Oakhollow", "healer", "shaman"], ["Hollis Grey", "healer", "priest"], ["Celwen Thorne", "healer", "shaman"], ["Wren Calder", "healer", "druid"],
      ["Wilhelminaar Thistlewoode", "dps", "warlock"], ["Tessaly Quill", "dps", "mage"], ["Brannoc Hale", "dps", "hunter"], ["Ivo Marchbank", "dps", "rogue"],
      ["Kessa Moorfield", "dps", "mage"], ["Lyra Dawnmere", "dps", "hunter"], ["Garrick Fenn", "dps", "rogue"], ["Ysolde Marr", "dps", "warlock"],
      ["Quill Ashby", "dps", "warrior"], ["Silas Crane", "dps", "mage"], ["Vena Holt", "dps", "rogue"], ["Edric Moss", "dps", "hunter"],
      ["Bellis Rook", "dps", "warlock"], ["Tovin Hale", "dps", "shaman"], ["Maren Dusk", "dps", "mage"], ["Tamsin Reed", "dps", "priest"],
      ["Orla Finch", "dps", "druid"], ["Jory Blackwood", "dps", "warrior"], ["Nessa Quill", "dps", "rogue"], ["Halden Frost", "dps", "paladin"]
    ],
    standby: [["Gideon Ashford", "tank", "warrior"], ["Liora Fenwick", "healer", "paladin"], ["Ruben Thatch", "dps", "hunter"], ["Selka Morrow", "dps", "mage"], ["Abel Wynn", "dps", "rogue"]]
  };
  // Maximum: 40 on the roster, 12 on stand-by, names up to 12 + 12 letters.
  var CROWDED = (function () {
    var r = ONY.roster.slice();
    r.splice(4, 0, ["Bartholomewe Featherstone", "tank", "paladin"]);
    r.splice(13, 0, ["Maximiliane Throckmorton", "healer", "priest"], ["Aldric Penhallow", "healer", "shaman"]);
    r.push(["Evangelinee Blackthornes", "dps", "warlock"], ["Rowan Ashgrove", "dps", "hunter"], ["Petra Lindqvist", "dps", "mage"], ["Cassian Holloway", "dps", "rogue"], ["Briony Calloway", "dps", "druid"]);
    var s = [["Gideon Ashford", "tank", "warrior"], ["Torvald Brightmane", "tank", "warrior"], ["Liora Fenwick", "healer", "paladin"], ["Christabelle Wintersmithe", "healer", "priest"],
      ["Ines Harrowgate", "healer", "druid"], ["Ruben Thatch", "dps", "hunter"], ["Selka Morrow", "dps", "mage"], ["Abel Wynn", "dps", "rogue"], ["Dagny Stormvale", "dps", "shaman"],
      ["Emrys Coldwater", "dps", "mage"], ["Fiora Nightingale", "dps", "hunter"], ["Hamish Oakhart", "dps", "warlock"]];
    return { roster: r, standby: s };
  })();
  // Barrow Deeps, formed at the same time by another officer: a 10-person roster.
  var BD = {
    roster: [["Torvald Brightmane", "tank", "warrior"], ["Ines Harrowgate", "healer", "druid"], ["Dagny Stormvale", "healer", "shaman"],
      ["Emrys Coldwater", "dps", "mage"], ["Fiora Nightingale", "dps", "hunter"], ["Hamish Oakhart", "dps", "warlock"], ["Petra Lindqvist", "dps", "mage"],
      ["Cassian Holloway", "dps", "rogue"], ["Briony Calloway", "dps", "druid"], ["Rowan Ashgrove", "dps", "hunter"]],
    standby: [["Christabelle Wintersmithe", "healer", "priest"], ["Aldric Penhallow", "dps", "shaman"]]
  };
  // Who has the add-on: copies announce themselves to the guild (Robert, Q4), so it's known for anyone online with it.
  var NO_ADDON = ["Bram Ironvein", "Kessa Moorfield", "Quill Ashby", "Vena Holt", "Tamsin Reed", "Selka Morrow", "Abel Wynn", "Rowan Ashgrove", "Petra Lindqvist", "Hamish Oakhart", "Briony Calloway"];
  var OLD_ADDON = { "Lyra Dawnmere": "1.9.2", "Jory Blackwood": "1.9.2", "Emrys Coldwater": "1.9.2" };

  // Each person's state, from the invite engine (#200).
  var ST = {
    out: ["neutral", "Not in group", "Not in the group, and no invite waiting."],
    invited: ["teal", "Invited", "Waiting for an answer. The invite runs out after 2 minutes."],
    "in": ["ok", "In group", ""],
    declined: ["stop", "Declined", "They declined the invite."],
    noanswer: ["warn", "No answer", "The invite ran out with no answer."],
    notfound: ["stop", "Offline or not found", "The game couldn't find them: they're offline, or the name has changed."],
    other: ["warn", "In another group", "They're in another group, and have to leave it first."],
    full: ["stop", "Raid full", "No place left: 40 in the group and invites waiting."],
    you: ["neutral", "You", ""]
  };
  var REINVITE = { out: 1, declined: 1, noanswer: 1, notfound: 1, other: 1 };
  var MIXED = { "Doran Fairweather": "declined", "Hollis Grey": "invited", "Silas Crane": "invited", "Celwen Thorne": "noanswer", "Bellis Rook": "noanswer",
    "Kessa Moorfield": "notfound", "Garrick Fenn": "other", "Gideon Ashford": "invited", "Ruben Thatch": "in" };
  var FIRST4 = ["Corwin Ashdown", "Bram Ironvein", "Maelis Thornbury", "Doran Fairweather"];

  // ── The states ───────────────────────────────────────────────────────
  var LABELS = {
    "invite-start": "Alone, roster picked for you: Invite roster (31)",
    "auto-party": "Pressed: 4 invited, the rest wait for the raid",
    "auto-raid": "The party became a raid: the rest invited",
    "typical": "Forming: a raid of 26, every state",
    "skip-off": "Skip people who declined: off",
    "row-tips": "Tooltips: a state and a missing add-on",
    "unmatched": "A game message tied to no one",
    "stopped": "A batch stopped (lost the right to invite)",
    "refused": "The game didn't make the party a raid",
    "done": "Nothing left to invite",
    "full": "Raid full (40 + 12, long names)",
    "crowded": "Most content: 40 on the roster, 12 on stand-by",
    "norights": "Raid member without assist",
    "norights-party": "Party member, not the leader",
    "boss-fight": "Boss fight",
    "pick-open": "Raid picker open",
    "pick-other": "Showing another raid's roster",
    "pick-tie": "No raid picked (two at once, on neither)",
    "pasted": "A pasted copy: as of, pasted",
    "no-lists-paste": "Lists missing: pasted copy",
    "no-lists-helper": "Lists missing: the helper's copy",
    "empty-roster": "Roster empty",
    "empty-standby": "Stand-by empty"
  };
  var ORDER = Object.keys(LABELS);

  function model(state) {
    var m = { state: state, raid: "ony", groupRaid: "ony", source: "helper", lists: ONY, status: {}, def: "out",
      group: { kind: "raid", n: 26 }, skip: true, button: null, notes: [], rights: null, picker: false, empty: null, fight: false, tips: false };
    function st(o) { for (var k in o) m.status[k] = o[k]; }
    function allIn() { m.lists.roster.concat(m.lists.standby).forEach(function (p) { m.status[p[0]] = "in"; }); m.def = "in"; }
    function mixed() { allIn(); st(MIXED); m.lists.standby.forEach(function (p) { if (!MIXED[p[0]]) m.status[p[0]] = "out"; }); }
    switch (state) {
      case "invite-start":
        m.groupRaid = null; m.group = { kind: "none", n: 1 }; m.picked = "roster"; break;
      case "auto-party":
        m.groupRaid = null; m.group = { kind: "none", n: 1 }; m.picked = "roster";
        FIRST4.forEach(function (n) { m.status[n] = "invited"; });
        m.notes.push(["info", "Invited 4: a party holds 5. When the first of them joins, the party becomes a raid and the other 27 are invited."]);
        m.button = { label: "Invite roster", disabled: true, why: "The other 27 are invited as soon as the party is a raid." };
        m.rowWhy = "Wait until the party is a raid: it has no place left.";
        break;
      case "auto-raid":
        m.groupRaid = null; m.picked = "roster";
        m.lists.roster.forEach(function (p) { m.status[p[0]] = "invited"; });
        st({ "Corwin Ashdown": "in", "Bram Ironvein": "in", "Maelis Thornbury": "in", "Doran Fairweather": "declined" });
        m.group = { kind: "raid", n: 4 };
        m.notes.push(["info", "The party is now a raid. The other 27 have been invited."]);
        break;
      case "typical": case "skip-off": case "row-tips": case "boss-fight":
        mixed();
        if (state === "skip-off") m.skip = false;
        if (state === "row-tips") m.tips = true;
        if (state === "boss-fight") {
          m.fight = true;
          m.notes.push(["warn", '<span class="w">Boss fight.</span> The game hides answers to invites until it ends. People who join still show at once.']);
        }
        break;
      case "unmatched":
        mixed();
        m.notes.push(["info", 'The game said &ldquo;Cannot find player \'Thorn\'.&rdquo; It doesn\'t match anyone on these lists.', btn("quiet", "Dismiss", { sm: true, act: "dismiss" })]);
        break;
      case "stopped":
        mixed(); m.rights = "raid";
        ["Celwen Thorne", "Bellis Rook", "Kessa Moorfield", "Garrick Fenn"].forEach(function (n) { m.status[n] = "out"; });
        m.notes.push(["warn", '<span class="w">Invites stopped.</span> You\'re no longer the raid leader or an assistant, so 4 people weren\'t invited.']);
        break;
      case "refused":
        m.groupRaid = null; m.picked = "roster";
        FIRST4.forEach(function (n) { m.status[n] = "in"; });
        st({ "Doran Fairweather": "declined" });
        m.group = { kind: "party", n: 4 };
        m.notes.push(["stop", "The game didn't turn the party into a raid, so the other 27 weren't invited. Make it a raid from the game's party menu, then press Invite roster again."]);
        break;
      case "done":
        allIn(); st({ "Doran Fairweather": "declined", "Selka Morrow": "out", "Abel Wynn": "out", "Liora Fenwick": "out" }); m.group = { kind: "raid", n: 33 };
        break;
      case "full":
        m.lists = CROWDED; allIn();
        st({ "Rowan Ashgrove": "invited", "Petra Lindqvist": "invited", "Cassian Holloway": "full", "Briony Calloway": "full", "Halden Frost": "full" });
        CROWDED.standby.forEach(function (p) { m.status[p[0]] = "out"; });
        m.group = { kind: "raid", n: 38 };
        m.notes.push(["warn", '<span class="w">The raid is full.</span> 38 in the group (3 of them not on these lists) and 2 invites waiting make 40, so 3 people weren\'t invited.']);
        m.button = { label: "Invite roster", disabled: true, why: "The raid is full." };
        m.rowWhy = "The raid is full.";
        break;
      case "crowded":
        m.lists = CROWDED; mixed();
        st({ "Bartholomewe Featherstone": "invited", "Evangelinee Blackthornes": "noanswer", "Rowan Ashgrove": "out", "Petra Lindqvist": "out", "Cassian Holloway": "out" });
        m.group = { kind: "raid", n: 29 };
        break;
      case "norights": mixed(); m.rights = "raid"; break;
      case "norights-party":
        m.groupRaid = null; m.picked = "roster"; m.group = { kind: "party", n: 3 }; m.rights = "party";
        st({ "Corwin Ashdown": "in", "Seraphine Vale": "in" });
        break;
      case "pick-open": mixed(); m.picker = true; break;
      case "pick-other":
        m.raid = "bd"; m.lists = BD; m.lists.roster.concat(m.lists.standby).forEach(function (p) { m.status[p[0]] = "out"; });
        st({ "Torvald Brightmane": "other", "Ines Harrowgate": "other", "Emrys Coldwater": "other", "Fiora Nightingale": "other" });
        break;
      case "pick-tie":
        m.groupRaid = null; m.raid = null; m.group = { kind: "none", n: 1 }; m.tieMe = true; break;
      case "pasted": mixed(); m.source = "paste"; break;
      case "no-lists-paste": m.empty = "nolists"; m.source = "paste"; m.groupRaid = null; m.group = { kind: "none", n: 1 }; m.picked = "roster"; break;
      case "no-lists-helper": m.empty = "nolists"; m.groupRaid = null; m.group = { kind: "none", n: 1 }; m.picked = "roster"; break;
      case "empty-roster":
        m.lists = { roster: [], standby: ONY.standby }; m.groupRaid = null; m.group = { kind: "none", n: 1 }; break;
      case "empty-standby":
        m.lists = { roster: ONY.roster, standby: [] }; m.groupRaid = null; m.group = { kind: "none", n: 1 }; m.picked = "roster"; break;
    }
    return derive(m);
  }
  // What follows from the state: rows, counts, the button and its reason.
  function derive(m) {
    m.status[ME] = "you";
    var show = m.raid && !m.empty;
    function people(list, standby) {
      return list.map(function (p) {
        return { name: p[0], role: p[1], cls: p[2], standby: standby, st: m.status[p[0]] || m.def,
          addon: NO_ADDON.indexOf(p[0]) >= 0 ? null : OLD_ADDON[p[0]] || VERSION };
      });
    }
    m.roster = show ? people(m.lists.roster, false) : [];
    m.standby = show ? people(m.lists.standby, true) : [];
    m.roster.concat(m.standby).forEach(function (p) {
      if (p.st === "notfound") p.addon = null;
      p.inGroup = p.st === "in" || (p.st === "you" && m.group.kind !== "none"); // alone, you're not in a group
    });
    var why = { raid: "Only the raid leader or an assistant can invite.", party: "Only the party leader can invite." }[m.rights];
    m.canInvite = show && !why;
    var batch = m.roster.filter(function (p) { return REINVITE[p.st] && !(m.skip && p.st === "declined"); });
    var declined = m.roster.filter(function (p) { return p.st === "declined"; }).length;
    if (!m.button) {
      if (!show) m.button = { label: "Invite roster", disabled: true, why: m.raid ? "This copy of the raid has no roster." : "Choose a raid first." };
      else if (why) m.button = { label: "Invite roster", disabled: true, why: why };
      else if (!m.roster.length) m.button = { label: "Invite roster", disabled: true, why: "No one is on the roster." };
      else if (!batch.length) m.button = { label: "Invite roster", disabled: true,
        why: "Everyone on the roster is in the group or has an invite waiting" + (declined && m.skip ? ", except " + declined + " who declined." : ".") };
      else m.button = { label: "Invite roster (" + batch.length + ")", act: "invite-roster" };
    }
    m.rowWhy = m.rowWhy || why || "";
    var listed = m.roster.concat(m.standby).filter(function (p) { return p.name !== ME; });
    m.addonCount = listed.filter(function (p) { return p.addon; }).length;
    m.addonOld = listed.filter(function (p) { return p.addon && p.addon !== VERSION; }).length;
    m.listed = listed.length;
    return m;
  }

  // ── Shared parts of the section ──────────────────────────────────────
  function stateWord(p) {
    var s = ST[p.st];
    return '<span class="st ' + s[0] + '"' + (s[2] ? ' title="' + esc(s[2]) + '"' : "") + '><i></i>' + esc(s[1]) + "</span>";
  }
  function addonMark(p) {
    if (p.name === ME) return '<span class="ad">' + VERSION + "</span>";
    if (!p.addon) return '<span class="ad none" title="Not seen: they\'re offline, or don\'t have the add-on.">–</span>';
    if (p.addon !== VERSION) return '<span class="ad old" title="Version ' + p.addon + ". Yours is " + VERSION + ': they need to update.">' + p.addon + ", out of date</span>";
    return '<span class="ad">' + p.addon + "</span>";
  }
  function rowAction(p, m) {
    if (!REINVITE[p.st]) return "";
    var ok = m.canInvite && !m.rowWhy;
    return btn("secondary", p.st === "out" ? "Invite" : "Invite again", { sm: true, disabled: !ok, title: ok ? "" : m.rowWhy, act: ok ? "invite-one" : "", val: p.name });
  }
  var ROLE = { tank: "Tank", healer: "Healer", dps: "DPS" };
  var ROLES = { tank: "Tanks", healer: "Healers", dps: "DPS" };
  function inGroupCount(list) { return list.filter(function (p) { return p.inGroup; }).length; }
  function groupLine(m) {
    var g = m.group;
    return g.kind === "none" ? "You're not in a group" : g.kind === "party" ? "Party: " + g.n + " of 5" : "Raid group: " + g.n + " of 40";
  }
  function addonLine(m) {
    if (!m.listed) return "";
    return m.addonCount + " of " + m.listed + " have the add-on" + (m.addonOld ? ' · <span style="color:var(--warn)">' + m.addonOld + " out of date</span>" : "");
  }
  function asOf(m) {
    if (!m.raid || m.empty) return "";
    var r = RAIDS[m.raid];
    return m.source === "paste" ? "As of " + r.asOf + ", pasted at 19:42. Paste it again from the site for the latest."
      : "As of " + r.asOf + ", from the helper. Type /reload for the latest.";
  }
  function picker(m) {
    var label = m.raid ? esc(RAIDS[m.raid].name) + ' <span class="pk-sub">' + RAIDS[m.raid].when + "</span>" : '<span style="color:var(--fg-3)">Choose a raid</span>';
    var h = '<span class="pk-wrap"><span class="picker' + (m.picker ? " open" : "") + '" tabindex="0" role="button" aria-haspopup="menu" aria-expanded="' + m.picker + '" data-act="picker">' + label + CARET + "</span>";
    if (m.picker) {
      var items = [["ony", "the group's raid · you're on it"], ["bd", ""], ["hyj", "you're on stand-by"]];
      h += '<div class="menu pk-menu" role="menu">' + items.map(function (it) {
        var sel = m.raid === it[0], r = RAIDS[it[0]];
        return '<div class="mi' + (sel ? " sel" : "") + '" role="menuitem" tabindex="0" data-act="pick" data-val="' + it[0] + '"><span class="tk">' + (sel ? TICK : "") + "</span>" +
          '<span class="pk-name">' + esc(r.name) + "</span>" + '<span class="sub">' + r.when + (it[1] ? " · " + it[1] : "") + "</span></div>";
      }).join("") + '<div class="sep"></div><div class="pk-foot">Only changes the lists shown here. The group\'s raid stays as it is.</div></div>';
    }
    return h + "</span>";
  }
  function otherRaidNote(m) {
    if (!m.raid || !m.groupRaid || m.raid === m.groupRaid) return "";
    return note("warn", '<span class="w">Not the group\'s raid.</span> These are ' + esc(RAIDS[m.raid].name) + "'s lists; the group's raid is " + esc(RAIDS[m.groupRaid].name) + ". Invites go to the people shown.",
      btn("quiet", "Show " + RAIDS[m.groupRaid].name, { sm: true, act: "pick", val: m.groupRaid }));
  }
  function notes(m) {
    return otherRaidNote(m) + m.notes.map(function (n) { return note(n[0], n[1], n[2]); }).join("");
  }
  function inviteButton(m) {
    var b = m.button;
    return btn("primary", b.label, { disabled: b.disabled, act: b.act || "", title: b.disabled ? b.why : "" });
  }
  function skipBox(m) { return check(m.skip, "Skip people who declined", { act: "skip", disabled: !m.raid || !!m.empty }); }
  function reason(m) { return m.button.disabled ? '<div class="reason">' + esc(m.button.why) + "</div>" : ""; }
  function emptyBody(m) {
    if (!m.raid) return empty("Choose a raid", "Onyxia's Lair and Barrow Deeps both start at 20:00, and you're on neither roster. Choose whose lists to show.");
    var r = esc(RAIDS[m.raid].name);
    if (m.source === "paste") return empty("This copy of " + r + " has no roster",
      'It was pasted before rosters were added. On the raid page, choose <span class="strong">Copy reserves</span> and paste it again in Settings.', btn("secondary", "Go to Settings", { act: "inert", title: "Settings is design A's" }));
    return empty("The helper's copy of " + r + " has no roster", "Type /reload to load it again. If it still has none, update the desktop helper.");
  }
  // A person's row: the character in its class colour, then state, add-on and Invite. Stand-by rows also say the role.
  function row(p, m, o) {
    o = o || {};
    return '<div class="gr' + (p.name === ME ? " me" : "") + '"><span class="nm" title="' + esc(p.name) + '">' + who(p.name, p.cls) + "</span>" +
      (o.role ? '<span class="rl">' + ROLE[p.role] + "</span>" : "") + '<span class="sc">' + stateWord(p) + '</span><span class="ac">' + addonMark(p) + '</span><span class="bc">' + rowAction(p, m) + "</span></div>";
  }
  function roleGroups(list) {
    return ["tank", "healer", "dps"].map(function (r) { return { role: r, rows: list.filter(function (p) { return p.role === r; }) }; }).filter(function (g) { return g.rows.length; });
  }
  function colHead(o) {
    return '<div class="gr gh"><span class="nm">Character</span>' + (o && o.role ? '<span class="rl">Role</span>' : "") + '<span class="sc">State</span><span class="ac">Add-on</span><span class="bc"></span></div>';
  }
  function tips(m) { // hovering Doran Fairweather's state, then Bram Ironvein's add-on mark
    if (!m.tips) return "";
    var at = { a: [500, 376, 640, 310], b: [215, 404, 360, 340], c: [495, 300, 600, 236] }[V];
    return tip("Declined", ST.declined[2], "Invite again sends a new invite.", "left:" + at[0] + "px;top:" + at[1] + "px") +
      tip("Not seen", "They're offline, or don't have the add-on.", "", "left:" + at[2] + "px;top:" + at[3] + "px");
  }

  // ── The section's heading (design A, unchanged) ──────────────────────
  function head(m) {
    var meta = m.groupRaid
      ? "<div>Thu 11 Dec 20:00 · chosen by " + who("Corwin Ashdown", "warrior") + "</div><div>Loot master: " + who(ME, "priest") + " (you)</div>"
      : m.group.kind === "none" ? "<div>No raid chosen for a group yet</div>" : "<div>No raid chosen for this group yet</div><div>Loot master: " + who(ME, "priest") + " (you)</div>";
    return '<div class="sect-head"><div>' + (m.groupRaid ? '<div class="eyebrow">' + esc(RAIDS[m.groupRaid].name) + "</div>" : "") +
      '<h1 class="h1">Group</h1></div><div class="run-meta">' + meta + "</div></div>";
  }

  // ── The three layouts ────────────────────────────────────────────────
  var body = {};
  function toolbar(m) {
    return '<div class="tb"><span class="field-label tb-l">Roster of</span>' + picker(m) + '<span class="small tb-asof">' + esc(asOf(m)) + "</span></div>" +
      '<div class="tb"><div class="tb-act">' + inviteButton(m) + skipBox(m) + '</div><span class="tb-right small"><span>' + groupLine(m) + "</span>" +
      (addonLine(m) ? "<span>" + addonLine(m) + "</span>" : "") + "</span></div>" + reason(m);
  }
  function emptyLine(text) { return '<div class="gl-empty">' + esc(text) + "</div>"; }

  // A: stacked like the site's raid page: Tanks, Healers, DPS, then Stand-by, each in its own card.
  body.a = function (m) {
    var h = head(m) + toolbar(m) + notes(m);
    if (m.empty || !m.raid) return h + emptyBody(m);
    var groups = roleGroups(m.roster);
    if (!m.roster.length) h += '<h3 class="gh3">Roster</h3>' + emptyLine("No one is on the roster yet.");
    groups.forEach(function (g, i) {
      h += '<h3 class="gh3">' + ROLES[g.role] + ' <span class="cnt">' + g.rows.length + " · " + inGroupCount(g.rows) + " in group</span></h3>" +
        '<div class="gcard">' + (i === 0 ? colHead() : "") + g.rows.map(function (p) { return row(p, m); }).join("") + "</div>";
    });
    h += '<h3 class="gh3">Stand-by <span class="cnt">' + m.standby.length + (m.standby.length ? " · " + inGroupCount(m.standby) + " in group" : "") + "</span></h3>";
    h += m.standby.length ? '<div class="gcard">' + colHead({ role: true }) + m.standby.map(function (p) { return row(p, m, { role: true }); }).join("") + "</div>" : emptyLine("No one is on stand-by.");
    return h;
  };

  // B: the roster on the left with role headings, stand-by in its own column on the right; each list scrolls alone.
  body.b = function (m) {
    var h = head(m) + toolbar(m) + notes(m);
    if (m.empty || !m.raid) return h + emptyBody(m);
    var left = "";
    if (!m.roster.length) left = emptyLine("No one is on the roster yet.");
    roleGroups(m.roster).forEach(function (g) {
      left += '<div class="grole">' + ROLES[g.role] + ' <span class="cnt">' + g.rows.length + " · " + inGroupCount(g.rows) + " in group</span></div>" + g.rows.map(function (p) { return row(p, m); }).join("");
    });
    var right = m.standby.length ? m.standby.map(function (p) {
      return '<div class="sb' + (p.name === ME ? " me" : "") + '"><div class="sb1"><span class="nm" title="' + esc(p.name) + '">' + who(p.name, p.cls) + '</span><span class="rl">' + ROLE[p.role] + "</span></div>" +
        '<div class="sb2">' + stateWord(p) + '<span class="ad-sep">·</span>' + addonMark(p) + '<span class="bc">' + rowAction(p, m) + "</span></div></div>";
    }).join("") : emptyLine("No one is on stand-by.");
    return h + '<div class="cols"><div class="pane"><div class="pane-h">Roster <span class="cnt">' + m.roster.length + (m.roster.length ? " · " + inGroupCount(m.roster) + " in group" : "") + "</span></div>" +
      colHead() + '<div class="lwrap"><div class="pane-s">' + left + '</div></div></div><div class="pane sbpane"><div class="pane-h">Stand-by <span class="cnt">' + m.standby.length +
      (m.standby.length ? " · " + inGroupCount(m.standby) + " in group" : "") + '</span></div><div class="lwrap"><div class="pane-s">' + right + "</div></div></div></div>";
  };

  // C: a summary panel on the left (raid, Invite roster, counts by state and add-on), one list on the right.
  body.c = function (m) {
    var all = m.roster.concat(m.standby);
    var counts = ["in", "invited", "declined", "noanswer", "notfound", "other", "full", "out"].map(function (k) {
      var n = all.filter(function (p) { return k === "in" ? p.inGroup : p.st === k; }).length;
      return n ? '<div class="cr">' + stateWord({ st: k }) + '<span class="num">' + n + "</span></div>" : "";
    }).join("");
    var panel = '<div class="spanel"><span class="field-label">Roster of</span>' + picker(m) + '<div class="small" style="margin-top:6px">' + esc(asOf(m)) + "</div>" +
      '<div class="sp-sec sp-act">' + inviteButton(m) + reason(m) + '<div style="margin-top:10px">' + skipBox(m) + "</div></div>" +
      '<div class="sp-sec"><div class="sp-big">' + groupLine(m) + "</div>" + (m.raid && !m.empty ? counts : "") + "</div>" +
      (addonLine(m) ? '<div class="sp-sec small">' + addonLine(m) + "</div>" : "") + "</div>";
    var list;
    if (m.empty || !m.raid) list = emptyBody(m);
    else {
      list = '<div class="gcard">' + colHead() ;
      if (!m.roster.length) list += emptyLine("No one is on the roster yet.");
      roleGroups(m.roster).forEach(function (g) {
        list += '<div class="grole">' + ROLES[g.role] + ' <span class="cnt">' + g.rows.length + " · " + inGroupCount(g.rows) + " in group</span></div>" + g.rows.map(function (p) { return row(p, m); }).join("");
      });
      list += '<div class="grole">Stand-by <span class="cnt">' + m.standby.length + (m.standby.length ? " · " + inGroupCount(m.standby) + " in group" : "") + "</span></div>" +
        (m.standby.length ? m.standby.map(function (p) { return row(p, m, { role: false }); }).join("") : emptyLine("No one is on stand-by.")) + "</div>";
    }
    return head(m) + '<div class="ccols">' + panel + '<div class="clist">' + notes(m) + '<div class="lwrap"><div class="clist-s">' + list + "</div></div></div></div>";
  };

  // ── The window (design A's shell) ────────────────────────────────────
  var S, stateName;
  function shell() {
    var right = (S.m.fight ? pill("warn", "Boss fight", true) : "") + pill("officer", "Officer");
    var sec = ["Loot", "Group", "Settings"].map(function (s) {
      return s === "Group" ? '<a tabindex="0" class="sel" aria-current="page">Group</a>' : '<a class="inert" title="Shown in design A" aria-disabled="true">' + s + "</a>";
    }).join("");
    var fixed = V !== "a"; // B and C fit the window and scroll their lists; A scrolls the whole section
    return '<div class="win va v' + V + '" role="dialog" aria-label="Bureaucracy Forever">' +
      '<div class="hdr"><div class="brand"><img class="wordmark" src="' + IMG.wordmark + '" alt="Bureaucracy"></div><nav>' + sec + "</nav>" +
      '<div class="right">' + right + '<button class="xbtn" data-act="close" aria-label="Close">×</button></div></div>' +
      '<div class="content"><div class="scroll' + (fixed ? " fixed" : "") + '">' + body[V](S.m) + '</div><div class="sbar"><i></i></div></div>' + tips(S.m) + "</div>";
  }
  function render() {
    var scr = document.getElementById("screen");
    var h = '<div class="minimap"><div class="zone">Stormwind City</div></div><div class="actionbar">' + new Array(12).join("<i></i>") + "</div>" +
      '<div class="world-note">Game world (backdrop for the prototype only)</div>' +
      '<button class="mmb" data-act="mmb" aria-label="Bureaucracy Forever: open or close the window" style="background-image:url(' + IMG.logo + ')"></button>';
    if (!S.closed) h += shell();
    scr.innerHTML = h;
    var sc = scr.querySelector(".scroll:not(.fixed)") || scr.querySelector(".pane-s, .clist-s");
    scr.querySelectorAll(".pane-s, .clist-s, .scroll:not(.fixed)").forEach(function (el) { el.addEventListener("scroll", thumbs); });
    thumbs();
    return sc;
  }
  // The add-on's own scroll bars: one for the section (A), one per list (B, C).
  function thumbs() {
    var scr = document.getElementById("screen");
    var main = scr.querySelector(".content > .sbar");
    var a = scr.querySelector(".scroll:not(.fixed)");
    if (main) { if (a) place(a, main); else main.classList.add("hidden"); }
    scr.querySelectorAll(".pane-s, .clist-s").forEach(function (el) {
      var bar = el.parentNode.querySelector(":scope > .sbar");
      if (!bar) { bar = document.createElement("div"); bar.className = "sbar"; bar.innerHTML = "<i></i>"; el.parentNode.appendChild(bar); }
      place(el, bar);
    });
  }
  function place(sc, bar) {
    var ratio = sc.clientHeight / sc.scrollHeight;
    if (ratio >= 1) { bar.classList.add("hidden"); return; }
    bar.classList.remove("hidden");
    var track = bar.clientHeight, th = Math.max(24, track * ratio);
    var i = bar.querySelector("i"); i.style.height = th + "px"; i.style.top = (track - th) * (sc.scrollTop / (sc.scrollHeight - sc.clientHeight)) + "px";
  }
  function fit() {
    var k = Math.min(1, window.innerWidth / 1440);
    document.getElementById("screen").style.transform = "scale(" + k + ")";
    document.getElementById("viewport").style.height = 900 * k + "px";
  }
  function setState(name, push) {
    if (!LABELS[name]) name = "typical";
    stateName = name;
    S = { m: model(name), closed: false };
    document.getElementById("pick").value = name;
    if (push) { var u = new URL(location.href); u.searchParams.set("state", name); u.searchParams.set("theme", "default"); history.replaceState(null, "", u); }
    render();
    document.documentElement.setAttribute("data-state", name);
    document.documentElement.setAttribute("data-theme", "default");
  }
  // Clicks change the live prototype as the game would; moving to another drawn state updates the URL.
  document.addEventListener("click", function (e) {
    var t = e.target.closest("[data-act]");
    if (!S || !t || t.getAttribute("aria-disabled") === "true") { if (S && S.m.picker && !e.target.closest(".pk-wrap")) { S.m.picker = false; render(); } return; }
    var a = t.dataset.act, m = S.m;
    if (a === "close") { S.closed = true; return render(); }
    if (a === "mmb") { S.closed = !S.closed; return render(); }
    if (a === "picker") { m.picker = !m.picker; return render(); }
    if (a === "pick") {
      var v = t.dataset.val;
      if (v === "bd") return setState("pick-other", true);
      if (v === "ony") return setState("typical", true);
      m.picker = false; return render(); // Hyjal Summit: not drawn as its own state
    }
    if (a === "skip") {
      if (stateName === "typical") return setState("skip-off", true);
      if (stateName === "skip-off") return setState("typical", true);
      m.skip = !m.skip; m.button = null; S.m = derive(m); return render();
    }
    if (a === "invite-roster") {
      if (stateName === "invite-start") return setState("auto-party", true);
      inviteAll(m); return render();
    }
    if (a === "invite-one") { m.status[t.dataset.val] = "invited"; S.m = derive(m); return render(); }
    if (a === "dismiss") { m.notes = []; return render(); }
  });
  function inviteAll(m) {
    m.roster.forEach(function (p) { if (REINVITE[p.st] && !(m.skip && p.st === "declined")) m.status[p.name] = "invited"; });
    m.button = null; S.m = derive(m);
  }
  document.addEventListener("keydown", function (e) {
    if (e.key === "Escape" && S) { if (S.m.picker) S.m.picker = false; else S.closed = true; render(); }
    if ((e.key === "Enter" || e.key === " ") && e.target.matches("[data-act]")) { e.preventDefault(); e.target.click(); }
  });
  document.addEventListener("DOMContentLoaded", function () {
    var pick = document.getElementById("pick");
    pick.innerHTML = ORDER.map(function (k) { return '<option value="' + k + '">' + esc(LABELS[k]) + "</option>"; }).join("");
    pick.addEventListener("change", function () { setState(pick.value, true); });
    document.getElementById("reset").addEventListener("click", function () { setState(stateName, true); });
    window.addEventListener("resize", function () { fit(); thumbs(); });
    fit();
    var q = new URLSearchParams(location.search);
    var go = function () { setState(q.get("state") || "invite-start", false); };
    if (document.fonts && document.fonts.ready) document.fonts.ready.then(go); else go();
  });
})();
