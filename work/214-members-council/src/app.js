/* Design #214 prototype (design C, what members and council members see). Sample data only: every name,
   boss, time and item below is made up for the prototype. Built on design A's toolkit and window and design B's
   loot row and council table (work/213-loot/src/app.js), with the loot master's actions taken out. */
(function () {
  "use strict";
  var V = window.BF_VERSION; // "a" one pop-up that stacks, marks in the list; "b" one request at a time, a For you card
  var IMG = window.BF_IMG;

  // ── Sample data (design B's raid, seen from a raider's copy) ─────────
  var CLASS = { // the site's on-ink class colours (lib/design/class-colors.ts)
    warrior: "#C79C6E", paladin: "#F58CBA", hunter: "#ABD473", rogue: "#FFF569", priest: "#F2F2F2",
    shaman: "#3A9BE8", mage: "#69CCF0", warlock: "#9C8BD8", druid: "#FF7D0A"
  };
  var Q = { uncommon: "#1EFF00", rare: "#3A9BE8", epic: "#B866F5" };
  var P = {
    "Ashla Brightwater": "priest", "Corwin Ashdown": "warrior", "Maelis Thornbury": "druid",
    "Wilhelminaar Thistlewoode": "warlock", "Doran Fairweather": "paladin", "Tessaly Quill": "mage",
    "Brannoc Hale": "hunter", "Ivo Marchbank": "rogue", "Sefa Oakhollow": "shaman", "Hollis Grey": "warrior",
    "Odalys Fenwick": "priest", "Aurelianthe Castellmoore": "mage", "Corvin Blackbriar": "warlock", "Marguerite Ashby": "paladin",
    "Hadrian Teague": "paladin", "Silas Fennimore": "hunter", "Brigida Coldwell": "priest", "Bastien Moor": "warrior", "Dunstan Pryce": "warrior",
    "Edric Stone": "warrior"
  };
  var LM = "Ashla Brightwater";
  // The player: a raider (Sefa) or, in the council states, a council member (Maelis).
  function me() { return S.role === "council" || S.wasCouncil ? "Maelis Thornbury" : "Sefa Oakhollow"; }

  // Tonight's drops, oldest first (design B: one list, no boss headings). res: what happened to a done copy.
  function drops() {
    if (S.crowded) return [
      { id: "o1", name: "Onyxia Hide Backpack of the Brood Matriarch", q: "epic", kind: "hr", who: ["Wilhelminaar Thistlewoode"], res: { to: "Wilhelminaar Thistlewoode", how: "hard reserve" } },
      { id: "o2", name: "Ring of Binding", q: "epic", copy: "Copy 1 of 3", kind: "srroll", who: ["Sefa Oakhollow", "Aurelianthe Castellmoore", "Corvin Blackbriar", "Marguerite Ashby", "Hadrian Teague", "Silas Fennimore", "Brigida Coldwell"] },
      { id: "o3", name: "Ring of Binding", q: "epic", copy: "Copy 2 of 3", kind: "srroll", who: ["Sefa Oakhollow", "Aurelianthe Castellmoore", "Corvin Blackbriar", "Marguerite Ashby", "Hadrian Teague", "Silas Fennimore", "Brigida Coldwell"] },
      { id: "o4", name: "Ring of Binding", q: "epic", copy: "Copy 3 of 3", kind: "srroll", who: ["Sefa Oakhollow", "Aurelianthe Castellmoore", "Corvin Blackbriar", "Marguerite Ashby", "Hadrian Teague", "Silas Fennimore", "Brigida Coldwell"] },
      { id: "o5", name: "Head of Onyxia", q: "epic", kind: "open" },
      { id: "o6", name: "Deathbringer", q: "epic", kind: "hrroll", who: ["Bastien Moor", "Dunstan Pryce", "Edric Stone"] },
      { id: "o7", name: "Eskhandar's Collar", q: "epic", kind: "sr", who: ["Aurelianthe Castellmoore"] },
      { id: "o8", name: "Shard of the Scale", q: "epic", kind: "open", res: { db: "Doran Fairweather" } }
    ];
    var list = [
      { id: "r1", name: "Frostbound Signet", q: "epic", kind: "hr", who: ["Odalys Fenwick"], res: { to: "Odalys Fenwick", how: "hard reserve" } },
      { id: "r2", name: "Chillwind Mantle", q: "epic", kind: "srroll", who: ["Sefa Oakhollow", "Ivo Marchbank"], res: { to: "Sefa Oakhollow", how: "soft reserve, roll 87" }, t: 24 },
      { id: "r3", name: "Glacial Wristwraps", q: "rare", kind: "open", res: { db: "Doran Fairweather" } },
      { id: "r4", name: "Ashen Girdle", q: "rare", kind: "open", res: { to: "Tessaly Quill", how: "open roll, 61" } },
      { id: "seal", name: "Dreadlord's Seal", q: "epic", kind: "sr", who: ["Corwin Ashdown"] },
      { id: "pend1", name: "Rimeheart Pendant", q: "epic", copy: "Copy 1 of 2", kind: "hr", who: ["Maelis Thornbury"] },
      { id: "pend2", name: "Rimeheart Pendant", q: "epic", copy: "Copy 2 of 2", kind: "hr", who: ["Brannoc Hale"] },
      { id: "cloak", name: "Nightmare Cloak", q: "epic", kind: "hrroll", who: ["Wilhelminaar Thistlewoode", "Ivo Marchbank"] },
      { id: "gaunt", name: "Doomforged Gauntlets", q: "epic", kind: "srroll", who: ["Sefa Oakhollow", "Tessaly Quill", "Doran Fairweather"] },
      { id: "band", name: "Band of Endless Night", q: "epic", kind: "hr", who: ["Ashla Brightwater"] },
      { id: "brace", name: "Felbark Bracers", q: "rare", kind: "open" }
    ];
    if (S.several) list.push({ id: "mantle", name: "Mantle of the Dreadlord", q: "epic", kind: "open" });
    return list;
  }

  // ── Small pieces (design A's toolkit, as design B uses them) ─────────
  function esc(s) { return String(s).replace(/[&<>"]/g, function (c) { return { "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" }[c]; }); }
  function btn(kind, label, o) {
    o = o || {};
    var cls = "btn " + kind + (o.sm ? " sm" : "") + (o.disabled ? " disabled" : "") + (o.cls ? " " + o.cls : "");
    return '<button type="button" class="' + cls + '"' + (o.disabled ? ' aria-disabled="true"' : "") + (o.title ? ' title="' + esc(o.title) + '"' : "") +
      (o.act ? ' data-act="' + o.act + '"' : "") + (o.id ? ' data-id="' + o.id + '"' : "") + (o.aria ? ' aria-label="' + esc(o.aria) + '"' : "") + ">" + esc(label) + "</button>";
  }
  function pill(tone, word, dot) { return '<span class="pill ' + tone + '">' + (dot ? '<span class="dot"></span>' : "") + esc(word) + "</span>"; }
  function who(name) { return '<span class="cls" style="color:' + CLASS[P[name]] + '">' + esc(name) + "</span>"; }
  function cicon(name) { return '<span class="cicon" title="game class icon (stand-in)" style="background:' + CLASS[P[name]] + '"></span>'; }
  function item(name, q) { return '<span class="item"><span class="ic" style="border-color:' + Q[q] + '"></span><span style="color:' + Q[q] + '">' + esc(name) + "</span></span>"; }
  function empty(title, text) {
    return '<div class="empty"><img src="' + IMG.mark + '" alt=""><div class="t">' + esc(title) + '</div><div class="d">' + esc(text) + "</div></div>";
  }
  function note(tone, html, action) { return '<div class="note ' + tone + '"><div style="flex:1">' + html + "</div>" + (action || "") + "</div>"; }
  function first(name) { return name.split(" ")[0]; }
  // A list of people, the player first as "you", cut to two names and a count past three.
  function people(list) {
    var l = list.slice().sort(function (a, b) { return (b === me()) - (a === me()); });
    var h = l.map(function (n) { return n === me() ? "you" : who(n); });
    if (h.length > 3) return h.slice(0, 2).join(", ") + " and " + (h.length - 2) + " more";
    if (h.length < 2) return h.join("");
    return h.slice(0, -1).join(", ") + " and " + h[h.length - 1];
  }
  function timeLeft(t) { return t >= 60 ? Math.floor(t / 60) + " h " + (t % 60 < 10 ? "0" : "") + (t % 60) + " min" : t + " min"; }

  // ── The state model ──────────────────────────────────────────────────
  // role: member | council. pop: the pop-up's request (roll | open | council | won | gone | several), null when none.
  // roll: the gauntlets' roll-off is called. council: the cloak is with the loot council. ans: the player's answers by drop id.
  var STATES = {
    "drops":            { role: "member", label: "Member: tonight's drops (window open)" },
    "roll-popup":       { role: "member", closed: true, roll: true, pop: "roll", chat: "rollcall", label: "Member: a roll-off you're in (pop-up)" },
    "rolled":           { role: "member", closed: true, roll: true, pop: "roll", ans: { gaunt: "rolled" }, chat: "rolled", label: "Member: after Roll" },
    "passed":           { role: "member", roll: true, ans: { gaunt: "passed" }, focus: "gaunt", label: "Member: after Pass (the row says so)" },
    "open-roll":        { role: "member", closed: true, open: true, pop: "open", chat: "opencall", label: "Member: an open roll (pop-up)" },
    "won":              { role: "member", closed: true, pop: "won", gauntWon: true, chat: "won", label: "Member: you won (pop-up)" },
    "awarded-first":    { role: "member", closed: true, pop: "gone", council: true, cloakDone: true, label: "Member: awarded before you answered" },
    "council-popup":    { role: "member", closed: true, council: true, pop: "council", label: "Member: Want it or Pass (pop-up)" },
    "wanted":           { role: "member", closed: true, council: true, pop: "council", ans: { cloak: "want" }, label: "Member: after Want it" },
    "boss-fight":       { role: "member", fight: true, label: "Boss fight: requests wait for its end" },
    "several":          { role: "member", closed: true, several: true, roll: true, council: true, pop: "several", chat: "after", label: "After the fight: three requests at once" },
    "popup-closed":     { role: "member", roll: true, council: true, mmHover: true, label: "Pop-up closed: answer in the row; the minimap count" },
    "council-popup-council": { role: "council", closed: true, council: true, pop: "council", label: "Council member: Want it, Pass or Vote (pop-up)" },
    "council-vote":     { role: "council", council: true, sel: "cloak", label: "Council member: the voting table, not voted yet" },
    "council-voted":    { role: "council", council: true, sel: "cloak", vote: "Ivo Marchbank", label: "Council member: voted, can change it" },
    "council-awarded":  { role: "council", council: true, sel: "cloak", vote: "Ivo Marchbank", cloakDone: true, label: "Council member: the loot master awards" },
    "council-removed":  { role: "member", wasCouncil: true, council: true, removed: true, top: true, label: "Taken off the council mid-vote" },
    "no-lm":            { role: "member", lm: "none", label: "No loot master" },
    "lm-no-addon":      { role: "member", lm: "noaddon", label: "Loot master without the add-on" },
    "lm-not-officer":   { role: "member", lm: "member", label: "Loot master's add-on has no reserves loaded" },
    "catching-up":      { role: "member", catching: true, label: "Joined late or /reload: getting tonight's loot" },
    "caught-up":        { role: "member", caught: true, roll: true, pop: "roll", top: true, label: "Joined late or /reload: caught up" },
    "update-notice":    { role: "member", closed: true, notice: "update", label: "Update notice (from the loot master's version)" },
    "empty":            { role: "member", none: true, label: "No loot yet tonight" },
    "crowded":          { role: "member", crowded: true, label: "Onyxia's Lair, 40 players: the most content" }
  };
  var S, stateName;

  // What the player has answered, and what is waiting for them.
  function ans(id) { return (S.ans || {})[id]; }
  function waiting() {
    var w = [];
    if (S.roll && !S.gauntWon && !ans("gaunt") && !S.fight) w.push("gaunt");
    if (S.council && !S.cloakDone && !ans("cloak") && !S.fight && S.role !== "council" && !S.removed) w.push("cloak");
    if (S.several && !ans("mantle")) w.push("mantle");
    if (S.open && !ans("brace")) w.push("brace");
    return w;
  }

  // ── Members' Loot ────────────────────────────────────────────────────
  function head() {
    var lm = S.lm === "none" ? '<span class="small">none yet</span>' : S.lm === "member" ? who("Brannoc Hale") : who(LM);
    return '<div class="sect-head"><div><h1 class="h1">Loot</h1></div><div class="run-meta"><div>Loot master: ' + lm + "</div></div></div>";
  }
  function banners() {
    var h = "";
    if (S.fight) h += note("warn", '<span class="w">Boss fight.</span> Roll-offs and loot council requests reach you when it ends.');
    if (S.removed) h += note("warn", '<span class="w">You\'re off the loot council.</span> ' + first(LM) + " took you off at 21:57. Your vote on Nightmare Cloak no longer counts.");
    else if (S.role === "council") h += note("info", "You're on the loot council tonight. Items the loot master sends to the council show here for your vote.");
    if (S.lm === "noaddon") h += note("warn", '<span class="w">' + LM + " is the loot master but doesn't have the add-on,</span> so drops and roll-offs can't show here. Watch raid chat, and type /roll when a roll-off names you.");
    if (S.lm === "member") h += note("warn", '<span class="w">Brannoc Hale is the loot master, but their add-on has no reserves loaded,</span> so it doesn\'t send drops or roll-offs. Watch raid chat, and type /roll when a roll-off names you.');
    if (S.caught) h += note("info", "Caught up with " + first(LM) + "'s loot: you joined after 2 bosses, so tonight's drops so far are below.", btn("quiet", "OK", { sm: true, act: "dismiss" }));
    return h;
  }
  function cloakInCouncil() { return S.council; }
  // A copy's second line, the player's buttons, its pills and its row tone.
  function row(d) {
    var m = me(), mine = d.who && d.who.indexOf(m) >= 0, a = ans(d.id), r = { acts: "", pills: "", tone: "", done: false };
    var kindWord = d.kind === "hr" || d.kind === "hrroll" ? "HR" : d.kind === "sr" || d.kind === "srroll" ? "SR" : "";
    if (mine && kindWord) r.pills += pill(kindWord.toLowerCase(), "Your " + kindWord);
    if (d.copy) r.pills += '<span class="tag">' + d.copy + "</span>";
    var rollBtns = function (id) { return btn("secondary", "Pass", { sm: true, act: "pass", id: id }) + btn("primary", "Roll", { sm: true, act: "roll", id: id, title: "The same as typing /roll." }); };
    var res = d.res;
    if (d.id === "gaunt" && S.gauntWon) res = { to: "Sefa Oakhollow", how: "soft reserve, roll 87" };
    if (d.id === "cloak" && S.cloakDone) res = { to: "Wilhelminaar Thistlewoode", how: "loot council" };
    if (res) {
      r.done = true;
      if (res.db) r.l2 = "Disenchant/bank: to " + who(res.db) + ".";
      else if (res.to === m) { r.l2 = "<b>You won it</b> (" + res.how + "). " + LM + " will trade it to you."; r.pills += pill("ok", "Won", true); r.t = d.t || 118; }
      else r.l2 = "Awarded to " + who(res.to) + " (" + res.how + ").";
      return r;
    }
    if (d.id === "cloak" && cloakInCouncil()) {
      r.pills += pill("council", "Loot council");
      if (S.role === "council") { r.l2 = "With the loot council: 3 want it, " + (S.vote ? "3" : "2") + " of 4 voted. You passed on it yourself."; return r; }
      if (a === "want") { r.l2 = "You want it. The council is voting."; r.acts = btn("quiet", "Pass instead", { sm: true, act: "pass", id: "cloak" }); return r; }
      if (a === "pass" || S.removed) { r.l2 = "You passed. The council is voting."; return r; }
      r.l2 = "With the loot council. Do you want it?";
      if (!S.fight) { r.acts = btn("secondary", "Pass", { sm: true, act: "pass", id: "cloak" }) + btn("primary", "Want it", { sm: true, act: "want", id: "cloak" }); r.tone = " warnrow"; }
      return r;
    }
    if (d.id === "mantle" && S.several) {
      r.pills += pill("council", "Loot council");
      if (a) { r.l2 = a === "want" ? "You want it. The council is voting." : "You passed. The council is voting."; return r; }
      r.l2 = "With the loot council. Do you want it?";
      r.acts = btn("secondary", "Pass", { sm: true, act: "pass", id: "mantle" }) + btn("primary", "Want it", { sm: true, act: "want", id: "mantle" }); r.tone = " warnrow";
      return r;
    }
    var called = (d.id === "gaunt" && S.roll) || (d.id === "brace" && S.open);
    if (called) r.pills += pill("neutral", "Rolling", true);
    if (d.kind === "hr" || d.kind === "sr") {
      var w = d.kind === "hr" ? "Hard reserve" : "Soft reserve";
      r.l2 = mine ? w + ": you. Waiting for the loot master to award it." : w + ": " + who(d.who[0]) + ". Waiting for the loot master.";
      return r;
    }
    var label = d.kind === "hrroll" ? "Hard reserve roll-off" : d.kind === "srroll" ? "Soft reserve roll-off" : "Open roll";
    if (!called) {
      r.l2 = d.kind === "open" ? "Nobody reserved it. An open roll when the loot master calls it." : label + ": " + people(d.who) + ". Waiting for the loot master to call it.";
      return r;
    }
    var inIt = d.kind === "open" || mine;
    if (!inIt) { r.l2 = label + ": " + people(d.who) + ". Rolling now."; return r; }
    if (a === "rolled") { r.l2 = "You rolled 87, the highest so far. 2 of 3 have rolled."; return r; }
    if (a === "passed") { r.l2 = "You passed. " + label + " for " + people(d.who.filter(function (n) { return n !== m; })) + "."; return r; }
    r.l2 = (d.kind === "open" ? "Open roll: anyone can roll." : label + ": " + people(d.who) + ".") + " Roll or pass.";
    r.acts = rollBtns(d.id); r.tone = " warnrow";
    return r;
  }
  function dropRow(d) {
    var r = row(d);
    var tl = r.t ? '<div class="tlcol"><span class="tl' + (r.t < 10 ? " stop" : r.t < 30 ? " warn" : "") + '">' + timeLeft(r.t) + '</span><div class="small">to trade</div></div>' : "";
    // Design A's version shows the player's own rows with design B's 3-unit bar; version B leaves the bar to the For you card.
    var tone = V === "a" ? r.tone : "";
    return '<div class="lrow' + tone + (r.done ? " done" : "") + '" data-row="' + d.id + '"><div class="main"><div class="what"><div class="l1">' + item(d.name, d.q) + r.pills + '</div><div class="l2">' + r.l2 + "</div></div>" + tl +
      (r.acts ? '<div class="acts">' + r.acts + "</div>" : "") + "</div>" + (S.sel === d.id && S.role === "council" && d.id === "cloak" ? councilInset() : "") + "</div>";
  }
  // Version B: what is waiting for the player and what is coming to them, above the list.
  function forYou() {
    var list = drops(), w = waiting(), h = "";
    var mineWon = list.filter(function (d) { var r = row(d); return r.t; });
    var rows = w.map(function (id) {
      var d = list.filter(function (x) { return x.id === id; })[0], r = row(d);
      return '<div class="fy"><div class="what"><div class="l1">' + item(d.name, d.q) + r.pills + '</div><div class="l2">' + r.l2 + '</div></div><div class="acts">' + r.acts + "</div></div>";
    }).concat(mineWon.map(function (d) {
      var r = row(d);
      return '<div class="fy"><div class="what"><div class="l1">' + item(d.name, d.q) + pill("ok", "Won", true) + '</div><div class="l2">' + LM + ' will trade it to you.</div></div><div class="tlcol"><span class="tl' + (r.t < 30 ? " warn" : "") + '">' + timeLeft(r.t) + '</span><div class="small">to trade</div></div></div>';
    }));
    h += '<div class="foryou"><div class="fyh"><span class="eyebrow">For you</span><span class="small">' + (w.length ? w.length + " waiting for your answer" : "Nothing waiting for your answer") + "</span></div>" +
      (rows.length ? rows.join("") : '<p class="small" style="margin:0">Your reserves tonight: ' + (me() === "Maelis Thornbury" ? "Rimeheart Pendant (HR)." : "Doomforged Gauntlets (SR), Chillwind Mantle (SR).") + "</p>") + "</div>";
    return h;
  }
  function lootBody() {
    var h = head() + banners();
    if (S.lm) return h + empty(S.lm === "none" ? "No loot master yet" : "Nothing to show",
      S.lm === "none" ? "Drops show here once the raid leader turns on master loot and names a loot master." : "Drops and roll-offs show here when the loot master's add-on sends them.");
    if (S.catching) return h + empty("Getting tonight's loot", "Getting tonight's drops so far from " + LM + ". They show here in a moment.");
    if (S.none) return h + empty("No loot yet tonight", "When the loot master takes a boss's drops, they show here with what happens to each.");
    if (V === "b") h += forYou();
    return h + '<div class="list">' + drops().map(dropRow).join("") + "</div>";
  }

  // The council's voting table: design B's council inset without the loot master's Award, Add someone by hand and Take it back.
  function councilInset() {
    var my = me(), vote = S.vote;
    var rows = [
      ["Wilhelminaar Thistlewoode", "Shroud of Dusk", 1, "HR", ["Ashla", "Corwin"]],
      ["Ivo Marchbank", "Tattered Cape", 1, "HR", []],
      ["Tessaly Quill", "Cloak of the Magi", 1, "–", []]
    ];
    rows.forEach(function (x) { if (x[0] === vote) x[4].push(first(my) + " (you)"); });
    var nVotes = 2 + (vote ? 1 : 0);
    if (S.cloakDone) {
      return '<div class="inset"><div class="ih"><b>Loot council</b><span>' + first(LM) + " awarded it to " + who("Wilhelminaar Thistlewoode") + " at 21:58 · votes: 3 of 4</span></div>" +
        '<table class="mini"><thead><tr><th>Wanted it</th><th>Wears now</th><th class="r">Won tonight</th><th>Reserve</th><th>Votes</th></tr></thead><tbody>' +
        rows.map(function (x, i) {
          return "<tr" + (i === 0 ? ' class="top"' : ' class="wait"') + "><td>" + cicon(x[0]) + who(x[0]) + '</td><td><span class="wear">' + x[1] + '</span></td><td class="r">' + x[2] + "</td><td>" +
            (x[3] === "HR" ? pill("hr", "HR") : '<span class="small">None</span>') + '</td><td><span class="num" style="color:var(--fg);font-weight:600;margin-right:6px">' + x[4].length + '</span><span class="votes">' +
            x[4].map(function (v) { return '<span class="vote' + (/you/.test(v) ? " me" : "") + '">' + v + "</span>"; }).join("") + "</span></td></tr>";
        }).join("") + '</tbody></table><div class="ia"><span class="small">Voting is over. Your vote for Ivo Marchbank is kept with the votes; only the award goes to the site.</span>' +
        btn("quiet", "Close", { sm: true, act: "unsel" }) + "</div></div>";
    }
    return '<div class="inset"><div class="ih"><b>Loot council</b><span>sent at 21:55 · 3 want it, 9 passed, 8 haven\'t answered (3 without the add-on) · votes: ' + nVotes + ' of 4</span></div>' +
      '<table class="mini"><thead><tr><th>Wants it</th><th>Wears now</th><th class="r">Won tonight</th><th>Reserve</th><th>Votes</th><th></th></tr></thead><tbody>' +
      rows.map(function (x) {
        var mineRow = x[0] === vote;
        return "<tr" + (mineRow ? ' class="top"' : "") + "><td>" + cicon(x[0]) + who(x[0]) + '</td><td><span class="wear">' + x[1] + '</span></td><td class="r">' + x[2] + "</td><td>" +
          (x[3] === "HR" ? pill("hr", "HR") : '<span class="small">None</span>') + '</td><td><span class="num" style="color:var(--fg);font-weight:600;margin-right:6px">' + x[4].length + '</span><span class="votes">' +
          x[4].map(function (v) { return '<span class="vote' + (/you/.test(v) ? " me" : "") + '">' + v + "</span>"; }).join("") + "</span></td><td>" +
          (mineRow ? '<span class="small">Your vote</span>' : btn("quiet", "Vote", { sm: true, act: "vote", id: x[0], aria: "Vote for " + x[0] })) + "</td></tr>";
      }).join("") + "</tbody></table>" +
      '<div class="ia"><span class="small">' + (vote ? "You can change your vote until the award. " : "Vote for one person. ") + (vote ? "Doran hasn't voted. " : "Doran and you haven't voted. ") +
      "Votes are open to the council. " + first(LM) + " awards: usually the most votes, and a tie is their call.</span></div></div>";
  }

  // ── The shell (design A, members' mode: no Group) ────────────────────
  function shell() {
    var sec = S.sec || "loot";
    var role = S.role === "council" ? pill("council", "Council") : pill("neutral", "Member");
    if (S.fight) role = pill("warn", "Boss fight", true) + role;
    return '<div class="win va" role="dialog" aria-label="Bureaucracy Forever">' +
      '<div class="hdr"><div class="brand"><img class="wordmark" src="' + IMG.wordmark + '" alt="Bureaucracy"></div><nav>' +
      ["loot", "settings"].map(function (s) { return '<a tabindex="0" data-sec="' + s + '" class="' + (sec === s ? "sel" : "") + '">' + { loot: "Loot", settings: "Settings" }[s] + "</a>"; }).join("") +
      '</nav><div class="right">' + role + '<button class="xbtn" data-act="close" aria-label="Close">×</button></div></div>' +
      '<div class="content"><div class="scroll">' + (sec === "settings" ? settingsBody() : lootBody()) + '</div><div class="sbar"><i></i></div></div></div>';
  }
  function settingsBody() {
    return '<div class="sect-head"><div><h1 class="h1">Settings</h1></div></div>' + empty("Settings", "Design A's members' Settings, unchanged.");
  }

  // ── The pop-up outside the window ────────────────────────────────────
  var WORN = { "Sefa Oakhollow": ["Stormweave Cloak", "rare"], "Maelis Thornbury": ["Cloak of the Wild Hunt", "epic"] };
  // One request's body: its eyebrow, the item, the sentence, and its buttons.
  function request(id, compact) {
    var m = me(), a = ans(id);
    if (id === "gaunt") {
      var called = { eb: "Roll-off", item: item("Doomforged Gauntlets", "epic"), pill: pill("sr", "Your SR") };
      if (a === "rolled") return Object.assign(called, { pill: pill("neutral", "Rolled", true), text: "You rolled <b>87</b>, the highest so far. 2 of 3 have rolled.", small: "This closes when the loot master awards it.", acts: "" });
      if (a === "passed") return Object.assign(called, { pill: pill("neutral", "Passed", true), text: "You passed.", acts: "" });
      return Object.assign(called, { text: "Soft reserve roll-off for you, " + who("Tessaly Quill") + " and " + who("Doran Fairweather") + ".",
        small: compact ? "" : "Roll is the same as typing /roll, which counts too.", acts: btn("secondary", "Pass", { sm: compact, act: "pass", id: "gaunt" }) + btn("primary", "Roll", { sm: compact, act: "roll", id: "gaunt" }) });
    }
    if (id === "brace") {
      var o = { eb: "Open roll", item: item("Felbark Bracers", "rare"), pill: "" };
      if (a === "rolled") return Object.assign(o, { pill: pill("neutral", "Rolled", true), text: "You rolled <b>44</b>. 6 have rolled so far.", small: "This closes when the loot master awards it.", acts: "" });
      return Object.assign(o, { text: "Nobody reserved it, so anyone can roll.", small: "Roll is the same as typing /roll, which counts too.",
        acts: btn("secondary", "Pass", { act: "pass", id: "brace" }) + btn("primary", "Roll", { act: "roll", id: "brace" }) });
    }
    if (id === "cloak" || id === "mantle") {
      var nm = id === "cloak" ? "Nightmare Cloak" : "Mantle of the Dreadlord", slot = id === "cloak" ? "Back" : "Shoulder";
      var worn = id === "cloak" ? WORN[m] : ["Mantle of the Cinderfall", "rare"];
      var c = { eb: "Loot council", item: item(nm, "epic"), pill: '<span class="tag">' + slot + "</span>" };
      var wears = '<div class="wearline"><span class="small">You wear</span>' + item(worn[0], worn[1]) + "</div>";
      if (a === "want") return Object.assign(c, { pill: pill("ok", "Sent", true), text: "You want it. The council sees it with your " + esc(worn[0]) + ".", small: "The loot master awards once the council has voted.",
        acts: btn("quiet", "Pass instead", { act: "pass", id: id }) });
      if (a === "pass") return Object.assign(c, { pill: pill("neutral", "Passed", true), text: "You passed.", acts: "" });
      var council = S.role === "council";
      return Object.assign(c, { text: first(LM) + " sent this to the loot council. Do you want it?", extra: wears,
        small: compact ? "" : "Want it sends what you wear in this slot to the council." + (council ? " You're on the council: Vote opens Loot at this item." : ""),
        acts: (council ? btn("quiet", "Vote", { sm: compact, act: "open-vote" }) : "") + btn("secondary", "Pass", { sm: compact, act: "pass", id: id }) + btn("primary", "Want it", { sm: compact, act: "want", id: id }) });
    }
    return null;
  }
  function popBox(inner, label, wide) {
    return '<div class="popup mpop' + (wide ? " tall" : "") + '" role="dialog" aria-label="' + esc(label) + '"><button class="xbtn" data-act="pop-close" aria-label="Close" title="Hides it. You can still answer in Loot.">×</button>' + inner + "</div>";
  }
  function one(r) {
    return '<div class="ph"><span class="eyebrow">' + r.eb + "</span></div>" + '<div class="pitem">' + r.item + r.pill + "</div>" +
      '<p class="body" style="margin-top:6px">' + r.text + "</p>" + (r.extra || "") + (r.small ? '<p class="small" style="margin-top:6px">' + r.small + "</p>" : "") +
      (r.acts ? '<div class="acts">' + r.acts + "</div>" : "");
  }
  function popup() {
    if (!S.pop) return "";
    if (S.pop === "won") {
      return popBox('<div class="ph"><span class="eyebrow">You won</span></div><div class="pitem">' + item("Doomforged Gauntlets", "epic") + pill("ok", "Won", true) + "</div>" +
        '<p class="body" style="margin-top:6px">' + who(LM) + " will trade it to you.</p>" +
        '<div class="wearline"><span class="small">Trade time left</span><span class="tl">1 h 58 min</span></div>' +
        '<p class="small" style="margin-top:6px">Stay near ' + first(LM) + " when they open a trade with you, then click Trade.</p>" +
        '<div class="acts">' + btn("primary", "OK", { act: "pop-close" }) + "</div>", "You won");
    }
    if (S.pop === "gone") {
      return popBox('<div class="ph"><span class="eyebrow">Loot council</span></div><div class="pitem">' + item("Nightmare Cloak", "epic") + pill("neutral", "Awarded", true) + "</div>" +
        '<p class="body" style="margin-top:6px">Awarded to ' + who("Wilhelminaar Thistlewoode") + " before you answered.</p>" +
        '<div class="acts">' + btn("primary", "OK", { act: "pop-close" }) + "</div>", "Awarded");
    }
    if (S.pop === "several") {
      var ids = ["gaunt", "cloak", "mantle"];
      if (V === "a") {
        // Version A: one pop-up, each request a block with its own buttons; answered ones fold to a line.
        var open = ids.filter(function (id) { return !ans(id); }).length;
        return popBox('<div class="ph"><span class="eyebrow">For you</span><span class="small">' + (open ? open + " waiting" : "All answered") + "</span></div>" +
          ids.map(function (id) {
            var r = request(id, true);
            if (ans(id)) return '<div class="preq done"><div class="pitem">' + r.item + r.pill + "</div></div>";
            return '<div class="preq"><div class="pitem">' + r.item + r.pill + '</div><p class="small" style="margin-top:3px;color:var(--fg-2)">' + r.text + "</p>" + (r.extra || "") + '<div class="acts">' + r.acts + "</div></div>";
          }).join("") + '<p class="small" style="margin-top:8px">Roll is the same as typing /roll. Want it sends what you wear in that slot.</p>', "Waiting for you", true);
      }
      // Version B: one request at a time, the next shown once this one is answered.
      var left = ids.filter(function (id) { return !ans(id); });
      if (!left.length) return "";
      var cur = left[0], k = ids.indexOf(cur) + 1, r1 = request(cur);
      r1.eb = r1.eb + " · " + k + " of 3";
      var next = left.slice(1).map(function (id) { return { gaunt: "Doomforged Gauntlets", cloak: "Nightmare Cloak", mantle: "Mantle of the Dreadlord" }[id]; });
      return popBox(one(r1) + (next.length ? '<p class="small next">Next: ' + next.join(", ") + "</p>" : ""), "Waiting for you");
    }
    var id = { roll: "gaunt", open: "brace", council: "cloak" }[S.pop];
    return popBox(one(request(id)), "Waiting for you");
  }

  // ── On the screen, outside the window ────────────────────────────────
  function minimapButton() {
    var n = S.pop ? 0 : waiting().length; // requests waiting for the player's answer, once the pop-up is closed
    var h = '<button class="mmb' + (S.mmHover ? " hover" : "") + '" data-act="mmb" aria-label="Bureaucracy Forever: open or close the window" style="background-image:url(' + IMG.logo + ')">' + (n ? '<span class="badge">' + n + "</span>" : "") + "</button>";
    if (S.mmHover) h += '<div class="tip" style="right:58px;top:132px;max-width:280px"><div class="t1">Bureaucracy Forever</div><div class="t2">' + n + ' waiting for your answer.</div><div class="t2">Click to open or close the window.</div><div class="t3">Drag to move this button.</div></div>';
    return h;
  }
  function gameChat() {
    var lines = ['<div class="sys">' + (S.crowded ? "Onyxia" : "Kaz'rogal") + " has been defeated.</div>"];
    var call = '<div class="raid">[Raid] Ashla Brightwater: Doomforged Gauntlets: soft reserve roll-off for Sefa Oakhollow, Tessaly Quill, Doran Fairweather. /roll now.</div>';
    if (S.chat === "rollcall") lines.push(call);
    if (S.chat === "rolled") lines.push(call, '<div class="sys">Sefa Oakhollow rolls 87 (1-100)</div>', '<div class="sys">Tessaly Quill rolls 42 (1-100)</div>');
    if (S.chat === "opencall") lines.push('<div class="raid">[Raid] Ashla Brightwater: Felbark Bracers: open roll. /roll now.</div>');
    if (S.chat === "won") lines.push('<div class="raid">[Raid] Ashla Brightwater: Doomforged Gauntlets -> Sefa Oakhollow (soft reserve, 87)</div>');
    if (S.chat === "after") lines.push(call, '<div class="raid">[Raid] Ashla Brightwater: Nightmare Cloak and Mantle of the Dreadlord go to the loot council.</div>');
    return '<div class="g-chat">' + lines.join("") + '<div style="color:#ffffff55;font-size:11px">Chat (the game\'s)</div></div>';
  }
  function updateNotice() {
    return '<div class="notice" role="dialog" aria-label="A newer version is out"><button class="xbtn" data-act="notice-close" aria-label="Close">×</button>' +
      '<h2 class="h2">A newer version is out</h2><p class="body" style="margin-top:8px">The loot master, ' + who(LM) + ", has version 2.1.0 of the add-on; you have 2.0.0. Download it from the page below and install it after the raid.</p>" +
      '<div style="height:12px"></div><label class="field-label">Download page</label><div class="input ro" tabindex="0" role="textbox" aria-readonly="true" aria-label="Download page"><span style="background:var(--teal-dim);color:var(--fg)">github.com/robpaolella/bureaucracy-forever-addon/releases/latest</span></div>' +
      '<div class="field-hint">Press Ctrl+C to copy the address.</div><div class="acts">' + btn("primary", "OK", { act: "notice-close" }) + "</div></div>";
  }

  // ── Render ───────────────────────────────────────────────────────────
  function render() {
    var scr = document.getElementById("screen");
    var h = '<div class="minimap"><div class="zone">' + (S.crowded ? "Onyxia's Lair" : "Hyjal Summit") + '</div></div><div class="actionbar">' + new Array(12).join("<i></i>") + "</div>" +
      '<div class="world-note">Game world (backdrop for the prototype only)</div>';
    h += minimapButton();
    h += gameChat();
    if (!S.closed) h += shell();
    h += popup();
    if (S.notice === "update") h += updateNotice();
    scr.innerHTML = h;
    var sc = scr.querySelector(".scroll");
    if (sc) {
      // Scroll to what the state is about, unless its point is the note at the top.
      var target = S.top ? null : S.sel ? scr.querySelector(".inset") : S.focus ? scr.querySelector('[data-row="' + S.focus + '"]') : scr.querySelector(".lrow.warnrow");
      if (target) {
        var rowEl = target.closest(".lrow") || target, y = 0;
        for (var el = rowEl; el && el !== sc; el = el.offsetParent) y += el.offsetTop;
        if (el !== sc) y = rowEl.getBoundingClientRect().top - sc.getBoundingClientRect().top + sc.scrollTop;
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
    var t = e.target.closest("[data-sec],[data-act]");
    if (!S || !t) return;
    if (t.getAttribute("aria-disabled") === "true") return;
    if (t.dataset.sec) { S.sec = t.dataset.sec; return render(); }
    var a = t.dataset.act, id = t.dataset.id;
    S.ans = S.ans || {};
    if (a === "close") { S.closed = true; return render(); }
    if (a === "mmb") { S.closed = !S.closed; S.mmHover = false; return render(); }
    if (a === "notice-close") { S.notice = null; return render(); }
    if (a === "dismiss") { S.caught = false; return render(); }
    if (a === "unsel") { S.sel = null; return render(); }
    // Closing a pop-up only hides it: what it asked stays answerable in Loot, and the minimap counts it.
    if (a === "pop-close") { S.pop = null; return render(); }
    if (a === "roll") { S.ans[id] = "rolled"; if (id === "gaunt") S.chat = S.chat === "after" ? S.chat : "rolled"; return after(id); }
    if (a === "pass") { S.ans[id] = id === "gaunt" || id === "brace" ? "passed" : "pass"; return after(id); }
    if (a === "want") { S.ans[id] = "want"; return after(id); }
    if (a === "vote") { S.vote = id; return render(); }
    if (a === "open-vote") { S.pop = null; S.closed = false; S.sec = "loot"; S.sel = "cloak"; return render(); }
  });
  // After an answer: the pop-up shows the answer (one request), moves on (version B's queue) or folds the answered block (version A).
  function after() {
    if (S.pop === "several" && V === "b" && !waiting().length) S.pop = null;
    if (S.pop && S.pop !== "several" && (S.ans.gaunt === "passed" || S.ans.brace === "passed" || S.ans.cloak === "pass")) S.pop = null; // Pass closes it: nothing more to show
    render();
  }
  document.addEventListener("keydown", function (e) {
    if (e.key === "Escape" && S) {
      if (S.notice) S.notice = null; else if (S.pop) S.pop = null; else S.closed = true;
      render();
    }
    if ((e.key === "Enter" || e.key === " ") && e.target.matches("[data-sec]")) { e.preventDefault(); e.target.click(); }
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
