/* Design #213 prototype (design B, the Loot section for the loot master). Sample data only: every name,
   boss, time and item below is made up for the prototype. Built on design A's toolkit and window. */
(function () {
  "use strict";
  var V = window.BF_VERSION; // "a" rows with sub-tabs, "b" list and detail, "c" one page by urgency
  var IMG = window.BF_IMG;

  // ── Sample data ──────────────────────────────────────────────────────
  var CLASS = { // the site's on-ink class colours (lib/design/class-colors.ts)
    warrior: "#C79C6E", paladin: "#F58CBA", hunter: "#ABD473", rogue: "#FFF569", priest: "#F2F2F2",
    shaman: "#3A9BE8", mage: "#69CCF0", warlock: "#9C8BD8", druid: "#FF7D0A"
  };
  var Q = { uncommon: "#1EFF00", rare: "#3A9BE8", epic: "#B866F5" };
  var P = { // name: class
    "Ashla Brightwater": "priest", "Corwin Ashdown": "warrior", "Maelis Thornbury": "druid",
    "Wilhelminaar Thistlewoode": "warlock", "Doran Fairweather": "paladin", "Tessaly Quill": "mage",
    "Brannoc Hale": "hunter", "Ivo Marchbank": "rogue", "Sefa Oakhollow": "shaman", "Hollis Grey": "warrior",
    "Rennick Vale": "rogue", "Odalys Fenwick": "priest", "Garrow Pike": "hunter", "Imelda Rook": "mage",
    "Tobin Ashgrove": "warlock", "Perrin Holt": "druid", "Liesl Marrow": "shaman", "Cassius Wren": "paladin",
    "Yara Dunmore": "mage", "Edric Stone": "warrior"
  };
  var MORE40 = [["Brigida Coldwell", "priest"], ["Aurelianthe Castellmoore", "mage"], ["Fenna Brook", "druid"], ["Osric Lark", "rogue"],
    ["Mirela Voss", "warlock"], ["Hadrian Teague", "paladin"], ["Sorcha Penhale", "hunter"], ["Wendel Crane", "shaman"], ["Ilse Harrow", "priest"],
    ["Bastien Moor", "warrior"], ["Tamsin Reed", "mage"], ["Corvin Blackbriar", "warlock"], ["Elowen Tate", "druid"], ["Jory Halloway", "rogue"],
    ["Marguerite Ashby", "paladin"], ["Silas Fennimore", "hunter"], ["Rowena Quill", "shaman"], ["Dunstan Pryce", "warrior"], ["Nell Cartwright", "priest"],
    ["Aldous Wyn", "mage"]];
  MORE40.forEach(function (p) { P[p[0]] = p[1]; });
  var NAMES20 = Object.keys(P).slice(0, 20), NAMES40 = Object.keys(P);
  var NO_ADDON = { "Garrow Pike": 1, "Edric Stone": 1, "Yara Dunmore": 1, "Osric Lark": 1, "Jory Halloway": 1, "Nell Cartwright": 1 };
  var ME = "Ashla Brightwater";
  // Items won tonight, from the sample Awards (one each).
  var WON = { "Odalys Fenwick": 1, "Sefa Oakhollow": 1, "Doran Fairweather": 1, "Tessaly Quill": 1, "Wilhelminaar Thistlewoode": 1, "Ivo Marchbank": 1, "Hollis Grey": 1 };
  function won(n) { return WON[n] || 0; }
  var COUNCIL = ["Ashla Brightwater", "Corwin Ashdown", "Maelis Thornbury", "Doran Fairweather"];

  // Tonight: Hyjal Summit (20). Boss names are sample names, not checked for WoW Forever.
  function drops() {
    return [
      { id: "seal", boss: "an", name: "Dreadlord's Seal", q: "epic", kind: "sr", who: ["Corwin Ashdown"] },
      { id: "pend1", boss: "an", name: "Rimeheart Pendant", q: "epic", copy: "Copy 1 of 2", kind: "hr", who: ["Maelis Thornbury"] },
      { id: "pend2", boss: "an", name: "Rimeheart Pendant", q: "epic", copy: "Copy 2 of 2", kind: "hr", who: ["Brannoc Hale"] },
      { id: "cloak", boss: "an", name: "Nightmare Cloak", q: "epic", kind: "hrroll", who: ["Wilhelminaar Thistlewoode", "Ivo Marchbank"] },
      { id: "gaunt", boss: "kz", name: "Doomforged Gauntlets", q: "epic", kind: "srroll", who: ["Sefa Oakhollow", "Tessaly Quill", "Doran Fairweather"] },
      { id: "band", boss: "kz", name: "Band of Endless Night", q: "epic", kind: "hr", who: ["Ashla Brightwater"] },
      { id: "brace", boss: "kz", name: "Felbark Bracers", q: "rare", kind: "open", who: [] }
    ];
  }
  function dropsCrowded() {
    return [
      { id: "o1", boss: "ony", name: "Onyxia Hide Backpack of the Brood Matriarch", q: "epic", kind: "hr", who: ["Wilhelminaar Thistlewoode"] },
      { id: "o2", boss: "ony", name: "Ring of Binding", q: "epic", copy: "Copy 1 of 3", kind: "srroll", who: ["Aurelianthe Castellmoore", "Corvin Blackbriar", "Marguerite Ashby", "Hadrian Teague", "Silas Fennimore", "Brigida Coldwell", "Tamsin Reed"] },
      { id: "o3", boss: "ony", name: "Ring of Binding", q: "epic", copy: "Copy 2 of 3", kind: "srroll", who: ["Aurelianthe Castellmoore", "Corvin Blackbriar", "Marguerite Ashby", "Hadrian Teague", "Silas Fennimore", "Brigida Coldwell", "Tamsin Reed"] },
      { id: "o4", boss: "ony", name: "Ring of Binding", q: "epic", copy: "Copy 3 of 3", kind: "srroll", who: ["Aurelianthe Castellmoore", "Corvin Blackbriar", "Marguerite Ashby", "Hadrian Teague", "Silas Fennimore", "Brigida Coldwell", "Tamsin Reed"] },
      { id: "o5", boss: "ony", name: "Head of Onyxia", q: "epic", kind: "open", who: [] },
      { id: "o6", boss: "ony", name: "Deathbringer", q: "epic", kind: "hrroll", who: ["Bastien Moor", "Dunstan Pryce", "Edric Stone"] },
      { id: "o7", boss: "ony", name: "Eskhandar's Collar", q: "epic", kind: "sr", who: ["Aurelianthe Castellmoore"] },
      { id: "o8", boss: "ony", name: "Shard of the Scale", q: "epic", kind: "open", who: [] }
    ];
  }
  // To trade: owed items, most urgent first. t: minutes left (null: unknown), st: the row's state.
  function owed(all) {
    if (S.lmNotOfficer || S.none) return [];
    if (S.crowded) return [
      { id: "x1", name: "Mantle of the Blackwing Matriarch", q: "epic", to: "Aurelianthe Castellmoore", how: "Hard reserve", boss: "Onyxia", t: 112 },
      { id: "x2", name: "Sapphiron Drape", q: "epic", to: "Wilhelminaar Thistlewoode", how: "Soft reserve, roll 93", boss: "Onyxia", t: 114 }
    ];
    var list = [
      { id: "t1", name: "Frostbound Signet", q: "epic", to: "Odalys Fenwick", how: "Hard reserve", boss: "Rage Winterchill", t: 6 },
      { id: "t2", name: "Chillwind Mantle", q: "epic", to: "Sefa Oakhollow", how: "Soft reserve, roll 87", boss: "Rage Winterchill", t: 24 },
      { id: "t3", name: "Glacial Wristwraps", q: "rare", to: "Doran Fairweather", how: "Disenchant/bank", boss: "Rage Winterchill", t: 65 },
      { id: "t4", name: "Emberwake Mantle", q: "epic", to: "Wilhelminaar Thistlewoode", how: "Loot council", boss: "Anetheron", t: 108 }
    ];
    if (all) {
      list.unshift({ id: "t0", name: "Band of the Barrow King", q: "epic", to: "Corwin Ashdown", how: "Soft reserve", boss: "Rage Winterchill", st: "expired" });
      list.push({ id: "t5", name: "Rimeheart Pendant", q: "epic", to: "Maelis Thornbury", how: "Hard reserve", boss: "Anetheron", t: 96, st: "unresolved" });
      list.push({ id: "t6", name: "Scale of the Brood", q: "rare", to: "Ivo Marchbank", how: "Open roll, roll 71", boss: "Anetheron", st: "missing" });
      list.push({ id: "t7", name: "Ashen Girdle", q: "rare", to: "Tessaly Quill", how: "Open roll, roll 61", boss: "Anetheron", st: "notrade" });
    }
    return list.filter(function (o) { return !(S.gone && S.gone[o.id]); });
  }

  // ── Small pieces (design A's toolkit) ────────────────────────────────
  function esc(s) { return String(s).replace(/[&<>"]/g, function (c) { return { "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" }[c]; }); }
  var CARET = '<svg class="caret" viewBox="0 0 8 8" aria-hidden="true"><path d="M1 2.5 4 5.5 7 2.5" fill="none" stroke="currentColor" stroke-width="1.5"/></svg>';
  var TICK = '<svg width="10" height="10" viewBox="0 0 10 10" aria-hidden="true"><path d="M1.5 5.2 4 7.5 8.5 2.5" fill="none" stroke="currentColor" stroke-width="1.6"/></svg>';
  function btn(kind, label, o) {
    o = o || {};
    var cls = "btn " + kind + (o.sm ? " sm" : "") + (o.hover ? " hover" : "") + (o.disabled ? " disabled" : "") + (o.cls ? " " + o.cls : "");
    return '<button type="button" class="' + cls + '"' + (o.disabled ? ' aria-disabled="true"' : "") + (o.title ? ' title="' + esc(o.title) + '"' : "") +
      (o.act ? ' data-act="' + o.act + '"' : "") + (o.id ? ' data-id="' + o.id + '"' : "") + (o.aria ? ' aria-label="' + esc(o.aria) + '"' : "") + ">" + (o.html || esc(label)) + (o.caret ? CARET : "") + "</button>";
  }
  function pill(tone, word, dot) { return '<span class="pill ' + tone + '">' + (dot ? '<span class="dot"></span>' : "") + esc(word) + "</span>"; }
  function check(on, label, o) {
    o = o || {};
    return '<span class="check' + (on ? " on" : "") + (o.disabled ? " disabled" : "") + '" role="checkbox" ' + (o.disabled ? 'tabindex="-1" aria-disabled="true"' : 'tabindex="0" data-act="check"') +
      ' aria-checked="' + on + '"' + (o.title ? ' title="' + esc(o.title) + '"' : "") + '><span class="box">' + (on ? '<span style="color:var(--ink-950);display:flex">' + TICK + "</span>" : "") + "</span><span>" + (o.html || esc(label)) + "</span></span>";
  }
  function toggle(on, act, label) {
    return '<span class="toggle' + (on ? " on" : "") + '" role="switch" tabindex="0" aria-checked="' + on + '" data-act="' + act + '" aria-label="' + esc(label) + '"><i></i></span><span class="toggle-word">' + (on ? "On" : "Off") + "</span>";
  }
  function who(name) { return '<span class="cls" style="color:' + CLASS[P[name]] + '">' + esc(name) + "</span>"; }
  function cicon(name) { return '<span class="cicon" title="game class icon (stand-in)" style="background:' + CLASS[P[name]] + '"></span>'; }
  function item(name, q) { return '<span class="item"><span class="ic" style="border-color:' + Q[q] + '"></span><span style="color:' + Q[q] + '">' + esc(name) + "</span></span>"; }
  function empty(title, text, action) {
    return '<div class="empty"><img src="' + IMG.mark + '" alt=""><div class="t">' + esc(title) + '</div><div class="d">' + esc(text) + "</div>" + (action || "") + "</div>";
  }
  function note(tone, html, action) { return '<div class="note ' + tone + '"><div style="flex:1">' + html + "</div>" + (action || "") + "</div>"; }
  function menu(items, style) {
    return '<div class="menu" role="menu" style="' + (style || "") + '">' + items.map(function (m) {
      if (m === "-") return '<div class="sep"></div>';
      return '<div class="mi' + (m.sel ? " sel" : "") + (m.hover ? " hover" : "") + (m.dis ? " dis" : "") + '" role="menuitem"' +
        (m.dis ? ' aria-disabled="true"' : ' tabindex="0" data-act="' + (m.act || "menu-pick") + '" data-id="' + (m.id || S.sel || "") + '"') + '><span class="tk">' + (m.sel ? TICK : "") + "</span>" +
        (m.html || esc(m.t)) + (m.sub ? '<span class="sub">' + esc(m.sub) + "</span>" : "") + "</div>";
    }).join("") + "</div>";
  }
  function tip(t1, t2, t3, style) {
    return '<div class="tip" style="' + style + '"><div class="t1">' + esc(t1) + '</div><div class="t2">' + esc(t2) + "</div>" + (t3 ? '<div class="t3">' + esc(t3) + "</div>" : "") + "</div>";
  }
  function names(list) {
    var h = list.map(who);
    if (h.length < 2) return h.join("");
    return h.slice(0, -1).join(", ") + " and " + h[h.length - 1];
  }
  function first(name) { return name.split(" ")[0]; }

  // ── The state model ──────────────────────────────────────────────────
  // tab: drops | trade | awards | reserves. sel: the drop or owed item opened (rows) or chosen (B's detail).
  var STATES = {
    "drops":            { tab: "drops", label: "Drops waiting for an award" },
    "take-all-corpse":  { tab: "drops", corpse: "button", label: "At the corpse: Take all by click (automatic Take all off)" },
    "take-all-done":    { tab: "drops", justTook: true, chat: "took", label: "Take all done: the window opened by itself" },
    "take-all-failed":  { tab: "drops", corpse: "failed", chat: "failed", label: "Take all: bags full, 2 items left on the corpse" },
    "loot-by-hand":     { tab: "drops", byHand: true, corpse: "byhand", label: "Master loot off: the loot master loots by hand" },
    "roll-called":      { tab: "drops", sel: "gaunt", roll: "called", chat: "rollcall", label: "Roll-off called, rolls arriving" },
    "roll-done":        { tab: "drops", sel: "gaunt", roll: "done", label: "Roll-off: everyone rolled, award the highest" },
    "roll-tie":         { tab: "drops", sel: "gaunt", roll: "tie", label: "Roll-off: a tie, re-roll it" },
    "roll-hidden":      { tab: "drops", sel: "gaunt", roll: "hidden", label: "Roll-off: rolls hidden by a boss fight" },
    "council":          { tab: "drops", sel: "cloak", council: true, label: "Loot council: who wants it, the votes, the award" },
    "more-menu":        { tab: "drops", sel: "seal", menu: "more", label: "A copy's other choices (menu open)" },
    "award-menu":       { tab: "drops", sel: "brace", menu: "someone", label: "Award to someone else: the group, by who was at the kill" },
    "eligibility-unknown": { tab: "drops", sel: "seal", elig: true, label: "The group at a kill not fully recorded" },
    "unresolved":       { tab: "drops", sel: "pend1", unresolved: true, label: "Two copies the add-on can't tell apart" },
    "boss-fight":       { tab: "drops", fight: true, label: "Held during a boss fight" },
    "practice":         { tab: "drops", practice: true, label: "Practice mode" },
    "no-snapshot":      { tab: "drops", noSnap: true, label: "Loot master with no reserves loaded" },
    "officer-view":     { tab: "drops", viewer: true, label: "Another officer's view (read-only)" },
    "lm-not-officer":   { tab: "drops", viewer: true, lmNotOfficer: true, label: "Officer's view: the loot master isn't an officer" },
    "crowded":          { tab: "drops", crowded: true, label: "Onyxia's Lair, 40 players: the most content" },
    "empty":            { tab: "drops", none: true, label: "No loot yet tonight (design A's empty state)" },
    "to-trade":         { tab: "trade", all: true, label: "To trade: every kind of row" },
    "to-trade-menu":    { tab: "trade", sel: "t2", menu: "else", label: "To trade: give to someone else (menu open)" },
    "trade-placed":     { tab: "trade", closed: true, trade: "placed", label: "Trading: the add-on placed the items" },
    "trade-by-hand":    { tab: "trade", closed: true, trade: "byhand", label: "Trading: items to place by hand" },
    "trade-wrong":      { tab: "trade", closed: true, trade: "wrong", label: "Trading: the wrong person" },
    "reminder":         { tab: "trade", closed: true, notice: "reminder", label: "Reminder: trade time running low" },
    "minimap-count":    { tab: "trade", closed: true, mmHover: true, label: "Window closed: the minimap count" },
    "awards":           { tab: "awards", label: "Awards: tonight's history" },
    "reserves":         { tab: "reserves", label: "Reserves for the selected raid" },
    "start-question":   { tab: "drops", none: true, closed: true, notice: "start", label: "Raid question with the council picker" },
    "start-not-guild":  { tab: "drops", none: true, closed: true, notice: "start", startPick: "off", label: "Raid question: not a guild run picked" },
    "council-change":   { tab: "drops", crowded: true, notice: "council", label: "Changing the council mid-raid (40 players)" },
    "handout-question": { tab: "awards", notice: "handout", label: "Hand-out question (from the game's loot menu)" },
    "notice-handover":  { tab: "drops", notice: "handover", label: "Notice: you're now the loot master" },
    "notice-gone":      { tab: "drops", none: true, notice: "gone", label: "Notice: the selected raid has left the list" },
    "settings-loot":    { sec: "settings", label: "Settings: Take all and opening the window" },
    // Reloading for newer reserves (#289, #290, #291): always a click, never automatic. Later silences that raid and reason for the session.
    "reload-lock":      { tab: "drops", closed: true, notice: "reload", reload: "lock", label: "Reload: reserves locked since you loaded them" },
    "reload-lock-paste": { tab: "drops", closed: true, notice: "reload", reload: "lock", pasted: true, label: "Reserves locked, pasted (no helper)" },
    "reload-same":      { tab: "drops", closed: true, notice: "reload", reload: "same", label: "Reload brought nothing newer" },
    "reload-other-raid": { tab: "drops", closed: true, notice: "reload", reload: "other", label: "Reload: another officer's raid isn't loaded" },
    "reload-other-raid-paste": { tab: "drops", closed: true, notice: "reload", reload: "other", pasted: true, label: "Another officer's raid isn't loaded (no helper)" },
    "reload-unsafe":    { tab: "drops", closed: true, corpse: "byhand", notice: "reload", reload: "lock", unsafe: "loot", label: "Reload clicked with the loot window open" },
    "reload-unsafe-combat": { tab: "drops", closed: true, notice: "reload", reload: "lock", unsafe: "combat", label: "Reload clicked in combat" },
    "reload-unsafe-takeall": { tab: "drops", closed: true, notice: "reload", reload: "lock", unsafe: "takeall", label: "Reload clicked while Take all runs" },
    "reload-unsafe-roll": { tab: "drops", closed: true, notice: "reload", reload: "lock", unsafe: "roll", chat: "rollcall", label: "Reload clicked while a roll-off reads rolls" },
    "reload-unsafe-trade": { tab: "trade", closed: true, trade: "placed", notice: "reload", reload: "other", unsafe: "trade", label: "Reload clicked with the trade window open" },
    "reload-type":      { tab: "drops", closed: true, notice: "reload", reload: "lock", typeIt: true, label: "Reload can't work from a click: type /reload" },
    "start-question-pasted": { tab: "drops", none: true, closed: true, notice: "start", pasted: true, label: "Raid question: reserves pasted, no helper" },
    "settings-connection": { sec: "settings", label: "Settings: Site connection with Reload" },
    "settings-connection-unsafe": { sec: "settings", fight: true, unsafe: "fight", label: "Settings: Reload clicked in a boss fight" },
    "settings-connection-paste": { sec: "settings", pasted: true, label: "Settings: Site connection, pasted (no helper)" }
  };
  var S, stateName;

  // ── Loot content: shared parts ───────────────────────────────────────
  function run() { return S.crowded ? { raid: "Onyxia's Lair", start: "Thu 11 Dec 20:00" } : { raid: "Hyjal Summit", start: "Thu 11 Dec 20:00" }; }
  function head() {
    var lm = S.viewer ? (S.lmNotOfficer ? who("Brannoc Hale") + " (not an officer)" : who("Corwin Ashdown")) : who(ME) + " (you)";
    return '<div class="sect-head"><div>' + (S.noSnap ? "" : '<div class="eyebrow">' + esc(run().raid) + "</div>") + '<h1 class="h1">Loot</h1></div>' +
      '<div class="run-meta">' + (S.noSnap ? "" : "<div>" + run().start + " · chosen by " + who("Corwin Ashdown") + "</div>") + "<div>Loot master: " + lm + "</div></div></div>";
  }
  function isLM() { return !S.viewer; }
  function banners() {
    var h = "";
    if (S.fight) h += note("warn", '<span class="w">Boss fight.</span> Awards you make now are announced in raid chat when it ends, and items you send to the loot council reach it then. Roll-offs wait for the end of the fight.');
    if (S.practice) h += note("warn", '<span class="w">Practice mode.</span> Reserves are made up from your group. Nothing is recorded, announced or sent to the site.', btn("quiet", "Turn off", { sm: true, act: "practice-off" }));
    if (S.noSnap) h += note("info", "No reserves are loaded, so every item is an open roll and awards stay on this computer: they aren't sent to the other officers or the site. Load the raid's reserves in Settings to send them.");
    if (S.lmNotOfficer) h += note("warn", '<span class="w">' + "Brannoc Hale is the loot master but isn't an officer.</span> Their awards aren't recorded or sent to the site. Ask the raid leader to make an officer the loot master.");
    else if (S.viewer) h += note("info", "Corwin Ashdown is the loot master. You see what they see; only they can award.");
    if (V === "c") return h;
    h += takeNotes();
    return h;
  }
  // What Take all just did. Version C shows it at the top of To award, where those drops are.
  function takeNotes() {
    var h = "";
    if (S.byHand) h += note("info", "Master loot is off, so Take all can't run. Loot the items yourself: each shows here once it's in your bags, ready to award.");
    if (S.justTook) h += note("info", "Took 3 items from Kaz'rogal. Award them here, or close this window and award them later.", btn("quiet", "OK", { sm: true, act: "dismiss" }));
    if (S.corpse === "failed") h += note("stop", "Took 1 of 3 items from Kaz'rogal. 2 are still on the corpse: your bags are full. Make room, then choose Take all again.");
    return h;
  }
  function counts() {
    var l = dropList();
    return { drops: typeof l === "string" || S.lmNotOfficer ? 0 : l.length, trade: owed(S.all).length };
  }
  function tabs() {
    var nDrops = counts().drops, nTrade = counts().trade;
    var list = V === "c"
      ? [["drops", "Tonight", nDrops + nTrade, nTrade ? true : false], ["awards", "Awards"], ["reserves", "Reserves"]]
      : [["drops", "Drops", nDrops], ["trade", "To trade", nTrade, true], ["awards", "Awards"], ["reserves", "Reserves"]];
    var cur = V === "c" && S.tab === "trade" ? "drops" : S.tab;
    var segs = '<span class="seg" role="tablist">' + list.map(function (t) {
      return '<button type="button" role="tab" aria-selected="' + (cur === t[0]) + '" class="' + (cur === t[0] ? "sel" : "") + '" data-tab="' + t[0] + '">' + t[1] +
        (t[2] != null ? '<span class="n' + (t[3] && t[2] && t[0] !== "drops" ? " due" : "") + '">' + t[2] + "</span>" : "") + "</button>";
    }).join("") + "</span>";
    var right = "";
    if (!S.noSnap) right = '<span class="council-line">Council: <b>' + (S.crowded ? 5 : 4) + "</b></span>" + btn("quiet", "Change", { sm: true, act: "council-open", disabled: !isLM(), title: isLM() ? "" : "Only the loot master can change the council." });
    return '<div class="subnav">' + segs + '<div class="right">' + right + "</div></div>";
  }

  // What each copy's answer says, and its main action.
  function answer(d) {
    if (d.done) return { text: d.done, primary: null };
    if (S.noSnap && d.kind !== "open") d = { kind: "open", who: [] };
    var k = d.kind, w = d.who;
    if (S.unresolved && (d.id === "pend1" || d.id === "pend2")) return { text: "The add-on can't tell the two copies apart. Pick one.", primary: "Pick the copy", act: "pick" };
    if (k === "hr") return { text: "Hard reserve: " + who(w[0]) + ". Award?", primary: "Award", act: "award" };
    if (k === "sr") return { text: "Soft reserve: " + who(w[0]) + ". Award?", primary: "Award", act: "award" };
    if (k === "hrroll") return { text: "Hard reserve roll-off: " + names(w) + ".", primary: "Start roll-off", act: "roll" };
    if (k === "srroll") return { text: "Soft reserve roll-off: " + (w.length > 3 ? names(w.slice(0, 2)) + " and " + (w.length - 2) + " more" : names(w)) + ".", primary: "Start roll-off", act: "roll" };
    return { text: "Nobody reserved it. Open roll?", primary: "Start open roll", act: "roll" };
  }
  function rollState(d) {
    if (d.id !== "gaunt" || !S.roll) return null;
    return S.roll;
  }
  // The live answer, once a roll-off runs or the council has it.
  function liveAnswer(d) {
    var r = rollState(d);
    if (r === "called") return { text: "Roll-off called at 21:52: 2 of 3 have rolled.", primary: "Award to " + first("Sefa Oakhollow"), act: "award", tone: "" };
    if (r === "done") return { text: "Everyone rolled. Highest: " + who("Sefa Oakhollow") + ", 87.", primary: "Award to " + first("Sefa Oakhollow"), act: "award" };
    if (r === "tie") return { text: "A tie at 87: " + who("Sefa Oakhollow") + " and " + who("Doran Fairweather") + ".", primary: "Re-roll the tie", act: "reroll" };
    if (r === "hidden") return { text: "The boss fight hid these rolls. Type them in as chat showed them.", primary: "Award to " + first("Sefa Oakhollow"), act: "award" };
    if (S.council && d.id === "cloak") return { text: "With the loot council: 3 want it, 3 of 4 voted.", primary: "Award to " + first("Wilhelminaar Thistlewoode"), act: "award" };
    return answer(d);
  }
  function pills(d) {
    var h = "";
    if (S.noSnap) return d.copy ? '<span class="tag">' + d.copy + "</span>" : "";
    if (d.kind === "hr" || d.kind === "hrroll") h += pill("hr", "HR");
    if (d.kind === "sr" || d.kind === "srroll") h += pill("sr", "SR");
    if (d.copy) h += '<span class="tag">' + d.copy + "</span>";
    if (rollState(d)) h += pill(S.roll === "tie" ? "warn" : S.roll === "hidden" ? "warn" : "neutral", S.roll === "called" ? "Rolling" : S.roll === "tie" ? "Tie" : S.roll === "hidden" ? "Rolls hidden" : "Rolled", true);
    if (S.council && d.id === "cloak") h += pill("council", "Loot council");
    if (S.elig && d.boss === "an") h += pill("warn", "Group not fully known", true);
    if (S.unresolved && (d.id === "pend1" || d.id === "pend2")) h += pill("warn", "Which copy?", true);
    return h;
  }
  // The actions: the main one, then Loot council and Disenchant/bank, then the other choices.
  function actions(d, wide) {
    var a = liveAnswer(d), dis = !isLM(), reason = "Only the loot master can award.";
    var h = "";
    if (S.fight && a.act === "roll") { a = { primary: a.primary, act: a.act, fightDis: true }; }
    if (a.primary) h += btn("primary", a.primary, { sm: true, act: a.act, id: d.id, disabled: dis || a.fightDis, title: dis ? reason : a.fightDis ? "Rolls are hidden in a boss fight. Start it when the fight ends." : "" });
    var inCouncil = S.council && d.id === "cloak";
    if (!inCouncil && !rollState(d)) {
      h += btn("secondary", "Loot council", { sm: true, act: "council", id: d.id, disabled: dis || S.noSnap || S.practice, title: dis ? reason : S.noSnap ? "Needs reserves loaded: the council is chosen with the raid." : S.practice ? "Not in practice mode: nothing is sent to the council." : "" });
      h += btn("secondary", "Disenchant/bank", { sm: true, act: "db", id: d.id, disabled: dis, title: dis ? reason : "Award to the raid's disenchant/bank pick, Doran Fairweather." });
    }
    h += btn("quiet", "", { sm: true, cls: "more", act: "more", id: d.id, html: CARET, aria: "More choices for " + d.name, disabled: dis, title: dis ? reason : "More choices" });
    // A menu opens downward, or upward from the last rows so the list doesn't cut it off.
    var list = dropList(), up = !wide && typeof list !== "string" && list.indexOf(list.filter(function (x) { return x.id === d.id; })[0]) >= list.length - 2;
    var at = up ? "right:0;bottom:28px" : "right:0;top:28px";
    if (S.menu === "more" && S.sel === d.id) h += menu([{ t: "Award to someone else", act: "someone", id: d.id }, { t: "Start an open roll instead" }, "-", { t: "Leave it for now", sub: "stays in Drops" }], at);
    if (S.menu === "someone" && S.sel === d.id) h += awardMenu(at, wide); // B's detail pane: a shorter list that scrolls, so the window doesn't cut it off
    return h;
  }
  function awardMenu(at, wide) {
    var kill = ["Corwin Ashdown", "Doran Fairweather", "Hollis Grey", "Ivo Marchbank", "Maelis Thornbury", "Sefa Oakhollow", "Wilhelminaar Thistlewoode"];
    return menu([{ t: "Award to: who was at the kill", dis: true }].concat(kill.map(function (n, i) {
      return { html: who(n), sub: n === "Ivo Marchbank" ? "SR" : "", hover: i === 1 };
    })).concat(["-", { t: "Rennick Vale", sub: "not at the kill", dis: true }, { t: "Garrow Pike", sub: "not at the kill", dis: true }]), at + ";min-width:280px;" + (wide ? "max-height:180px;overflow-y:auto;scrollbar-width:thin;scrollbar-color:var(--line-strong) transparent" : "max-height:300px;overflow:hidden"));
  }
  // The part that opens inside a row: the roll-off or the council's answers.
  function rollInset(d) {
    var r = rollState(d);
    if (!r) return "";
    var rows = [["Sefa Oakhollow", 87], ["Tessaly Quill", 42], ["Doran Fairweather", null]];
    if (r === "done") rows[2][1] = 64;
    if (r === "tie") rows[2][1] = 87;
    var h = '<div class="inset"><div class="ih"><b>Soft reserve roll-off</b> · called in raid chat at 21:52' + (r === "tie" ? " · tie re-rolls only the tied players" : "") + "</div>";
    if (r === "hidden") {
      h += '<table class="mini"><thead><tr><th>Player</th><th class="r">Roll</th></tr></thead><tbody>' +
        rows.map(function (x, i) { return "<tr" + (i === 0 ? ' class="top"' : "") + "><td>" + cicon(x[0]) + who(x[0]) + '</td><td class="r"><span class="rollin' + (i === 2 ? " ph focus" : "") + '">' + (i === 0 ? "87" : i === 1 ? "42" : "") + "</span></td></tr>"; }).join("") +
        '</tbody></table><div class="ia"><span class="small">Chat showed the rolls as hidden in the fight. Type each one in; the highest is chosen. A roll you leave empty counts as not rolled.</span></div></div>';
      return h;
    }
    rows.sort(function (a, b) { return (b[1] || -1) - (a[1] || -1); });
    h += '<table class="mini"><thead><tr><th>Player</th><th>Reserve</th><th class="r">Roll</th><th class="r">Won tonight</th></tr></thead><tbody>' +
      rows.map(function (x, i) {
        var top = x[1] === 87;
        return "<tr" + (top ? ' class="top"' : x[1] == null ? ' class="wait"' : "") + "><td>" + cicon(x[0]) + who(x[0]) + "</td><td>" + pill("sr", "SR") + '</td><td class="r">' + (x[1] == null ? "Not rolled yet" : x[1]) + '</td><td class="r">' + won(x[0]) + "</td></tr>";
      }).join("") + "</tbody></table>";
    h += '<div class="ia"><span class="small">' + (r === "called" ? "Rolls show as they arrive. You can award before everyone has rolled." : r === "tie" ? "Re-roll posts a new call for the two tied players only." : "Award goes to the highest roll. Pick another name in the table to award them instead.") + "</span>" +
      btn("quiet", "Call again", { sm: true }) + btn("quiet", "Stop", { sm: true }) + "</div></div>";
    return h;
  }
  function councilInset(d) {
    if (!(S.council && d.id === "cloak")) return "";
    var narrow = V === "b"; // B's detail pane is narrower: what they wear now moves under the name
    var rows = [
      ["Wilhelminaar Thistlewoode", "Shroud of Dusk", 1, "HR", ["Ashla (you)", "Corwin"]],
      ["Ivo Marchbank", "Tattered Cape", 1, "HR", ["Maelis"]],
      ["Tessaly Quill", "Cloak of the Magi", 1, "–", []]
    ];
    var h = '<div class="inset"><div class="ih"><b>Loot council</b><span>sent at 21:55 · 3 want it, 9 passed, 8 haven\'t answered (3 without the add-on) · votes: 3 of 4</span></div>' +
      '<table class="mini"><thead><tr><th>Wants it</th>' + (narrow ? "" : '<th>Wears now</th><th class="r">Won tonight</th>') + (narrow ? "" : '<th>Reserve</th>') + '<th>Votes</th><th></th></tr></thead><tbody>' +
      rows.map(function (x, i) {
        return "<tr" + (i === 0 ? ' class="top"' : "") + "><td>" + cicon(x[0]) + who(x[0]) + (narrow ? (x[3] === "HR" ? " " + pill("hr", "HR") : "") + '<div class="wear" style="margin-left:20px">Wears ' + x[1] + " · won " + x[2] + " tonight</div></td><td>" : '</td><td><span class="wear">' + x[1] + '</span></td><td class="r">' + x[2] + "</td><td>" + (x[3] === "HR" ? pill("hr", "HR") : '<span class="small">None</span>') + "</td><td>") +
          '<span class="num" style="color:var(--fg);font-weight:600;margin-right:6px">' + x[4].length + '</span><span class="votes">' + x[4].map(function (v) { return '<span class="vote' + (/you/.test(v) ? " me" : "") + '">' + v + "</span>"; }).join("") + "</span></td><td>" +
          (i === 0 ? '<span class="small">Your vote</span>' : btn("quiet", "Vote", { sm: true })) + "</td></tr>";
      }).join("") + "</tbody></table>" +
      '<div class="ia"><span class="small">Doran hasn\'t voted. Votes are open to the council. You award: usually the most votes, and a tie is your call.</span>' + btn("quiet", "Add someone by hand", { sm: true }) + btn("quiet", "Take it back", { sm: true }) + "</div></div>";
    return h;
  }
  function eligInset(d) {
    if (!(S.elig && d.id === "seal")) return "";
    return '<div class="inset"><div class="ih"><b>The group at Anetheron isn\'t fully known.</b></div><p class="small" style="color:var(--fg-2)">The add-on recorded 18 of 20 players at the kill (2 were out of range). The game only lets you trade this to someone who was there. If the trade is refused, award it again to someone else.</p></div>';
  }
  function unresolvedInset(d) {
    if (!(S.unresolved && d.id === "pend1")) return "";
    return '<div class="inset"><div class="ih"><b>Which Rimeheart Pendant is copy 1?</b></div><div style="display:flex;gap:8px">' +
      btn("secondary", "Bag 1, slot 4", { sm: true }) + btn("secondary", "Bag 3, slot 12", { sm: true }) + '</div><p class="small" style="margin-top:8px">Both are the same item; picking one tells the add-on which copy goes to whom. The other copy is then copy 2.</p></div>';
  }
  function insets(d) { return rollInset(d) + councilInset(d) + eligInset(d) + unresolvedInset(d); }

  function dropList() {
    if (S.none) return empty("No loot yet tonight", "Loot a boss and its drops show here, each with who should get it.");
    var list = S.crowded ? dropsCrowded() : drops();
    if (S.corpse === "failed" || S.byHand) list = list.filter(function (d) { return d.boss === "an" || d.id === "gaunt"; });
    return list.filter(function (d) { return !(S.gone && S.gone[d.id]); });
  }
  // A copy as a row (versions A and C).
  function dropRow(d) {
    var a = liveAnswer(d), open = S.sel === d.id && (rollState(d) || S.council || S.elig || S.unresolved);
    var tone = (S.elig && d.id === "seal") || (S.unresolved && d.id === "pend1") || S.roll === "tie" && d.id === "gaunt" || S.roll === "hidden" && d.id === "gaunt" ? " warnrow" : "";
    return '<div class="lrow' + tone + '"><div class="main"><div class="what"><div class="l1">' + item(d.name, d.q) + pills(d) + '</div><div class="l2">' + a.text + '</div></div><div class="acts">' + actions(d) + "</div></div>" +
      (open ? insets(d) : "") + "</div>";
  }
  function dropsRows() {
    var list = dropList();
    if (typeof list === "string") return list;
    // One list, oldest drop first: which boss dropped an item doesn't change what to do with it (Robert, 2026-12-11).
    return '<div class="list">' + list.map(dropRow).join("") + "</div>";
  }

  // To trade.
  function tl(o) {
    if (o.st === "expired") return '<span class="tl stop">Ran out</span>';
    if (o.st === "missing") return '<span class="tl none">Unknown</span>';
    if (o.st === "notrade") return '<span class="tl none">Can\'t trade</span>';
    var t = o.t, txt = t >= 60 ? Math.floor(t / 60) + " h " + (t % 60 < 10 ? "0" : "") + (t % 60) + " min" : t + " min";
    return '<span class="tl' + (t < 10 ? " stop" : t < 30 ? " warn" : "") + '">' + txt + "</span>";
  }
  function owedLine(o) {
    if (o.st === "expired") return "Trade time ran out, so " + who(o.to) + " can't receive it now.";
    if (o.st === "missing") return "Its trade time couldn't be read from the item. Trade it soon.";
    if (o.st === "notrade") return "This copy has no trade time: the game won't let you trade it.";
    if (o.st === "unresolved") return "You hold 2 of these. Pick which copy is " + first(o.to) + "'s before you trade.";
    return S.noSnap ? "Open roll" : o.how;
  }
  function owedActs(o) {
    var dis = !isLM(), r = "Only the loot master can change awards.";
    var h = "";
    if (o.st === "unresolved") h += btn("secondary", "Pick the copy", { sm: true, disabled: dis, title: dis ? r : "" });
    h += btn("quiet", "Handed over", { sm: true, act: "done", id: o.id, disabled: dis, title: dis ? r : "Mark it given, when it reached " + first(o.to) + " some other way." });
    h += btn("quiet", o.st === "expired" || o.st === "notrade" ? "Undo award" : "Undo", { sm: true, act: "done", id: o.id, disabled: dis, title: dis ? r : "Take the award back: posts an undo line in raid chat; the item stays with you." });
    h += btn("quiet", "", { sm: true, cls: "more", act: "else", id: o.id, html: CARET, aria: "More choices for " + o.name, disabled: dis, title: dis ? r : "More choices" });
    if (S.menu === "else" && S.sel === o.id) h += menu([{ t: "Give to someone else", dis: true }, { html: who("Doran Fairweather"), sub: "rolled 64", hover: true }, { html: who("Tessaly Quill"), sub: "rolled 42" }, "-",
      { html: who("Corwin Ashdown") }, { html: who("Hollis Grey") }, { html: who("Ivo Marchbank") }, { t: "Everyone at the kill…" }], "right:0;top:28px;min-width:260px");
    return h;
  }
  function owedRow(o) {
    var tone = o.st === "expired" || (o.t != null && o.t < 10 && !o.st) ? " stoprow" : (o.t != null && o.t < 30 && !o.st) || o.st === "unresolved" ? " warnrow" : "";
    var placed = S.trade && o.to === "Odalys Fenwick";
    return '<div class="lrow' + tone + '"><div class="main"><div class="what"><div class="l1"><span class="strong" style="font:500 13px var(--ui)">Trade</span>' + item(o.name, o.q) +
      '<span class="strong" style="font:500 13px var(--ui)">to</span>' + who(o.to) + (o.st === "unresolved" ? pill("warn", "Which copy?", true) : "") + '</div><div class="l2">' + owedLine(o) + "</div></div>" +
      '<div class="tlcol">' + tl(o) + '<div class="small">' + (o.st ? "" : "left") + "</div></div>" + '<div class="acts">' + owedActs(o) + "</div></div></div>";
  }
  function tradeHint() {
    return '<p class="small" style="margin:0 0 10px">Open a trade with the winner (right-click their portrait, Trade): the add-on puts their items in, and you both click Trade. Reminders come at 30 and 10 minutes left.</p>';
  }
  function owedRows() {
    var list = owed(S.all);
    return tradeHint() + '<div class="list">' + list.map(owedRow).join("") + "</div>";
  }

  // Awards: tonight's history, by boss, with everything the old Awards tab offered.
  function awardsBody() {
    var rows = {
      "Rage Winterchill": [
        ["20:44", "Frostbound Signet", "epic", "Odalys Fenwick", "HR", "", "trade"],
        ["20:45", "Chillwind Mantle", "epic", "Sefa Oakhollow", "SR", "87", "trade"],
        ["20:46", "Glacial Wristwraps", "rare", "Doran Fairweather", "D/B", "", "trade"],
        ["20:47", "Ashen Girdle", "rare", "Tessaly Quill", "Open roll", "61", "given"],
        ["20:48", "Vambraces of the Frozen Vale", "rare", "", "", "", "winner"]
      ],
      "Anetheron": [
        ["21:14", "Emberwake Mantle", "epic", "Wilhelminaar Thistlewoode", "Loot council", "", "trade"],
        ["21:15", "Scale of the Brood", "rare", "Ivo Marchbank", "Open roll", "71", "notconf"],
        ["21:20", "Gloves of the Dread Pact", "epic", "Hollis Grey", "", "", "answer"]
      ]
    };
    var how = function (h) { return h === "HR" ? pill("hr", "HR") : h === "SR" ? pill("sr", "SR") : h === "D/B" ? '<span class="tag">Disenchant/bank</span>' : h === "Loot council" ? pill("council", "Loot council") : esc(h); };
    var status = function (s) {
      return s === "trade" ? pill("warn", "To trade", true) : s === "given" ? pill("ok", "Handed over", true) : s === "notconf" ? pill("warn", "Not confirmed", true) : s === "winner" ? pill("warn", "Needs a winner", true) : pill("warn", "Needs an answer", true);
    };
    var acts = function (r) {
      var dis = !isLM(), t = dis ? "Only the loot master can change awards." : "";
      if (r[6] === "notconf") return "";
      if (r[6] === "winner") return btn("secondary", "Pick winner", { sm: true, disabled: dis, title: t });
      if (r[6] === "answer") return btn("secondary", "Answer", { sm: true, act: "answer", disabled: dis, title: t });
      return btn("quiet", "Undo", { sm: true, disabled: dis, title: t });
    };
    var h = "";
    Object.keys(rows).forEach(function (b) {
      h += '<div class="boss"><div class="boss-head"><span class="bn">' + b + '</span><span class="bm">' + rows[b].length + " awards</span></div>" +
        '<div class="tbl-wrap"><table class="tbl" style="table-layout:fixed"><colgroup><col style="width:56px"><col><col style="width:196px"><col style="width:128px"><col style="width:44px"><col style="width:132px"><col style="width:104px"></colgroup><thead><tr><th>Time</th><th>Item</th><th>Winner</th><th>How</th><th class="r">Roll</th><th>Status</th><th></th></tr></thead><tbody>' +
        rows[b].map(function (r) {
          var winner = r[6] === "winner" ? '<span class="small">Undone after it left the corpse</span>' : r[6] === "answer" ? who(r[3]) + ' <span class="small">· loot menu</span>' : who(r[3]);
          return "<tr" + (r[6] === "notconf" ? ' class="notconf"' : "") + '><td class="num">' + r[0] + "</td><td>" + item(r[1], r[2]) + "</td><td>" + winner + "</td><td>" + how(r[4]) + '</td><td class="r">' + (r[5] || "–") + "</td><td>" + status(r[6]) +
            '</td><td style="text-align:right">' + acts(r) + "</td></tr>" +
            // Not confirmed: the game didn't confirm the hand-out, so the loot master gets the pop-up's three choices under it.
            (r[6] === "notconf" ? '<tr class="sub"><td></td><td colspan="6"><div style="display:flex;align-items:center;gap:8px"><span class="small" style="flex:1">The game didn\'t confirm ' + first(r[3]) + ' got it.</span>' +
              ["Try again", "Someone else", "Not handed out"].map(function (b) { return btn("quiet", b, { sm: true, disabled: !isLM(), title: isLM() ? "" : "Only the loot master can change awards." }); }).join("") + "</div></td></tr>" : "");
        }).join("") + "</tbody></table></div></div>";
    });
    return '<p class="small" style="margin:0 0 10px">Every award for ' + esc(run().raid) + " tonight, sent to the other officers and, through the helper, to the site.</p>" + h;
  }
  function reservesBody() {
    // Matches Drops, To trade and Awards: who reserved what.
    var HR = { "Ashla Brightwater": "Band of Endless Night", "Maelis Thornbury": "Rimeheart Pendant", "Brannoc Hale": "Rimeheart Pendant",
      "Wilhelminaar Thistlewoode": "Nightmare Cloak", "Ivo Marchbank": "Nightmare Cloak", "Odalys Fenwick": "Frostbound Signet", "Hollis Grey": "Gloves of the Dread Pact" };
    var SR = { "Corwin Ashdown": ["Dreadlord's Seal"], "Sefa Oakhollow": ["Chillwind Mantle", "Doomforged Gauntlets"],
      "Tessaly Quill": ["Doomforged Gauntlets"], "Doran Fairweather": ["Doomforged Gauntlets"] };
    var list = NAMES20.map(function (n) { return [n, HR[n] || "", SR[n] || [], won(n)]; });
    return '<div style="display:flex;align-items:center;gap:8px;margin-bottom:10px"><span class="small" style="flex:1">' + esc(run().raid) + "'s reserves from the site, read at 19:42. Won items are marked.</span>" +
      '<span class="picker" style="min-width:160px">All players' + CARET + "</span></div>" +
      '<div class="tbl-wrap"><table class="tbl"><thead><tr><th>Player</th><th>Hard reserve</th><th>Soft reserves</th><th class="r">Won tonight</th></tr></thead><tbody>' +
      list.map(function (r) {
        var got = { "Odalys Fenwick": "Frostbound Signet", "Sefa Oakhollow": "Chillwind Mantle", "Hollis Grey": "Gloves of the Dread Pact" }[r[0]] || "";
        var mark = function (s) { return s === got ? '<span style="color:var(--fg-3)">' + esc(s) + " (won)</span>" : esc(s); };
        return "<tr><td>" + cicon(r[0]) + who(r[0]) + "</td><td>" + (r[1] ? pill("hr", "HR") + " " + mark(r[1]) : '<span class="small">None</span>') + "</td><td>" +
          (r[2].length ? r[2].map(function (s) { return pill("sr", "SR") + " " + mark(s); }).join(" &nbsp;") : '<span class="small">None</span>') +
          '</td><td class="r">' + r[3] + "</td></tr>";
      }).join("") + "</tbody></table></div>";
  }

  // ── Version B: list and detail ───────────────────────────────────────
  function listItem(d, owedItem, selId) {
    var sel = d.id === selId;
    var l2 = owedItem ? tl(d) + " · " + who(d.to) : (function () { var a = liveAnswer(d); return a.text.replace(/<[^>]+>/g, ""); })();
    return '<div class="lrow' + (sel ? " sel" : "") + '" data-pick="' + d.id + '" tabindex="0"><div class="main"><div class="what"><div class="l1">' + item(d.name, d.q) + (owedItem ? "" : (d.copy ? '<span class="tag">' + d.copy.replace("Copy ", "") + "</span>" : "")) +
      '</div><div class="l2">' + (owedItem ? l2 : esc(l2)) + "</div></div>" + (!owedItem && pillShort(d) ? pillShort(d) : "") + "</div></div>";
  }
  function pillShort(d) {
    if (rollState(d)) return pill(S.roll === "tie" || S.roll === "hidden" ? "warn" : "neutral", S.roll === "called" ? "Rolling" : S.roll === "tie" ? "Tie" : S.roll === "hidden" ? "Hidden" : "Rolled", true);
    if (S.council && d.id === "cloak") return pill("council", "Council");
    if (S.elig && d.boss === "an") return pill("warn", "Check", true);
    if (S.unresolved && d.id === "pend1") return pill("warn", "Which copy?", true);
    return "";
  }
  function detail(d) {
    var a = liveAnswer(d);
    var who2 = d.who.length && !S.noSnap ? d.who.map(function (n) { return '<div style="display:flex;align-items:center;gap:8px;height:24px">' + cicon(n) + who(n) + '<span class="small">' + (d.kind.indexOf("hr") === 0 ? "Hard reserve" : "Soft reserve") + " · won " + won(n) + " tonight</span></div>"; }).join("") : '<p class="small">Nobody reserved it.</p>';
    return '<div class="detail"><div class="dh">' + item(d.name, d.q) + pills(d) + '</div><div class="dmeta">' + (d.copy ? d.copy + " · " : "") + "in your bags</div>" +
      '<p class="dans">' + a.text + '</p><div class="dacts" style="position:relative">' + actions(d, true) + "</div>" +
      (insets(d) || '<hr><div class="field-label" style="color:var(--fg-3)">Reserved by</div>' + who2) + "</div>";
  }
  function detailOwed(o) {
    return '<div class="detail"><div class="dh"><span class="strong" style="font:500 13px var(--ui)">Trade</span>' + item(o.name, o.q) + "</div>" +
      '<div class="dmeta">' + o.how + '</div><p class="dans">To ' + who(o.to) + ". " + tl(o) + (o.st ? "" : " left") + '.</p><p class="small" style="margin-top:6px">' + owedLine(o) + "</p>" +
      '<div class="dacts" style="position:relative">' + owedActs(o) + "</div><hr>" + tradeHint() + "</div>";
  }
  function versionB() {
    if (S.tab === "trade") {
      var ol = owed(S.all);
      var so = ol.filter(function (o) { return o.id === S.sel; })[0] || ol[0];
      return '<div class="split"><div class="left"><div class="list">' + ol.map(function (o) { return listItem(o, true, so.id); }).join("") + "</div></div>" + detailOwed(so) + "</div>";
    }
    var list = dropList();
    if (typeof list === "string") return list;
    var sel = list.filter(function (d) { return d.id === S.sel; })[0] || list[0];
    var left = '<div class="list">' + list.map(function (d) { return listItem(d, false, sel.id); }).join("") + "</div>";
    return '<div class="split"><div class="left">' + left + "</div>" + detail(sel) + "</div>";
  }

  // ── Version C: one page by urgency ───────────────────────────────────
  function versionC() {
    var list = dropList(), h = "";
    var ol = owed(S.all);
    // Nothing owed: To trade is left out, and To award leads.
    if (ol.length) h += '<div class="part"><div class="part-head"><span class="pt">To trade</span><span class="pm">' + ol.length + " owed · most urgent first</span></div>" + owedRows() + "</div>";
    h += '<div class="part" id="p-award"><div class="part-head"><span class="pt">To award</span><span class="pm">' + (typeof list === "string" ? 0 : list.length) + " waiting</span></div>" + takeNotes() + dropsRows() + "</div>";
    if (!S.none) h += '<div class="part"><div class="folded" data-tab="awards"><span>Done tonight: 8 awards, 3 handed over</span><span class="small">See Awards</span></div></div>';
    return h;
  }

  function lootBody() {
    var h = head() + banners() + tabs();
    if (S.tab === "awards") return h + awardsBody();
    if (S.tab === "reserves") return h + reservesBody();
    // A loot master who isn't an officer sends nothing, so their drops and trades never reach this copy.
    if (S.lmNotOfficer) return h + empty("Nothing to show", "Brannoc Hale isn't an officer, so their drops, awards and trades don't reach your add-on.");
    if (V === "b") return h + versionB();
    if (V === "c") return h + versionC();
    return h + (S.tab === "trade" ? owedRows() : dropsRows());
  }
  function settingsBody() {
    var row = function (l, help, ctl) { return '<div class="row"><div><div class="lbl">' + l + '</div><div class="help">' + help + '</div></div><div class="ctl">' + ctl + "</div></div>"; };
    return '<div class="sect-head"><div><h1 class="h1">Settings</h1></div></div>' + cardConnection() +
      '<section class="card"><h2 class="h2" style="margin-bottom:4px">This add-on</h2>' +
      row("Practice mode", "Made-up reserves from your group, to try the add-on out. Nothing is recorded or sent to the site. /bf&nbsp;practice does the same.", toggle(false, "noop", "Practice mode")) +
      row("Take all when I open a corpse", "As loot master, every drop at or above the loot threshold goes into your bags at once. Off: a Take all button shows beside the loot window.", toggle(S.auto !== false, "auto", "Take all when I open a corpse")) +
      row("Open this window after Take all", "Shows the drops to award as soon as they're in your bags.", toggle(S.openAfter !== false, "openafter", "Open this window after Take all")) +
      row("Minimap button", "The guild logo by the minimap. Click it to open or close this window. It shows how many items wait for an award or a trade.", toggle(true, "noop", "Minimap button")) +
      row("Window size", "Shrink the window while you raid, or grow it to read.", '<span class="seg"><button>60%</button><button>80%</button><button class="sel">100%</button><button>120%</button><button>140%</button></span>') +
      row("Version", "Type /bf to open or close this window. Esc closes it.", '<span class="num" style="font:500 13px var(--ui);color:var(--fg)">2.0.0</span>') + "</section>";
  }

  // Design A's Site connection card (officer mode), with Reload when the helper is present (#291).
  function cardConnection() {
    var h = '<section class="card"><div class="card-head"><h2 class="h2">Site connection</h2>' + pill("ok", "Connected as an officer", true) + "</div>";
    if (S.pasted) {
      return h + '<p class="body">Reserves pasted at 18:12. The helper isn\'t running, so copy awards out under Raid sync when the raid ends.</p><div style="height:12px"></div>' +
        '<label class="field-label">Paste reserves</label><div class="paste"><div class="input ph" tabindex="0" role="textbox" aria-label="Paste reserves">Paste Copy reserves here</div>' + btn("secondary", "Load") + "</div>" +
        '<div class="field-hint">A newer Copy reserves replaces that raid\'s reserves. Another raid is added.</div></section>';
    }
    return h + '<p class="body">Through the desktop helper. It read 2 raids when you logged in at 18:12.</p>' +
      '<div style="display:flex;align-items:center;gap:12px;margin-top:10px"><span class="small" style="flex:1">Reload for the newest reserves and raids from the site.</span>' + reloadBtn("secondary") + "</div>" +
      unsafeLine() + "</section>";
  }
  // Reload at an unsafe moment reloads nothing and says why (#289's reasons, in the officer's words).
  var UNSAFE = {
    combat: "Not reloaded: you're in combat. Reload once it ends.",
    fight: "Not reloaded: a boss fight is on. Reload once it ends.",
    takeall: "Not reloaded: Take all is still running. Reload once it's done.",
    roll: "Not reloaded: a roll-off is reading rolls. Award it or end it, then Reload.",
    loot: "Not reloaded: the loot window is open. Close it, then Reload.",
    trade: "Not reloaded: the trade window is open. Close it, then Reload."
  };
  function unsafeLine() { return S.unsafe ? '<div class="field-error" role="alert">' + esc(UNSAFE[S.unsafe]) + "</div>" : ""; }
  function reloadBtn(kind, sm) { return btn(kind, "Reload", { act: "reload", sm: sm }); }

  // ── The shell (design A, unchanged) ──────────────────────────────────
  function shell() {
    var sec = S.sec || "loot";
    var role = S.noSnap ? pill("neutral", "Member") : pill("officer", "Officer"); // members' mode with no reserves loaded (docs/roles.md)
    if (S.practice) role = pill("warn", "Practice", true) + role;
    if (S.fight) role = pill("warn", "Boss fight", true) + role;
    return '<div class="win va" role="dialog" aria-label="Bureaucracy Forever">' +
      '<div class="hdr"><div class="brand"><img class="wordmark" src="' + IMG.wordmark + '" alt="Bureaucracy"></div><nav>' +
      ["loot", "group", "settings"].filter(function (s) { return !(S.noSnap && s === "group"); }).map(function (s) { return '<a tabindex="0" data-sec="' + s + '" class="' + (sec === s ? "sel" : "") + '">' + { loot: "Loot", group: "Group", settings: "Settings" }[s] + "</a>"; }).join("") +
      '</nav><div class="right">' + role + '<button class="xbtn" data-act="close" aria-label="Close">×</button></div></div>' +
      '<div class="content"><div class="scroll">' + (sec === "settings" ? settingsBody() : sec === "group" ? '<div class="sect-head"><div><h1 class="h1">Group</h1></div></div>' + empty("The Group section", "Designed in design D.") : lootBody()) +
      '</div><div class="sbar"><i></i></div></div></div>';
  }

  // ── On the screen, outside the window ────────────────────────────────
  function minimapButton() {
    var c = counts(), n = c.drops + c.trade; // items waiting for an award or a trade
    var h = '<button class="mmb' + (S.mmHover ? " hover" : "") + '" data-act="mmb" aria-label="Bureaucracy Forever: open or close the window" style="background-image:url(' + IMG.logo + ')">' + (n ? '<span class="badge">' + n + "</span>" : "") + "</button>";
    if (S.mmHover) h += '<div class="tip" style="right:58px;top:132px;max-width:280px"><div class="t1">Bureaucracy Forever</div><div class="t2">' + c.drops + " to award · " + c.trade + ' to trade, the first with 6 min left.</div><div class="t2">Click to open or close the window.</div><div class="t3">Drag to move this button.</div></div>';
    return h;
  }
  // The game's loot window (a stand-in), with the add-on's Take all button under it.
  function gameLoot() {
    if (!S.corpse) return "";
    var items = [["Doomforged Gauntlets", "epic"], ["Band of Endless Night", "epic"], ["Felbark Bracers", "rare"]];
    var gone = S.corpse === "failed" ? [false, true, true] : [false, false, false];
    if (S.corpse === "failed" || S.byHand) gone = [true, false, false];
    var h = '<div class="g-frame" style="left:24px;top:170px;width:230px"><div class="g-title"><span>Kaz\'rogal</span><span>×</span></div>' +
      items.map(function (x, i) { return '<div class="g-slot' + (gone[i] ? " gone" : "") + '"><i style="border-color:' + Q[x[1]] + '"></i><span style="color:' + Q[x[1]] + '">' + x[0] + "</span></div>"; }).join("") +
      '<div class="g-note">The game\'s loot window (stand-in)</div></div>';
    if (S.corpse === "byhand") return h;
    // The add-on's Take all, anchored under the game's loot window: the toolkit's primary button and a caption.
    h += '<div class="on-game" style="left:24px;top:330px;width:230px;padding:10px;background:var(--ink-800);border:1px solid var(--line-strong);border-radius:8px">' +
      '<div style="display:flex;align-items:center;gap:8px">' + btn("primary", "Take all", { act: "takeall" }) + '<span class="small">' + (S.corpse === "failed" ? "2 left: bags full" : "3 items to your bags") + "</span></div>" +
      (S.corpse === "failed" ? '<p class="small" style="margin-top:6px;color:var(--stop)">Your bags are full. Make room, then Take all again.</p>' : '<p class="small" style="margin-top:6px">Take all by itself is off in Settings.</p>') + "</div>";
    return h;
  }
  function gameChat() {
    var lines = ['<div class="sys">' + (S.crowded ? "Onyxia" : "Kaz'rogal") + ' has been defeated.</div>'];
    if (S.chat === "took") lines.push('<div class="me">Bureaucracy: Took 3 items from Kaz\'rogal. The window is open to award them.</div>');
    if (S.chat === "failed") lines.push('<div class="sys">Your inventory is full.</div>', '<div class="me">Bureaucracy: Took 1 of 3 items from Kaz\'rogal. 2 are still on the corpse: your bags are full.</div>');
    if (S.chat === "rollcall") lines.push('<div class="raid">[Raid] Ashla Brightwater: Doomforged Gauntlets: soft reserve roll-off for Sefa Oakhollow, Tessaly Quill, Doran Fairweather. /roll now.</div>',
      '<div class="sys">Sefa Oakhollow rolls 87 (1-100)</div>', '<div class="sys">Tessaly Quill rolls 42 (1-100)</div>');
    if (S.trade) lines = [];
    return '<div class="g-chat">' + lines.join("") + '<div style="color:#ffffff55;font-size:11px">Chat (the game\'s)</div></div>';
  }
  // The game's trade window (a stand-in) and the add-on's small pop-up beside it.
  function gameTrade() {
    if (!S.trade) return "";
    var partner = S.trade === "wrong" ? "Hollis Grey" : "Odalys Fenwick";
    var mine = S.trade === "byhand" ? [] : [["Frostbound Signet", "epic"]];
    if (S.trade === "wrong") mine = [["Frostbound Signet", "epic"]];
    var h = '<div class="g-frame" style="left:40px;top:150px;width:260px"><div class="g-title"><span>Trade: ' + partner + "</span><span>×</span></div>" +
      '<div style="color:#ffffff99;margin-bottom:4px">You offer</div>' +
      [0, 1, 2].map(function (i) { var x = mine[i]; return '<div class="g-slot"><i' + (x ? ' style="border-color:' + Q[x[1]] + '"' : "") + "></i>" + (x ? '<span style="color:' + Q[x[1]] + '">' + x[0] + "</span>" : "") + "</div>"; }).join("") +
      '<div style="margin-top:8px;display:flex;gap:6px"><span class="g-btn">Trade</span><span class="g-btn">Cancel</span></div><div class="g-note">The game\'s trade window (stand-in)</div></div>';
    var body;
    if (S.trade === "placed") {
      body = '<div class="ph"><span class="eyebrow">Trade</span>' + pill("ok", "Placed", true) + '</div><div style="margin-bottom:6px">Trading with ' + who("Odalys Fenwick") + '</div>' +
        '<div style="display:flex;align-items:center;gap:8px;height:24px">' + item("Frostbound Signet", "epic") + '<span class="small" style="margin-left:auto">6 min left</span></div>' +
        '<p class="body" style="margin-top:8px">The item is in the trade. Click Trade, and the award is confirmed when the trade completes.</p>';
    } else if (S.trade === "byhand") {
      body = '<div class="ph"><span class="eyebrow">Trade</span>' + pill("warn", "Place by hand", true) + '</div><div style="margin-bottom:6px">Trading with ' + who("Odalys Fenwick") + '</div>' +
        '<div class="note warn" style="margin:0;display:block"><div style="display:flex;align-items:center;gap:8px">' + item("Frostbound Signet", "epic") + '<span class="small" style="margin-left:auto;color:var(--fg-2)">Bag 2, slot 5</span></div></div>' +
        '<p class="body" style="margin-top:8px">The add-on couldn\'t put it in. Drag it from your bags into the trade, then click Trade.</p>';
    } else {
      body = '<div class="ph"><span class="eyebrow">Trade</span>' + pill("stop", "Wrong person", true) + '</div><div style="margin-bottom:6px">Trading with ' + who("Hollis Grey") + '</div>' +
        '<div class="note stop" style="margin:0">' + item("Frostbound Signet", "epic") + "</div>" +
        '<p class="body" style="margin-top:8px">This is owed to ' + who("Odalys Fenwick") + ", not Hollis Grey. Take it out of the trade, or the award stays open after it.</p>" +
        '<p class="small" style="margin-top:4px">Hollis Grey is owed nothing.</p>';
    }
    h += '<div class="popup" style="left:320px;top:150px" role="dialog" aria-label="Trade">' + body.replace('<div class="ph"><span class="eyebrow">Trade</span>', '<div class="ph"><span class="eyebrow">Trade</span>') + "</div>";
    return h;
  }
  function noticeBox(title, inner, acts, wide) {
    return '<div class="notice' + (wide ? " wide" : "") + '" role="dialog" aria-label="' + esc(title) + '"><button class="xbtn" data-act="notice-close" aria-label="Close">×</button><h2 class="h2">' + esc(title) + "</h2>" + inner +
      '<div class="acts">' + acts + "</div></div>";
  }
  function reminderNotice() {
    var rows = [["Frostbound Signet", "epic", "Odalys Fenwick", "6 min", "stop"], ["Chillwind Mantle", "epic", "Sefa Oakhollow", "24 min", "warn"]];
    return noticeBox("Trades running out", '<p class="lead">These items must be traded soon, or their winners can\'t receive them.</p><div class="list" style="margin-top:10px">' +
      rows.map(function (r) { return '<div class="lrow"><div class="main" style="min-height:36px"><div class="what"><div class="l1">' + item(r[0], r[1]) + '<span class="small">to</span>' + who(r[2]) + '</div></div><span class="tl ' + r[4] + '">' + r[3] + "</span></div></div>"; }).join("") +
      '</div><p class="small" style="margin-top:8px">Open a trade with each winner: the add-on puts their items in. This comes at 30 and 10 minutes left, never during a boss fight.</p>',
      btn("secondary", "Later", { act: "notice-close" }) + btn("primary", "Open To trade", { act: "open-trade" }));
  }
  function councilPicker(forty) {
    var list = forty ? NAMES40 : NAMES20;
    var on = { "Ashla Brightwater": 1, "Corwin Ashdown": 1, "Maelis Thornbury": 1, "Doran Fairweather": 1 };
    if (forty) on["Aurelianthe Castellmoore"] = 1;
    var cells = list.map(function (n) {
      var me = n === ME, no = NO_ADDON[n];
      return '<div class="pi">' + check(!!on[n], n, { disabled: me, html: '<span style="color:' + CLASS[P[n]] + '">' + esc(n) + "</span>", title: me ? "The loot master is always on the council." : no ? "Doesn't have the add-on, so can't vote." : "" }) +
        (me ? '<span class="noadd">You</span>' : no ? '<span class="noadd">No add-on</span>' : "") + "</div>";
    }).join("");
    var rows = Math.ceil(list.length / 3);
    return '<div class="picklist"><div class="cols">' + cells + "</div>" + (rows > 7 ? '<div class="sbar" style="top:4px;bottom:4px"><i style="top:0;height:' + Math.round(188 * 7 / rows) + 'px"></i></div>' : "") + "</div>";
  }
  function startNotice() {
    var off = S.startPick === "off";
    var opt = function (sel, name, sub, act) { return '<div class="opt' + (sel ? " sel" : "") + '" data-act="' + act + '" tabindex="0" role="radio" aria-checked="' + sel + '"><span class="radio">' + (sel ? "<i></i>" : "") + '</span><span class="on">' + name + '</span><span class="os">' + sub + "</span></div>"; };
    var inner = '<p class="lead">You\'ve entered <b>Hyjal Summit</b> with a raid group. Which raid is this?</p>' +
      opt(!off, "Hyjal Summit " + pill("ok", "Matches", true), "Thu 20:00 · 20 signed up", "pick-raid") +
      opt(false, "Onyxia's Lair", "Fri 20:00 · 38 signed up", "pick-raid") +
      opt(off, "Not a guild run", "The add-on stays off until you leave the group", "pick-off");
    if (!off) {
      // When the chosen raid's reserves were loaded (#291): Reload only with the helper present.
      inner += S.pasted ? '<p class="small" style="margin-top:8px">Hyjal Summit\'s reserves were pasted at 18:12.</p>'
        : '<div style="display:flex;align-items:center;gap:8px;margin-top:8px"><span class="small">Hyjal Summit\'s reserves were loaded at 18:12.</span>' + reloadBtn("quiet", true) + "</div>" + unsafeLine();
      inner += '<div class="sechead"><span class="field-label" style="margin:0">Loot council</span><span class="small">4 chosen · last raid\'s council is ticked</span></div>' + councilPicker(false) +
        '<p class="small" style="margin-top:6px">Anyone in the raid can sit on the council. You\'re always on it. People without the add-on can\'t vote. Change it any time under Loot.</p>';
    } else {
      inner += '<p class="small" style="margin-top:12px">Nothing is recorded or sent to the site for this group. No council is needed.</p>';
    }
    return noticeBox("Is this a guild run?", inner, btn("quiet", "Decide later", { act: "notice-close" }) + btn("primary", "Start", { act: "notice-close" }), true);
  }
  function councilNotice() {
    return noticeBox("Loot council", '<p class="lead">Tick who sits on tonight\'s council. Items already with the council keep their votes; someone you take off stops counting from now.</p>' +
      '<div class="sechead"><span class="field-label" style="margin:0">Onyxia\'s Lair · 40 in the raid</span><span class="small">5 chosen</span></div>' + councilPicker(true),
      btn("secondary", "Cancel", { act: "notice-close" }) + btn("primary", "Save council", { act: "notice-close" }), true);
  }
  function handoutNotice() {
    var choices = ["Hard reserve", "Soft reserve", "Open roll", "Loot council", "Disenchant/bank"];
    return noticeBox("How was it won?", '<p class="lead">You gave ' + item("Gloves of the Dread Pact", "epic") + " to " + who("Hollis Grey") + " from the game's loot menu.</p>" +
      '<div style="margin-top:12px"><span class="field-label">How</span><span class="seg">' + choices.map(function (c, i) { return '<button type="button" class="' + (i === 1 ? "sel" : "") + '">' + c + "</button>"; }).join("") + "</span>" +
      '<div class="small" style="margin-top:4px">Soft reserve: Hollis Grey reserved it.</div></div>' +
      '<div style="margin-top:12px;display:flex;gap:16px"><div><span class="field-label">Boss</span><span class="picker" style="min-width:180px">Anetheron' + CARET + '</span></div><div><span class="field-label">Roll</span><span class="rollin ph" style="height:28px;line-height:26px;width:80px">1 to 100</span><div class="small" style="margin-top:4px">For an open roll</div></div></div>' +
      '<p class="small" style="margin-top:12px">Recording it posts the award line in raid chat.</p>',
      btn("secondary", "Later", { act: "notice-close" }) + btn("primary", "Record and announce", { act: "notice-close" }), true);
  }
  function handoverNotice() {
    return noticeBox("You're now the loot master", '<p class="lead">Corwin Ashdown\'s 9 awards for Hyjal Summit are loaded as history. Your add-on now hands out and records awards, and other officers\' add-ons follow you. Items Corwin still holds stay on their To trade list.</p>',
      btn("secondary", "OK", { act: "notice-close" }) + btn("primary", "Open Loot", { act: "notice-close" }));
  }
  function goneNotice() {
    return noticeBox("Hyjal Summit has left the list", '<p class="lead">The raid this group was set to is no longer on the helper\'s list (it may have been cancelled or moved on the site). Its 9 awards stay saved and are still sent to the site.</p>',
      btn("secondary", "Later", { act: "notice-close" }) + btn("primary", "Choose a raid", { act: "notice-close" }));
  }

  // The reload notice, one wording per reason (#290).
  function reloadNotice() {
    var paste = function (raid) { return "On " + raid + "'s raid page, choose Copy reserves and paste it in Settings, under Site connection."; };
    var title, lead, acts = btn("secondary", "Later", { act: "notice-close" }), extra = "";
    if (S.reload === "lock") {
      title = "Reserves have locked";
      lead = "Reserves for <b>Hyjal Summit</b> locked at 19:00. You " + (S.pasted ? "pasted" : "loaded") + " them at 18:12. " +
        (S.pasted ? paste("Hyjal Summit") : S.typeIt ? "Type <b>/reload</b> in chat to load the final list." : "Reload to load the final list.");
      if (!S.pasted && !S.typeIt) extra = '<p class="small" style="margin-top:8px">Your drops and awards are kept through a reload.</p>';
    } else if (S.reload === "same") {
      title = "The final reserves haven't arrived";
      lead = "You reloaded, but the helper still has Hyjal Summit's reserves from 18:12, before they locked at 19:00. Check that the helper is running on your computer.";
      extra = '<p class="small" style="margin-top:8px">Once it is, Reload from Settings, under Site connection.</p>';
    } else {
      title = "Onyxia's Lair isn't loaded here";
      lead = who("Corwin Ashdown") + " set this group to <b>Onyxia's Lair</b>, but its reserves aren't in your add-on. " + (S.pasted ? paste("Onyxia's Lair") : "Reload to load them from the helper.");
    }
    if (S.pasted || S.reload === "same") acts += btn("primary", "Open Settings", { act: "open-settings" });
    else if (!S.typeIt) acts += reloadBtn("primary");
    return noticeBox(title, '<p class="lead">' + lead + "</p>" + extra + (S.unsafe ? '<div style="margin-top:10px">' + note("stop", esc(UNSAFE[S.unsafe])) + "</div>" : ""), acts);
  }

  // ── Render ───────────────────────────────────────────────────────────
  function render() {
    var scr = document.getElementById("screen");
    var h = '<div class="minimap"><div class="zone">' + (S.crowded ? "Onyxia's Lair" : "Hyjal Summit") + '</div></div><div class="actionbar">' + new Array(12).join("<i></i>") + "</div>" +
      '<div class="world-note">Game world (backdrop for the prototype only)</div>';
    h += minimapButton();
    h += gameChat();
    if (!S.closed) h += shell();
    h += gameLoot();
    h += gameTrade();
    if (S.notice === "reminder") h += reminderNotice();
    if (S.notice === "start") h += startNotice();
    if (S.notice === "council") h += councilNotice();
    if (S.notice === "handout") h += handoutNotice();
    if (S.notice === "handover") h += handoverNotice();
    if (S.notice === "gone") h += goneNotice();
    if (S.notice === "reload") h += reloadNotice();
    scr.innerHTML = h;
    var sc = scr.querySelector(".scroll");
    if (sc) {
      // Bring the opened row into view.
      var target = S.sel && V !== "b" ? scr.querySelector('[data-id="' + S.sel + '"]') : null;
      if (V === "c" && S.tab === "drops" && !S.sel && !S.none && (S.corpse || S.justTook)) target = scr.querySelector("#p-award");
      if (target) {
        var row = target.closest(".lrow") || target, y = 0;
        for (var el = row; el && el !== sc; el = el.offsetParent) y += el.offsetTop;
        if (el !== sc) y = row.getBoundingClientRect().top - sc.getBoundingClientRect().top + sc.scrollTop;
        sc.scrollTop = Math.max(0, y - 12);
      }
      sc.addEventListener("scroll", thumb);
      thumb.call(sc);
    }
  }
  function thumb() {
    var sc = this && this.classList ? this : document.querySelector(".scroll");
    var bar = sc.parentNode.querySelector(".sbar");
    if (!bar) return;
    var ratio = sc.clientHeight / sc.scrollHeight;
    if (ratio >= 1) { bar.classList.add("hidden"); return; }
    bar.classList.remove("hidden");
    var track = bar.clientHeight, th = Math.max(24, track * ratio);
    var top = (track - th) * (sc.scrollTop / (sc.scrollHeight - sc.clientHeight));
    var i = bar.querySelector("i"); i.style.height = th + "px"; i.style.top = top + "px";
  }
  function fit() {
    var k = Math.min(1, window.innerWidth / 1440);
    document.getElementById("screen").style.transform = "scale(" + k + ")";
    document.getElementById("viewport").style.height = 900 * k + "px";
  }
  function setState(name, push) {
    if (!STATES[name]) name = "drops";
    stateName = name;
    S = JSON.parse(JSON.stringify(STATES[name]));
    document.getElementById("pick").value = name;
    if (push) { var u = new URL(location.href); u.searchParams.set("state", name); u.searchParams.set("theme", "default"); history.replaceState(null, "", u); }
    render();
    document.documentElement.setAttribute("data-state", name);
    document.documentElement.setAttribute("data-theme", "default");
  }
  // Clicks inside the prototype change the live state (not the URL), as the game would.
  document.addEventListener("click", function (e) {
    var t = e.target.closest("[data-sec],[data-tab],[data-act],[data-pick]");
    if (!S) return;
    if (!t) { if (S.menu) { S.menu = null; render(); } return; }
    if (t.getAttribute("aria-disabled") === "true") return;
    if (t.dataset.sec) { S.sec = t.dataset.sec; S.menu = null; return render(); }
    if (t.dataset.tab) { S.sec = "loot"; S.tab = t.dataset.tab; S.sel = null; S.menu = null; return render(); }
    if (t.dataset.pick) { S.sel = t.dataset.pick; S.menu = null; return render(); }
    var a = t.dataset.act, id = t.dataset.id;
    if (a === "close") { S.closed = true; return render(); }
    if (a === "mmb") { S.closed = !S.closed; S.mmHover = false; return render(); }
    if (a === "notice-close") { S.notice = null; return render(); }
    // Reload at an unsafe moment (the state's reason, the loot window open, a boss fight) reloads nothing and says why;
    // at a safe one the game would reload, so the notice goes.
    if (a === "reload") { var why = S.unsafe || (S.corpse ? "loot" : S.fight ? "fight" : null); if (why) S.unsafe = why; else S.notice = null; return render(); }
    if (a === "open-settings") { S.notice = null; S.closed = false; S.sec = "settings"; return render(); }
    if (a === "open-trade") { S.notice = null; S.closed = false; S.tab = "trade"; return render(); }
    if (a === "council-open") { S.notice = "council"; return render(); }
    if (a === "pick-off") { S.startPick = "off"; return render(); }
    if (a === "pick-raid") { S.startPick = null; return render(); }
    if (a === "practice-off") { S.practice = false; return render(); }
    if (a === "dismiss") { S.justTook = false; return render(); }
    if (a === "takeall") { S.corpse = null; S.justTook = true; S.chat = "took"; return render(); }
    if (a === "auto") { S.auto = S.auto === false; return render(); }
    if (a === "openafter") { S.openAfter = S.openAfter === false; return render(); }
    if (a === "more" || a === "else") { S.menu = S.menu ? null : a; S.sel = id; return render(); }
    if (a === "someone") { S.menu = "someone"; S.sel = id; return render(); }
    if (a === "roll" && id === "gaunt") { S.sel = "gaunt"; S.roll = "called"; S.chat = "rollcall"; return render(); }
    if (a === "reroll") { S.roll = "called"; return render(); }
    if (a === "council" && id === "cloak") { S.sel = "cloak"; S.council = true; return render(); }
    if (a === "answer") { S.notice = "handout"; return render(); }
    // Awarding, or ending a trade: the row leaves its list. Other menu picks just close the menu.
    if (a === "award" || a === "db" || a === "done" || (a === "menu-pick" && (S.menu === "someone" || S.menu === "else"))) {
      if (!id) { S.notice = null; return render(); }
      S.gone = S.gone || {}; S.gone[id] = true; S.menu = null; S.sel = null; return render();
    }
    if (a === "menu-pick") { S.menu = null; return render(); }
    if (a === "check") { t.classList.toggle("on"); t.setAttribute("aria-checked", t.classList.contains("on")); }
  });
  document.addEventListener("keydown", function (e) {
    if (e.key === "Escape" && S) {
      if (S.menu) S.menu = null; else if (S.notice) S.notice = null; else S.closed = true;
      render();
    }
    if ((e.key === "Enter" || e.key === " ") && e.target.matches("[data-sec],[data-tab],[data-act],[data-pick]")) {
      e.preventDefault(); e.target.click();
      // A menu opened from the keyboard takes the focus, so Tab moves through its choices.
      var first = document.querySelector(".menu .mi[tabindex]");
      if (first) first.focus();
    }
  });
  document.addEventListener("DOMContentLoaded", function () {
    var pick = document.getElementById("pick");
    pick.innerHTML = Object.keys(STATES).map(function (k) { return '<option value="' + k + '">' + esc(STATES[k].label) + "</option>"; }).join("");
    pick.addEventListener("change", function () { setState(pick.value, true); });
    document.getElementById("reset").addEventListener("click", function () { setState(stateName, true); });
    window.addEventListener("resize", fit);
    fit();
    var q = new URLSearchParams(location.search);
    var go = function () { setState(q.get("state") || "drops", false); };
    if (document.fonts && document.fonts.ready) document.fonts.ready.then(go); else go();
  });
})();
