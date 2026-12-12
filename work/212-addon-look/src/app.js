/* Design #212 prototype. Sample data only: every name, raid time and item below is made up. */
(function () {
  "use strict";
  var V = window.BF_VERSION; // "a" or "b"
  var IMG = window.BF_IMG;

  // ── Sample data ──────────────────────────────────────────────────────
  var CLASS = { // the site's on-ink class colours (lib/design/class-colors.ts)
    warrior: "#C79C6E", paladin: "#F58CBA", hunter: "#ABD473", rogue: "#FFF569", priest: "#F2F2F2",
    shaman: "#3A9BE8", mage: "#69CCF0", warlock: "#9C8BD8", druid: "#FF7D0A"
  };
  var Q = { uncommon: "#1EFF00", rare: "#3A9BE8", epic: "#B866F5" }; // lib/design/item-quality.ts, on ink
  var PEOPLE = [
    ["Ashla Brightwater", "priest"], ["Corwin Ashdown", "warrior"], ["Maelis Thornbury", "druid"],
    ["Wilhelminaar Thistlewoode", "warlock"], ["Doran Fairweather", "paladin"], ["Tessaly Quill", "mage"],
    ["Brannoc Hale", "hunter"], ["Ivo Marchbank", "rogue"], ["Sefa Oakhollow", "shaman"]
  ];
  var ME = "Ashla Brightwater";

  // ── Small pieces (the toolkit) ───────────────────────────────────────
  function esc(s) { return String(s).replace(/[&<>"]/g, function (c) { return { "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" }[c]; }); }
  // Symbols the fonts can't draw are small images in the game (Media/Icons); here, the same shapes.
  var CARET = '<svg class="caret" viewBox="0 0 8 8" aria-hidden="true"><path d="M1 2.5 4 5.5 7 2.5" fill="none" stroke="currentColor" stroke-width="1.5"/></svg>';
  var TICK = '<svg width="10" height="10" viewBox="0 0 10 10" aria-hidden="true"><path d="M1.5 5.2 4 7.5 8.5 2.5" fill="none" stroke="currentColor" stroke-width="1.6"/></svg>';
  function btn(kind, label, o) {
    o = o || {};
    var cls = "btn " + kind + (o.sm ? " sm" : "") + (o.hover ? " hover" : "") + (o.pressed ? " hover pressed" : "") + (o.disabled ? " disabled" : "");
    return '<button type="button" class="' + cls + '"' + (o.disabled ? ' aria-disabled="true"' : "") +
      (o.act ? ' data-act="' + o.act + '"' : "") + ">" + esc(label) + (o.caret ? CARET : "") + "</button>";
  }
  function pill(tone, word, dot) { return '<span class="pill ' + tone + '">' + (dot ? '<span class="dot"></span>' : "") + esc(word) + "</span>"; }
  function toggle(on, o) {
    o = o || {};
    return '<span class="toggle' + (on ? " on" : "") + (o.disabled ? " disabled" : "") + '" role="switch" ' + (o.disabled ? 'tabindex="-1" aria-disabled="true"' : 'tabindex="0"') + ' aria-checked="' + on + '"' +
      (o.act && !o.disabled ? ' data-act="' + o.act + '"' : "") + (o.label ? ' aria-label="' + esc(o.label) + '"' : "") + "><i></i></span>" +
      '<span class="toggle-word">' + (on ? "On" : "Off") + "</span>";
  }
  function check(on, label, o) {
    o = o || {};
    return '<span class="check' + (on ? " on" : "") + (o.disabled ? " disabled" : "") + '" role="checkbox" ' + (o.disabled ? 'tabindex="-1" aria-disabled="true"' : 'tabindex="0" data-act="check"') + ' aria-checked="' + on + '"><span class="box">' +
      (on ? '<span style="color:var(--ink-950);display:flex">' + TICK + "</span>" : "") + "</span>" + esc(label) + "</span>";
  }
  function seg(opts, sel, act) {
    return '<span class="seg" role="radiogroup">' + opts.map(function (o) {
      return '<button type="button" role="radio" aria-checked="' + (o === sel) + '" class="' + (o === sel ? "sel" : "") + '" data-act="' + act + '" data-val="' + esc(o) + '">' + esc(o) + "</button>";
    }).join("") + "</span>";
  }
  function who(name, cls) { return '<span class="cls" style="color:' + CLASS[cls] + '">' + esc(name) + "</span>"; }
  function cicon(cls) { // stand-in for the game's class icon atlas (classicon-<class>)
    return '<span class="cicon" title="game class icon" style="background:var(--ink-700);border-color:' + CLASS[cls] + '"></span>';
  }
  function item(name, q) { return '<span class="item"><span class="ic" style="border-color:' + Q[q] + '"></span><span style="color:' + Q[q] + '">' + esc(name) + "</span></span>"; }
  function empty(title, text, action) {
    return '<div class="empty"><img src="' + IMG.mark + '" alt=""><div class="t">' + esc(title) + '</div><div class="d">' + esc(text) + "</div>" + (action || "") + "</div>";
  }
  function note(tone, html, action) { return '<div class="note ' + tone + '"><div style="flex:1">' + html + "</div>" + (action || "") + "</div>"; }
  function srow(label, help, ctl) {
    return '<div class="row"><div><div class="lbl">' + label + "</div>" + (help ? '<div class="help">' + help + "</div>" : "") + '</div><div class="ctl">' + ctl + "</div></div>";
  }
  function field(o) {
    var cls = "input" + (o.area ? " area" : "") + (o.ph ? " ph" : "") + (o.focus ? " focus" : "") + (o.invalid ? " invalid" : "") + (o.ro ? " ro" : "");
    return '<div class="' + cls + '" tabindex="0" role="textbox"' + (o.label ? ' aria-label="' + esc(o.label) + '"' : "") + ">" + (o.html || esc(o.text || "")) + "</div>";
  }
  function menu(items, style) {
    return '<div class="menu" role="menu" style="' + (style || "") + '">' + items.map(function (m) {
      if (m === "-") return '<div class="sep"></div>';
      return '<div class="mi' + (m.sel ? " sel" : "") + (m.hover ? " hover" : "") + (m.dis ? " dis" : "") + '" role="menuitem"><span class="tk">' + (m.sel ? TICK : "") + "</span>" +
        esc(m.t) + (m.sub ? '<span class="sub">' + esc(m.sub) + "</span>" : "") + "</div>";
    }).join("") + "</div>";
  }

  // ── The state model ──────────────────────────────────────────────────
  // role: officer | member | council. sec: loot | group | settings. page (B's Settings): connection | sync | addon.
  var STATES = {
    "loot-officer":   { role: "officer", sec: "loot" },
    "group-officer":  { role: "officer", sec: "group" },
    "loot-member":    { role: "member", sec: "loot" },
    "loot-council":   { role: "council", sec: "loot" },
    "practice":       { role: "officer", sec: "loot", practice: true },
    "boss-fight":     { role: "officer", sec: "loot", fight: true },
    "scale-60":       { role: "officer", sec: "loot", scale: 60 },
    "scale-140":      { role: "officer", sec: "loot", scale: 140 },
    "closed":         { role: "officer", sec: "loot", closed: true },
    "update-notice":  { role: "member", sec: "loot", notice: "update" },
    "settings-connection": { role: "officer", sec: "settings", page: "connection" },
    "settings-sync":  { role: "officer", sec: "settings", page: "sync" },
    "settings-addon": { role: "officer", sec: "settings", page: "addon" },
    "settings-paste": { role: "officer", sec: "settings", page: "sync", pasted: true, copied: true },
    "settings-member": { role: "member", sec: "settings", page: "connection" },
    "settings-paste-error": { role: "member", sec: "settings", page: "connection", pasteError: true },
    "settings-crowded": { role: "officer", sec: "settings", page: "sync", crowded: true },
    "settings-not-guild": { role: "officer", sec: "settings", page: "sync", notGuild: true },
    "kit-controls":   { kit: "controls" },
    "kit-data":       { kit: "data" },
    "kit-overlays":   { kit: "overlays" }
  };
  var LABELS = {
    "loot-officer": "Officer: Loot (empty)", "group-officer": "Officer: Group (empty)", "loot-member": "Member: Loot (empty)",
    "loot-council": "Council member: Loot", "practice": "Practice mode on", "boss-fight": "Boss fight", "scale-60": "Window size 60%",
    "scale-140": "Window size 140%", "closed": "Window closed: minimap button", "update-notice": "Newer version notice",
    "settings-connection": "Settings: site connection (helper)", "settings-sync": "Settings: raid sync",
    "settings-addon": "Settings: practice, minimap, size, version", "settings-paste": "Settings: no helper, pasted, awards copied",
    "settings-member": "Settings: member", "settings-paste-error": "Settings: member, paste not valid",
    "settings-crowded": "Settings: 4 raids, awards with no raid", "settings-not-guild": "Settings: not a guild run",
    "kit-controls": "Toolkit: buttons, toggles, fields, navigation", "kit-data": "Toolkit: type, pills, tables, lists, notes",
    "kit-overlays": "Toolkit: menus, tooltips, pop-ups, notices"
  };
  var S; // the live state (a copy of a STATES entry, changed by clicks)
  var stateName;

  // ── Section content ──────────────────────────────────────────────────
  var RAID = "Onyxia's Lair";
  function head(eyebrow, title, right) {
    return '<div class="sect-head"><div>' + (eyebrow ? '<div class="eyebrow">' + esc(eyebrow) + "</div>" : "") + '<h1 class="h1">' + esc(title) + "</h1></div>" + (right || "") + "</div>";
  }
  function banners() {
    var h = "";
    if (S.fight) h += note("warn", '<span class="w">Boss fight.</span> Messages to other officers and raid chat lines wait until it ends. Nothing is lost.');
    if (S.practice) h += note("warn", '<span class="w">Practice mode.</span> Reserves are made up from your group. Nothing is recorded or sent to the site.', btn("quiet", "Turn off", { sm: true, act: "practice-off" }));
    return h;
  }
  // Version A: the run (officers) and the loot master sit under Loot's and Group's titles, not on every section.
  function runMeta() {
    if (V !== "a") return "";
    var st = statusBits();
    return '<div class="run-meta">' + (st.run ? "<div>" + st.run + "</div>" : "") + "<div>" + st.lm + "</div></div>";
  }
  function lootBody() {
    var officer = S.role === "officer";
    var h = head(officer ? RAID : "", "Loot", runMeta()) + banners();
    if (S.role === "council") h += note("info", "You're on the loot council tonight. Items the loot master sends to the council show here for your vote.");
    h += officer
      ? empty("No loot yet tonight", "Loot a boss and its drops show here, each with who should get it.")
      : empty("No loot yet tonight", "When the loot master loots a boss, its drops and who gets them show here.");
    return h;
  }
  function groupBody() {
    return head(RAID, "Group", runMeta()) + banners() +
      empty("No group yet", "Form or join a raid group. Who's in it, and who signed up for the raid, show here.");
  }

  // Settings cards
  function cardConnection() {
    var h = '<section class="card" id="c-connection"><div class="card-head"><h2 class="h2">Site connection</h2>';
    if (S.role !== "officer") {
      h += pill("neutral", "Not connected", true) + "</div>";
      h += '<p class="body">For officers: run the helper, or paste Copy reserves from the raid page.</p><div style="height:12px"></div>';
      h += '<label class="field-label">Reserves from the site</label><div class="paste">' +
        (S.pasteError
          ? field({ invalid: true, area: true, text: "Onyxia 20:00 Ashla HR ring, Corwin SR…", label: "Reserves from the site" })
          : field({ ph: true, area: true, text: "Paste Copy reserves here", label: "Reserves from the site" })) +
        btn("secondary", "Load") + "</div>";
      h += S.pasteError
        ? '<div class="field-error">This isn\'t reserves from the site. On the raid page, choose Copy reserves and paste all of it here.</div>'
        : '<div class="field-hint">Loading reserves turns on officer mode.</div>';
      return h + "</section>";
    }
    h += pill("ok", "Connected as an officer", true) + "</div>";
    if (S.pasted) {
      h += '<p class="body">Reserves pasted at 19:42. The helper isn\'t running, so copy awards out under Raid sync when the raid ends.</p><div style="height:12px"></div>';
      h += '<label class="field-label">Add another raid</label><div class="paste">' + field({ ph: true, text: "Paste Copy reserves here", label: "Add another raid" }) + btn("secondary", "Load") + "</div>";
    } else {
      h += '<p class="body">Through the desktop helper. It read ' + (S.crowded ? "3 raids" : "2 raids") + ' when you logged in at 19:42.</p>';
      h += '<p class="small" style="margin-top:4px">New raids on the site show here after a /reload.</p>';
    }
    return h + "</section>";
  }
  function raidsTable() {
    var rows = [
      [RAID, "Thu 11 Dec 20:00", 40, 12, S.pasted ? "Pasted 19:42" : "Helper", true],
      ["Hyjal Summit", "Fri 12 Dec 19:30", 20, 0, "Helper"]
    ];
    if (S.crowded) {
      rows.push(["Barrow Deeps: new raiders' first clear with the Thursday crew", "Thu 11 Dec 22:30", 10, 0, "Helper"]);
      rows.push(["Onyxia's Lair: alt run", "Thu 11 Dec 23:00", 38, 0, "Pasted 19:50"]);
    }
    return '<div class="tbl-wrap"><table class="tbl"><thead><tr><th>Raid</th><th>Starts</th><th class="r">Signed up</th><th class="r">Awards</th><th>From</th></tr></thead><tbody>' +
      rows.map(function (r) {
        return "<tr" + (r[5] && !S.notGuild ? ' class="sel"' : "") + '><td style="max-width:none"><span class="strong trunc">' + esc(r[0]) + "</span>" +
          (r[5] && !S.notGuild ? " &nbsp;" + pill("ok", "This run", true) : "") + '</td><td class="num">' + r[1] + '</td><td class="r">' + r[2] + '</td><td class="r">' + r[3] +
          "</td><td>" + esc(r[4]) + (/Pasted/.test(r[4]) ? " &nbsp;" + btn("quiet", "Remove", { sm: true }) : "") + "</td></tr>";
      }).join("") + "</tbody></table></div>";
  }
  function cardSync() {
    var h = '<section class="card" id="c-sync"><div class="card-head"><h2 class="h2">Raid sync</h2>' +
      (S.notGuild ? pill("neutral", "Not a guild run", true) : S.fight ? pill("warn", "Waiting for the fight to end", true) : pill("ok", "In sync with 2 officers", true)) + "</div>";
    if (S.notGuild) {
      h += '<p class="body">The add-on is off for this group until you leave it: nothing is recorded or sent to the site.</p>' +
        '<div style="margin:12px 0 16px">' + btn("secondary", "It's a guild run after all") + "</div>";
    } else {
      h += '<dl class="kv"><dt>This run</dt><dd><span class="strong">' + RAID + "</span>, Thu 11 Dec 20:00</dd>" +
        "<dt>Chosen by</dt><dd>" + who("Corwin Ashdown", "warrior") + " at 20:04. Awards from this group go to this raid.</dd>" +
        "<dt>You're in</dt><dd>" + RAID + " (instance 249)</dd>" +
        "<dt>Officers</dt><dd>" + who("Corwin Ashdown", "warrior") + " and " + who("Maelis Thornbury", "druid") + " have the same awards as you.</dd></dl>" +
        '<div style="display:flex;gap:8px;margin:14px 0 16px;position:relative">' + btn("secondary", "Change raid", { caret: true, act: "menu" }) + btn("quiet", "Not a guild run") +
        (S.menu ? menu([{ t: RAID, sub: "Thu 20:00", sel: true }, { t: "Hyjal Summit", sub: "Fri 19:30", hover: true }, "-", { t: "Not a guild run" }], "left:0;top:32px") : "") + "</div>";
    }
    h += '<label class="field-label" id="c-raids">Loaded raids</label>' + raidsTable();
    if (S.crowded) {
      h += '<div id="c-noraid" style="margin-top:16px">' + note("warn", '<span class="w">3 awards aren\'t linked to a raid.</span> They were made before a raid was chosen, so they haven\'t gone to the site.') +
        '<div class="tbl-wrap"><table class="tbl"><thead><tr><th>Item</th><th>Winner</th><th>How</th><th>Time</th></tr></thead><tbody>' +
        "<tr><td>" + item("Band of the Barrow King", "epic") + "</td><td>" + who("Wilhelminaar Thistlewoode", "warlock") + "</td><td>" + pill("hr", "HR") + '</td><td class="num">19:58</td></tr>' +
        "<tr><td>" + item("Emberwake Mantle", "epic") + "</td><td>" + who("Sefa Oakhollow", "shaman") + "</td><td>" + pill("sr", "SR") + ' Roll 87</td><td class="num">19:59</td></tr>' +
        "<tr><td>" + item("Scale of the Brood", "rare") + '</td><td style="color:var(--fg-3)">Disenchant/bank</td><td>–</td><td class="num">20:01</td></tr>' +
        '</tbody></table></div><div style="display:flex;align-items:center;gap:8px;margin-top:10px"><span class="small">Attach to</span>' +
        '<span class="picker">' + RAID + CARET + "</span>" + btn("secondary", "Attach") + '<span style="flex:1"></span>' + btn("danger", "Discard") + "</div></div>";
    }
    h += '<div id="c-awards" style="margin-top:16px"><label class="field-label">Awards out</label>';
    if (S.pasted) {
      h += '<p class="body" style="margin-bottom:10px">Copy a raid\'s awards and paste them into Import awards on its raid page.</p>' +
        '<div style="display:flex;gap:8px;align-items:center;margin-bottom:10px"><span class="picker">' + RAID + CARET + "</span>" + btn("primary", "Copy awards") + "</div>";
      if (S.copied) h += field({ ro: true, area: true, html: '<span style="background:var(--teal-dim);color:var(--fg)">BFA1;Onyxia\'s Lair;2026-12-11;12;O;Ring…</span>', label: "Awards to copy" }) +
        '<div class="field-hint">12 awards and 1 undo, selected. Press Ctrl+C, then paste into Import awards on the raid page. Practice awards are never included.</div>';
    } else {
      h += '<p class="body">The helper sends awards to the site when you log out or type /reload.</p>';
    }
    return h + "</div></section>";
  }
  function cardAddon() {
    return '<section class="card" id="c-addon"><h2 class="h2" style="margin-bottom:4px">This add-on</h2>' +
      (S.role === "officer" ? srow("Practice mode", "Made-up reserves from your group, to try the add-on out. Nothing is recorded or sent to the site. /bf&nbsp;practice does the same.",
        toggle(!!S.practice, { act: "practice", label: "Practice mode" })) : "") +
      srow("Minimap button", "The guild logo by the minimap. Click it to open or close this window.", toggle(S.minimap !== false, { act: "minimap", label: "Minimap button" })) +
      srow("Window size", "Shrink the window while you raid, or grow it to read.", seg(["60%", "80%", "100%", "120%", "140%"], (S.scale || 100) + "%", "scale")) +
      srow("Version", "Type /bf to open or close this window. Esc closes it.", '<span class="num" style="font:500 13px var(--ui);color:var(--fg)">2.0.0</span>') + "</section>";
  }
  function settingsBody() {
    var officer = S.role === "officer";
    if (V === "a") {
      var h = head("", "Settings") + banners() + cardConnection();
      if (officer) h += cardSync();
      return h + cardAddon();
    }
    var page = S.page || "connection";
    if (!officer && page === "sync") page = "connection";
    var titles = { connection: "Site connection", sync: "Raid sync", addon: "This add-on" };
    var h2 = head("Settings", titles[page]) + banners();
    if (page === "connection") h2 += cardConnection();
    if (page === "sync") h2 += cardSync();
    if (page === "addon") h2 += cardAddon();
    return h2.replace(/<h2 class="h2"[^>]*>(Site connection|Raid sync|This add-on)<\/h2>/, ""); // B's page title already names the card
  }

  // ── Shells ───────────────────────────────────────────────────────────
  function rolePills() {
    var h = S.role === "officer" ? pill("officer", "Officer") : S.role === "council" ? pill("council", "Council") : pill("neutral", "Member");
    if (S.practice) h = pill("warn", "Practice", true) + h;
    if (S.fight && V === "a") h = pill("warn", "Boss fight", true) + h;
    return h;
  }
  function sections() { return S.role === "officer" ? ["loot", "group", "settings"] : ["loot", "settings"]; }
  var NAMES = { loot: "Loot", group: "Group", settings: "Settings" };
  function body() { return S.sec === "group" ? groupBody() : S.sec === "settings" ? settingsBody() : lootBody(); }
  function statusBits() {
    var lm = who("Ashla Brightwater", "priest") + (S.role === "officer" ? " (you)" : "");
    return {
      lm: "Loot master: " + lm,
      run: S.role === "officer" && !S.notGuild ? "Thu 11 Dec 20:00 · chosen by " + who("Corwin Ashdown", "warrior") : ""
    };
  }
  function shellA() {
    return '<div class="win va" role="dialog" aria-label="Bureaucracy Forever" style="--s:' + (S.scale || 100) / 100 + '">' +
      '<div class="hdr"><div class="brand"><img class="wordmark" src="' + IMG.wordmark + '" alt="Bureaucracy"></div><nav>' +
      sections().map(function (s) { return '<a tabindex="0" data-sec="' + s + '" class="' + (S.sec === s ? "sel" : "") + '">' + NAMES[s] + "</a>"; }).join("") +
      '</nav><div class="right">' + rolePills() + '<button class="xbtn" data-act="close" aria-label="Close">×</button></div></div>' +
      '<div class="content"><div class="scroll">' + body() + '</div><div class="sbar"><i></i></div></div></div>';
  }
  function shellB() {
    var st = statusBits();
    var rail = sections().map(function (s) {
      var h = '<a tabindex="0" data-sec="' + s + '" class="' + (S.sec === s ? (s === "settings" ? "parent-open" : "sel") : "") + '">' + NAMES[s] + "</a>";
      if (s === "settings" && S.sec === "settings") {
        var pages = S.role === "officer" ? [["connection", "Site connection"], ["sync", "Raid sync"], ["addon", "This add-on"]] : [["connection", "Site connection"], ["addon", "This add-on"]];
        h += pages.map(function (p) { return '<a tabindex="0" class="subitem' + ((S.page || "connection") === p[0] ? " sel" : "") + '" data-page="' + p[0] + '">' + p[1] + "</a>"; }).join("");
      }
      return h;
    }).join("");
    var foot = S.role === "officer"
      ? '<span class="eyebrow">This run</span>' + (S.notGuild ? '<div class="nm">Not a guild run</div>' : '<div class="nm">' + RAID + '</div><div class="sm">Thu 11 Dec 20:00</div><div class="sm">Chosen by ' + who("Corwin Ashdown", "warrior") + "</div>") +
        '<div class="gap"></div><span class="eyebrow">Loot master</span><div class="sm">' + who("Ashla Brightwater", "priest") + " (you)</div>"
      : '<span class="eyebrow">Loot master</span><div class="sm">' + who("Ashla Brightwater", "priest") + "</div>";
    if (S.fight) foot = pill("warn", "Boss fight", true) + '<div class="gap"></div>' + foot;
    return '<div class="win vb" role="dialog" aria-label="Bureaucracy Forever" style="--s:' + (S.scale || 100) / 100 + '">' +
      '<div class="tbar"><img class="wordmark" src="' + IMG.wordmark + '" alt="Bureaucracy">' +
      '<div class="right">' + rolePills() + '<button class="xbtn" data-act="close" aria-label="Close">×</button></div></div>' +
      '<div class="mainrow"><nav class="rail">' + rail + '<div class="foot">' + foot + "</div></nav>" +
      '<div class="content"><div class="scroll">' + body() + '</div><div class="sbar"><i></i></div></div></div></div>';
  }

  // ── Overlays on the screen ───────────────────────────────────────────
  function minimapButton(hover) {
    return '<button class="mmb' + (hover ? " hover" : "") + '" data-act="mmb" aria-label="Bureaucracy Forever: open or close the window" style="background-image:url(' + IMG.logo + ')"></button>' +
      (hover ? '<div class="tip" style="right:58px;top:132px"><div class="t1">Bureaucracy Forever</div><div class="t2">Click to open or close the window.</div><div class="t3">Drag to move this button.</div></div>' : "");
  }
  function updateNotice() {
    return '<div class="notice" role="dialog" aria-label="A newer version is out"><button class="xbtn" data-act="notice-close" aria-label="Close">×</button>' +
      '<h2 class="h2">A newer version is out</h2><p class="body">Version 2.1.0 of the add-on is out; you have 2.0.0. Download it from the page below and install it after the raid.</p>' +
      '<div style="height:12px"></div>' + field({ ro: true, html: '<span style="background:var(--teal-dim);color:var(--fg)">github.com/robpaolella/bureaucracy-forever-addon/releases</span>', label: "Download page" }) +
      '<div class="field-hint">Press Ctrl+C to copy the address.</div><div class="acts">' + btn("primary", "OK", { act: "notice-close" }) + "</div></div>";
  }

  // ── The toolkit sample page ──────────────────────────────────────────
  function kitNav() {
    if (V === "a") {
      return '<div class="kit span2 va" style="padding:0;overflow:hidden"><div style="padding:14px 16px 8px"><span class="eyebrow">Navigation: header links</span></div>' +
        '<div class="hdr" style="border-top:1px solid var(--line)"><div class="brand"><img class="wordmark" src="' + IMG.wordmark + '" alt=""></div><nav>' +
        '<a class="sel">Loot</a><a class="hover">Group</a><a>Settings</a><a>More later</a></nav><div class="right">' + pill("officer", "Officer") + '<button class="xbtn hover">×</button></div></div>' +
        '<div style="padding:8px 16px 12px" class="small">Selected (sand underline) · hover (Ice text) · normal. Close: normal and hover.</div></div>';
    }
    return '<div class="kit vb" style="padding:0;overflow:hidden"><div style="padding:14px 16px 8px"><span class="eyebrow">Navigation: the rail</span></div>' +
      '<nav class="rail" style="width:auto;border-right:0;border-top:1px solid var(--line)"><a class="sel">Loot</a><a class="hover">Group</a><a class="parent-open">Settings</a>' +
      '<a class="subitem sel">Raid sync</a><a class="subitem">This add-on</a><a>More later</a></nav>' +
      '<div style="padding:4px 16px 12px" class="small">Selected · hover · open parent with its pages.</div></div>';
  }
  function kitControls() {
    var kinds = [["primary", "Award"], ["secondary", "Change raid"], ["quiet", "Not a guild run"], ["danger", "Discard"]];
    var h = '<div class="kit span2"><span class="eyebrow">Buttons</span>' +
      kinds.map(function (k) {
        return '<div class="line">' + btn(k[0], k[1]) + btn(k[0], k[1], { hover: true }) + btn(k[0], k[1], { pressed: true }) + btn(k[0], k[1], { sm: true }) +
          '<span class="small" style="margin-left:6px">' + { primary: "Primary: sand", secondary: "Secondary: outlined", quiet: "Quiet", danger: "Danger: stop" }[k[0]] + ", normal · hover · pressed · small</span></div>";
      }).join("") +
      '<div class="line"><div>' + btn("primary", "Award", { disabled: true }) + '<div class="reason">Only the loot master can award.</div></div>' +
      '<div>' + btn("secondary", "Copy awards", { disabled: true }) + '<div class="reason">No awards to copy yet.</div></div></div>' +
      '<p class="cap">Disabled always says why, in a line under the button or its tooltip.</p></div>';
    h += '<div class="kit"><span class="eyebrow">Toggles and checkboxes</span>' +
      '<div class="line">' + toggle(false) + toggle(true) + toggle(false, { disabled: true }) + "</div>" +
      '<div class="line">' + check(false, "Skip people who declined") + "</div>" +
      '<div class="line">' + check(true, "Skip people who declined") + "</div>" +
      '<div class="line">' + check(false, "Not available", { disabled: true }) + '</div><p class="cap">The tick is an image (Tick.tga): the fonts have no tick.</p></div>';
    h += '<div class="kit span2"><span class="eyebrow">Text fields</span><div style="display:grid;grid-template-columns:1fr 1fr;gap:12px 16px">' +
      '<div><label class="field-label">Empty</label>' + field({ ph: true, text: "Paste Copy reserves here" }) + "</div>" +
      '<div><label class="field-label">Typing</label>' + field({ focus: true, text: "Onyxia's Lair 20:00" }) + "</div>" +
      '<div><label class="field-label">Not valid</label>' + field({ invalid: true, text: "Onyxia 20:00 Ashla HR ring" }) + '<div class="field-error">This isn\'t reserves from the site.</div></div>' +
      '<div><label class="field-label">To copy</label>' + field({ ro: true, html: '<span style="background:var(--teal-dim);color:var(--fg)">BFA1;Onyxia\'s Lair;2026-12-11;12</span>' }) + '<div class="field-hint">Press Ctrl+C to copy.</div></div>' +
      '</div><div style="height:12px"></div><label class="field-label">Paste box</label>' + field({ ph: true, area: true, text: "Paste Copy reserves here" }) + "</div>";
    h += '<div class="kit"><span class="eyebrow">Segmented control</span><div class="line">' + seg(["60%", "80%", "100%", "120%", "140%"], "100%", "noop") + "</div>" +
      '<div class="line">' + seg(["Hard reserve", "Soft reserve", "Open roll"], "Soft reserve", "noop") + '</div><p class="cap">Selected: teal line on teal wash. Hover: brighter fill.</p></div>';
    h += kitNav();
    return h;
  }
  function kitData() {
    var h = '<div class="kit"><span class="eyebrow">Type</span>' +
      '<div class="eyebrow" style="margin-bottom:2px">Cinzel 10 · eyebrow</div><div class="h1" style="margin:0 0 6px">Newsreader 24 · title</div>' +
      '<div class="h2" style="margin-bottom:6px">Newsreader semibold 16 · card title</div><p class="body"><span class="strong">Archivo medium 13</span> · Archivo 13 body</p>' +
      '<p class="small">Archivo 12 · help and captions</p><div class="field-label" style="margin-top:6px">Archivo semibold 11 · labels</div>' +
      '<p class="body num" style="margin-top:6px">Numbers: 12 awards · 19:42 · Roll 87</p></div>';
    h += '<div class="kit"><span class="eyebrow">Pills and tags</span><div class="line">' + pill("hr", "HR") + pill("sr", "SR") + '<span class="tag">Disenchant/bank</span></div>' +
      '<div class="line">' + pill("ok", "In sync", true) + pill("warn", "Waiting", true) + pill("stop", "Not sent", true) + pill("neutral", "Not connected", true) + "</div>" +
      '<div class="line">' + pill("officer", "Officer") + pill("council", "Council") + pill("neutral", "Member") + pill("warn", "Practice", true) + '</div><p class="cap">Status: a dot (Circle.tga) and a word, never colour alone.</p></div>';
    h += '<div class="kit"><span class="eyebrow">Empty state</span>' + empty("No loot yet tonight", "Loot a boss and its drops show here.") + "</div>";
    h += '<div class="kit span2"><span class="eyebrow">Table: header, rows, hover, selected</span><div class="tbl-wrap"><table class="tbl"><thead><tr><th>Item</th><th>Player</th><th>Reserve</th><th class="r">Roll</th><th class="r">Won tonight</th></tr></thead><tbody>' +
      "<tr><td>" + item("Band of the Barrow King", "epic") + "</td><td>" + cicon("warlock") + who("Wilhelminaar Thistlewoode", "warlock") + "</td><td>" + pill("hr", "HR") + '</td><td class="r">–</td><td class="r">0</td></tr>' +
      '<tr class="hover"><td>' + item("Emberwake Mantle", "epic") + "</td><td>" + cicon("shaman") + who("Sefa Oakhollow", "shaman") + "</td><td>" + pill("sr", "SR") + '</td><td class="r">87</td><td class="r">1</td></tr>' +
      '<tr class="sel"><td>' + item("Scale of the Brood", "rare") + "</td><td>" + cicon("paladin") + who("Doran Fairweather", "paladin") + "</td><td>" + pill("sr", "SR") + '</td><td class="r">64</td><td class="r">2</td></tr>' +
      "<tr><td>" + item("Ashen Wristguards", "uncommon") + "</td><td>" + cicon("rogue") + who("Ivo Marchbank", "rogue") + '</td><td><span class="small">Open roll</span></td><td class="r">12</td><td class="r">0</td></tr>' +
      '</tbody></table></div><p class="cap" style="margin-top:8px">Class and item-quality colours are for text only. The small squares stand in for the game\'s class icons and item icons.</p></div>';
    var list = ""; for (var i = 0; i < 30; i++) { var p = PEOPLE[i % 9]; list += '<div class="lr">' + "<span>" + cicon(p[1]) + who(p[0], p[1]) + '</span><span class="small num">' + (i + 1) + "</span></div>"; }
    h += '<div class="kit"><span class="eyebrow">A list that scrolls</span><div class="mini-list"><div class="rows">' + list + '</div><div class="sbar" style="top:4px;bottom:4px"><i style="top:0;height:30px"></i></div></div>' +
      '<p class="cap" style="margin-top:8px">The add-on\'s own scroll frame: 4-unit track and thumb.</p></div>';
    h += '<div class="kit span3"><span class="eyebrow">Note bars</span>' + note("info", "You're on the loot council tonight. Items sent to the council show here for your vote.") +
      note("warn", '<span class="w">Boss fight.</span> Messages to other officers wait until it ends. Nothing is lost.') +
      note("stop", "Hollis Grey now has the item on the record, but its raid chat line couldn't be posted. Type /bf log for why.") + "</div>";
    return h;
  }
  function kitOverlays() {
    var h = '<div class="kit" style="height:290px"><span class="eyebrow">Menu and picker</span><span class="picker open">' + RAID + CARET + "</span>" +
      menu([{ t: RAID, sub: "Thu 20:00", sel: true }, { t: "Hyjal Summit", sub: "Fri 19:30", hover: true }, { t: "Barrow Deeps", sub: "Ended", dis: true }, "-", { t: "Not a guild run" }], "left:16px;top:72px") +
      '<p class="cap" style="position:absolute;bottom:12px;left:16px;right:16px">Selected: teal wash and a tick (image). Hover: brighter fill. Not available: caption text.</p></div>';
    h += '<div class="kit" style="height:290px"><span class="eyebrow">Tooltip</span><div style="display:flex;gap:10px;align-items:flex-start">' + btn("primary", "Award", { disabled: true }) +
      '<div class="tip" style="position:relative"><div class="t1">Award</div><div class="t2">Only the loot master can award.</div><div class="t3">The loot master is Ashla Brightwater.</div></div></div></div>';
    h += '<div class="kit" style="height:290px"><span class="eyebrow">Minimap button</span><div style="display:flex;gap:24px;align-items:center;margin-top:8px">' +
      '<span class="mmb" style="position:static;display:block;background-image:url(' + IMG.logo + ')"></span>' +
      '<span class="mmb hover" style="position:static;display:block;background-image:url(' + IMG.logo + ')"></span>' +
      '<span class="small">Normal · hover: sand line, brighter</span></div>' +
      '<div class="tip" style="position:relative;margin-top:16px"><div class="t1">Bureaucracy Forever</div><div class="t2">Click to open or close the window.</div><div class="t3">Drag to move this button.</div></div></div>';
    h += '<div class="kit span2" style="height:250px"><span class="eyebrow">Notice: in the middle of the screen, held until a boss fight ends</span>' +
      '<div class="notice" style="position:relative;left:auto;top:auto;transform:none;margin-top:4px"><button class="xbtn">×</button><h2 class="h2">Switch to Hyjal Summit?</h2>' +
      '<p class="body">You have 12 awards for Onyxia\'s Lair. They stay with that raid and are still sent to the site.</p><div class="acts">' + btn("secondary", "Keep Onyxia's Lair") + btn("primary", "Switch") + "</div></div></div>";
    h += '<div class="kit" style="height:250px"><span class="eyebrow">Small pop-up: outside the window</span>' +
      '<div class="popup" style="position:relative;width:auto"><div class="ph"><span class="eyebrow">Roll-off</span><button class="xbtn" style="width:20px;height:20px;line-height:20px;font-size:16px">×</button></div>' +
      '<div>' + item("Emberwake Mantle", "epic") + '</div><p class="body" style="margin-top:6px">You soft-reserved this. Roll 1 to 100, or pass.</p>' +
      '<div class="acts">' + btn("secondary", "Pass") + btn("primary", "Roll") + '</div></div>' +
      '<p class="cap" style="margin-top:8px">Its content is designed in design C; this is its frame.</p></div>';
    return h;
  }
  function kitSheet() {
    var b = S.kit === "controls" ? kitControls() : S.kit === "data" ? kitData() : kitOverlays();
    return '<div class="sheet"><div class="sheet-head"><img class="wordmark" src="' + IMG.wordmark + '" alt="Bureaucracy"><span class="ttl">Toolkit sample page (/bf toolkit, until the old screens go)</span>' +
      '<span style="margin-left:auto"></span><button class="xbtn">×</button></div><div class="sheet-body">' + b + "</div></div>";
  }

  // ── Render ───────────────────────────────────────────────────────────
  function render() {
    var scr = document.getElementById("screen");
    var h = '<div class="minimap"><div class="zone">Onyxia\'s Lair</div></div><div class="actionbar">' + new Array(12).join("<i></i>") + "</div>" +
      '<div class="world-note">Game world (backdrop for the prototype only)</div>';
    if (S.kit) h += kitSheet();
    else {
      h += minimapButton(!!S.closed);
      if (!S.closed) h += V === "a" ? shellA() : shellB();
      if (S.notice === "update") h += updateNotice();
    }
    scr.innerHTML = h;
    // Scroll to the part of Settings a state is about (version A has one long page).
    var sc = scr.querySelector(".scroll");
    if (sc) {
      var anchor = { sync: "c-sync", addon: "c-addon" }[S.page];
      if (V === "a" && S.sec === "settings") {
        if (S.crowded) anchor = "c-raids"; else if (S.pasted) anchor = "c-awards"; else if (S.role !== "officer") anchor = null;
        var el = anchor && document.getElementById(anchor);
        if (el) sc.scrollTop = el.offsetTop - 12;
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
    if (!STATES[name]) name = "loot-officer";
    stateName = name;
    S = JSON.parse(JSON.stringify(STATES[name]));
    document.getElementById("pick").value = name;
    if (push) { var u = new URL(location.href); u.searchParams.set("state", name); u.searchParams.set("theme", "default"); history.replaceState(null, "", u); }
    render();
    document.documentElement.setAttribute("data-state", name);
    document.documentElement.setAttribute("data-theme", "default");
  }
  // Clicks inside the prototype change the live state (not the URL), as the game would.
  function live() { render(); }
  document.addEventListener("click", function (e) {
    var t = e.target.closest("[data-sec],[data-page],[data-act]");
    if (!t || !S || S.kit || t.getAttribute("aria-disabled") === "true") return;
    if (t.dataset.sec) { S.sec = t.dataset.sec; S.page = S.page || "connection"; S.menu = false; return live(); }
    if (t.dataset.page) { S.page = t.dataset.page; return live(); }
    var a = t.dataset.act;
    if (a === "close") { S.closed = true; return live(); }
    if (a === "mmb") { S.closed = !S.closed; return live(); }
    if (a === "notice-close") { S.notice = null; return live(); }
    if (a === "practice") { S.practice = !S.practice; return live(); }
    if (a === "practice-off") { S.practice = false; return live(); }
    if (a === "minimap") { S.minimap = S.minimap === false; return live(); }
    if (a === "scale") { S.scale = parseInt(t.dataset.val, 10); return live(); }
    if (a === "menu") { S.menu = !S.menu; return live(); }
    if (a === "check") { t.classList.toggle("on"); }
  });
  document.addEventListener("keydown", function (e) {
    if (e.key === "Escape" && S && !S.kit) {
      if (S.menu) S.menu = false; else if (S.notice) S.notice = null; else S.closed = true;
      live();
    }
    if ((e.key === "Enter" || e.key === " ") && e.target.matches("[data-sec],[data-page],[data-act]")) { e.preventDefault(); e.target.click(); }
  });
  document.addEventListener("DOMContentLoaded", function () {
    var pick = document.getElementById("pick");
    pick.innerHTML = Object.keys(STATES).map(function (k) { return '<option value="' + k + '">' + esc(LABELS[k]) + "</option>"; }).join("");
    pick.addEventListener("change", function () { setState(pick.value, true); });
    document.getElementById("reset").addEventListener("click", function () { setState(stateName, true); });
    window.addEventListener("resize", fit);
    fit();
    var q = new URLSearchParams(location.search);
    var go = function () { setState(q.get("state") || "loot-officer", false); };
    if (document.fonts && document.fonts.ready) document.fonts.ready.then(go); else go();
  });
})();
