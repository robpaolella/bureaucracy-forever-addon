/* Design #198: the Roster tab and its invites (covers #199, #200 and, through #200, #201).
   Sample data only (made-up names). Shared content and wording; each version (RT_V) decides
   only how the roster and stand-by are laid out. */

const RT_SELF = "Konvett Konvett";
const RT_RAID = "Molten Core, Thu 10 Dec";
const RT_RAID2 = "Onyxia's Lair, Thu 10 Dec";
const RT_ROLE = { tank: "Tank", healer: "Healer", dps: "DPS" };
const RT_ROLES = { tank: "Tanks", healer: "Healers", dps: "DPS" };

/* The site's lists (ADDON-SPEC 3.1 as #760 sets it out): roster in the raid page's order, stand-by
   in the officers' place-in-line order, roles in raid order. */
const RT_TYPICAL = {
  roster: [
    ["Konvett Konvett", "tank"], ["Bram Ironvein", "tank"], ["Pell Harrow", "tank"], ["Ardan Vey", "tank"],
    ["Seraphine Ashdown", "healer"], ["Mirel Stone", "healer"], ["Rhona Teague", "healer"], ["Fenna Lark", "healer"],
    ["Hollis Grey", "healer"], ["Celwen Thorne", "healer"], ["Wren Calder", "healer"], ["Ostrin Pike", "healer"],
    ["Ashla Brightwater", "dps"], ["Doran Vale", "dps"], ["Tovin Hale", "dps"], ["Kessa Moorfield", "dps"],
    ["Lyra Dawnmere", "dps"], ["Garrick Fenn", "dps"], ["Ysolde Marr", "dps"], ["Quill Ashby", "dps"],
    ["Silas Crane", "dps"], ["Vena Holt", "dps"], ["Edric Moss", "dps"], ["Bellis Rook", "dps"],
    ["Corwin Slate", "dps"], ["Maren Dusk", "dps"], ["Tamsin Reed", "dps"], ["Orla Finch", "dps"],
    ["Jory Blackwood", "dps"], ["Nessa Quill", "dps"], ["Halden Frost", "dps"], ["Ivo Marsh", "dps"],
  ],
  standby: [["Gideon Ashford", "tank"], ["Liora Fenwick", "healer"], ["Ruben Thatch", "dps"], ["Selka Morrow", "dps"], ["Abel Wynn", "dps"]],
};
/* Maximum: 40 on the roster, 12 on stand-by, long names (12 letters each part at most). */
const RT_LONG = ["Bartholomewe Featherstone", "Maximiliane Throckmorton", "Evangelinee Blackthornes", "Christabelle Wintersmithe"];
const RT_CROWDED = (() => {
  const roster = RT_TYPICAL.roster.slice();
  roster.splice(4, 0, ["Bartholomewe Featherstone", "tank"]);
  roster.splice(13, 0, ["Maximiliane Throckmorton", "healer"], ["Aldric Penhallow", "healer"]);
  roster.push(["Evangelinee Blackthornes", "dps"], ["Rowan Ashgrove", "dps"], ["Petra Lindqvist", "dps"], ["Cassian Holloway", "dps"], ["Briony Calloway", "dps"]);
  const standby = [["Gideon Ashford", "tank"], ["Torvald Brightmane", "tank"], ["Liora Fenwick", "healer"], ["Christabelle Wintersmithe", "healer"],
    ["Ines Harrowgate", "healer"], ["Ruben Thatch", "dps"], ["Selka Morrow", "dps"], ["Abel Wynn", "dps"], ["Dagny Stormvale", "dps"],
    ["Emrys Coldwater", "dps"], ["Fiora Nightingale", "dps"], ["Hamish Oakhart", "dps"]];
  return { roster, standby };
})();

/* Onyxia's Lair later the same night: a smaller roster that shares most names. */
const RT_ONY = {
  roster: RT_TYPICAL.roster.filter(([n]) => !["Hollis Grey", "Tamsin Reed", "Orla Finch", "Jory Blackwood", "Nessa Quill", "Halden Frost", "Ivo Marsh"].includes(n))
    .concat([["Abel Wynn", "dps"]]),
  standby: [["Gideon Ashford", "tank"], ["Ruben Thatch", "dps"], ["Tamsin Reed", "dps"]],
};

/* Each person's state: out (not in the group), invited, in, declined, noanswer, notfound, other (in another group), full, you. */
const RT_BADGE = {
  out: ["open", "Not in group", ""],
  invited: ["practice", "Invited", "waiting for an answer"],
  in: ["ok", "In group", ""],
  declined: ["bad", "Declined", ""],
  noanswer: ["warn", "No answer", "the invite ran out after 2 min"],
  notfound: ["bad", "Not found", "offline, or no one by that name"],
  other: ["warn", "In another group", ""],
  full: ["bad", "Raid full", "no place left"],
  you: ["you", "You", ""],
};

/* The typical mid-raid picture: every state at once. */
const RT_MIXED = {
  "Ardan Vey": "declined", "Fenna Lark": "invited", "Celwen Thorne": "noanswer", "Kessa Moorfield": "notfound",
  "Garrick Fenn": "other", "Silas Crane": "invited", "Corwin Slate": "noanswer",
  "Gideon Ashford": "invited", "Ruben Thatch": "in",
};
const RT_FIRST4 = ["Bram Ironvein", "Pell Harrow", "Ardan Vey", "Seraphine Ashdown"];

function rtGroupLine(g) {
  if (g.kind === "none") return "You're not in a group";
  return g.kind === "party" ? `Party: ${g.n} of 5` : `Raid group: ${g.n} of 40`;
}

/* What each state shows. */
function rtModel(state) {
  const m = {
    state, raid: RT_RAID, source: "helper", lists: RT_TYPICAL, status: {}, defaultSt: "out",
    group: { kind: "none", n: 1 }, skip: true, button: null, notes: [], rights: null, picker: false,
  };
  const st = (s) => Object.assign(m.status, s);
  const allIn = () => { for (const [n] of m.lists.roster) m.status[n] = "in"; };
  switch (state) {
    case "invite-start": break;
    case "auto-party": case "click-party":
      for (const n of RT_FIRST4) m.status[n] = "invited";
      m.group = { kind: "none", n: 1 };
      m.notes.push(["", state === "auto-party"
        ? "Invited 4: a party holds 5. When the first one joins, the party becomes a raid and the other 27 are invited."
        : "Invited 4: a party holds 5. When the first one joins, the party becomes a raid; then press Invite the rest."]);
      m.button = state === "auto-party"
        ? { label: "Invite roster", disabled: true, why: "27 more are invited as soon as the party is a raid." }
        : { label: "Invite the rest (27)", disabled: true, why: "Ready when the party is a raid." };
      break;
    case "auto-raid":
      for (const [n] of m.lists.roster) m.status[n] = "invited";
      st({ "Bram Ironvein": "in", "Pell Harrow": "in", "Seraphine Ashdown": "in", "Ardan Vey": "declined" });
      m.group = { kind: "raid", n: 4 };
      m.notes.push(["good", "The party is now a raid. The other 27 have been invited."]);
      break;
    case "click-raid":
      for (const n of RT_FIRST4) m.status[n] = "in";
      st({ "Ardan Vey": "declined" });
      m.group = { kind: "raid", n: 4 };
      m.notes.push(["good", "The party is now a raid. Press Invite the rest to invite the other 27."]);
      m.button = { label: "Invite the rest (27)", hot: true, goto: "typical" };
      break;
    case "refused":
      for (const n of RT_FIRST4) m.status[n] = "in";
      st({ "Ardan Vey": "declined" });
      m.group = { kind: "party", n: 4 };
      m.notes.push(["bad", "The game didn't turn the party into a raid, so the other 27 weren't invited. Turn it into a raid from the game's party menu, then press Invite roster again."]);
      break;
    case "typical": case "skip-off":
      allIn(); st(RT_MIXED); m.group = { kind: "raid", n: 26 };
      if (state === "skip-off") m.skip = false;
      break;
    case "unmatched":
      allIn(); st(RT_MIXED); m.group = { kind: "raid", n: 26 };
      m.notes.push(["", `The game said <span class="sysq">"Cannot find player 'Vey'."</span> It didn't match anyone on this list.`, true]);
      break;
    case "stopped":
      allIn(); st(RT_MIXED); m.group = { kind: "raid", n: 26 };
      for (const n of ["Celwen Thorne", "Kessa Moorfield", "Garrick Fenn", "Corwin Slate"]) m.status[n] = "out";
      m.rights = "raid";
      m.notes.push(["warn", "Invites stopped: you're no longer the raid leader or an assistant. 4 people weren't invited."]);
      break;
    case "done":
      allIn(); st({ "Ardan Vey": "declined", "Gideon Ashford": "in", "Ruben Thatch": "in" }); m.group = { kind: "raid", n: 33 };
      break;
    case "full":
      m.lists = RT_CROWDED; allIn();
      st({ "Rowan Ashgrove": "invited", "Petra Lindqvist": "invited", "Cassian Holloway": "full", "Briony Calloway": "full", "Ivo Marsh": "full" });
      m.group = { kind: "raid", n: 38 };
      m.notes.push(["warn", "The raid is full: 38 in the group (3 of them not on this roster) and 2 invites waiting make 40. 3 people weren't invited."]);
      break;
    case "norights":
      allIn(); st(RT_MIXED); m.group = { kind: "raid", n: 26 }; m.rights = "raid";
      break;
    case "norights-party":
      m.group = { kind: "party", n: 3 }; m.rights = "party";
      st({ "Bram Ironvein": "in", "Seraphine Ashdown": "in" });
      break;
    case "fight":
      allIn(); st(RT_MIXED); m.group = { kind: "raid", n: 26 }; m.rights = "fight";
      break;
    case "crowded":
      m.lists = RT_CROWDED; m.group = { kind: "raid", n: 29 }; allIn();
      st(RT_MIXED); st({ "Bartholomewe Featherstone": "invited", "Evangelinee Blackthornes": "noanswer", "Rowan Ashgrove": "out", "Petra Lindqvist": "out", "Cassian Holloway": "out" });
      break;
    case "pick-open": allIn(); st(RT_MIXED); m.group = { kind: "raid", n: 26 }; m.picker = true; m.pickBack = "typical"; break;
    case "pick-other": case "pick-other-open":
      m.raid = RT_RAID2; m.lists = RT_ONY; allIn(); st(RT_MIXED); st({ "Abel Wynn": "out", "Gideon Ashford": "out", "Ruben Thatch": "in" });
      m.group = { kind: "raid", n: 26 };
      if (state === "pick-other-open") { m.picker = true; m.pickBack = "pick-other"; }
      break;
    case "pick-tie": m.raid = null; break;
    case "pasted": m.source = "paste"; break;
    case "empty-roster": m.lists = { roster: [], standby: RT_TYPICAL.standby }; break;
    case "empty-standby": m.lists = { roster: RT_TYPICAL.roster, standby: [] }; break;
    case "no-raid": m.empty = "noraid"; m.raid = null; break;
    case "no-lists-paste": m.empty = "nolists"; m.source = "paste"; break;
    case "no-lists-helper": m.empty = "nolists"; break;
  }
  Object.assign(m, VIEW.rt || {});
  m.status[RT_SELF] = "you";
  const people = (list, standby) => list.map(([name, role]) => ({ name, role, standby, st: m.status[name] || m.defaultSt }));
  m.roster = m.raid && !m.empty ? people(m.lists.roster, false) : [];
  m.standby = m.raid && !m.empty ? people(m.lists.standby, true) : [];
  m.canInvite = !m.rights && !!m.raid && !m.empty;
  const reinvite = (p) => p.st === "out" || p.st === "noanswer" || p.st === "notfound" || p.st === "other" || p.st === "declined";
  const batch = m.roster.filter((p) => reinvite(p) && !(m.skip && p.st === "declined"));
  if (!m.button) {
    const why = { raid: "Only the raid leader or an assistant can invite.", party: "Only the party leader can invite.", fight: "Invites wait until the boss fight ends." }[m.rights];
    const declined = m.roster.filter((p) => p.st === "declined").length;
    if (!m.raid || m.empty) m.button = { label: "Invite roster", disabled: true, why: "No roster loaded." };
    else if (why) m.button = { label: "Invite roster", disabled: true, why };
    else if (state === "full") m.button = { label: "Invite roster", disabled: true, why: "The raid is full." };
    else if (!m.roster.length) m.button = { label: "Invite roster", disabled: true, why: "No one is on the roster." };
    else if (!batch.length) m.button = { label: "Invite roster", disabled: true, why: `Everyone is in the group or has an invite waiting${declined && m.skip ? `, except ${declined} who declined` : ""}.` };
    else m.button = { label: `Invite roster (${batch.length})`, goto: state === "invite-start" ? "auto-party" : "" };
  }
  m.rowInvite = (p) => m.canInvite && state !== "full" && reinvite(p) && !(m.button && m.button.disabled && /party is a raid/.test(m.button.why || ""));
  return m;
}

/* ----- Shared parts ----- */
function rtBadge(p) {
  const [k, label, hint] = RT_BADGE[p.st];
  return `<span class="rt-state"><span class="mode ${k}">${esc(label)}</span>${hint ? `<span class="hint rt-hint">${esc(hint)}</span>` : ""}</span>`;
}
function rtName(p) {
  const out = p.st !== "in" && p.st !== "you";
  return `<span class="rt-name ${out ? "rt-out" : ""}" title="${esc(p.name)}">${esc(p.name)}</span>`;
}
function rtAction(p, m, short) {
  if (p.st === "you" || p.st === "in" || p.st === "invited") return "";
  if (p.st === "full") return "";
  const ok = m.rowInvite(p);
  return btn(p.st === "out" || short ? "Invite" : "Invite again", { size: "tiny", disabled: !ok, title: ok ? "" : m.button.why });
}
function rtCheck(on) {
  return `<button type="button" class="rt-check" role="checkbox" aria-checked="${on}" data-rt-skip="${on ? 0 : 1}">
    <img alt="" src="${on ? ASSET.check : ASSET.checkUp}" width="22" height="22" style="background:url(${ASSET.checkUp}) 0 0/22px"><span class="gold">Skip people who declined</span></button>`;
}
function rtPicker(m) {
  const menu = m.picker ? `<div class="tip menu rt-menu" role="listbox" aria-label="Raid">
      <div class="menu-title">Show the roster of</div>
      <button type="button" class="mi ${m.raid === RT_RAID ? "sel" : ""}" role="option" aria-selected="${m.raid === RT_RAID}" data-goto="typical"><span class="chk ${m.raid === RT_RAID ? "on" : ""}"></span>${esc(RT_RAID)} <span class="grey small narrow">· the group's raid</span></button>
      <button type="button" class="mi ${m.raid === RT_RAID2 ? "sel" : ""}" role="option" aria-selected="${m.raid === RT_RAID2}" data-goto="pick-other"><span class="chk ${m.raid === RT_RAID2 ? "on" : ""}"></span>${esc(RT_RAID2)} <span class="grey small narrow">· starts 22:00</span></button>
      <div class="hint small rt-menu-foot">Only changes what this tab shows. The group's raid stays as it is.</div></div>` : "";
  const label = m.raid ? esc(m.raid) : "Choose a raid";
  return `<span class="rt-dd-wrap"><button type="button" class="dd" aria-haspopup="listbox" aria-expanded="${m.picker}" data-goto="${m.picker ? m.pickBack : m.raid === RT_RAID2 ? "pick-other-open" : "pick-open"}">${label}</button>${menu}</span>`;
}
function rtAsOf(m) {
  if (!m.raid || m.empty) return "";
  return m.source === "paste"
    ? `<span class="hint">Roster as of 19:28, pasted 19:42. Paste again from the site for the latest.</span>`
    : `<span class="hint">Roster as of ${m.raid === RT_RAID2 ? "19:31" : "19:28"}, from the helper. /reload for the latest.</span>${m.raid === RT_RAID2 ? `<span class="amber rt-other">Not the group's raid: the group's raid is still ${esc(RT_RAID)}.</span>` : ""}`;
}
function rtControls(m) {
  const b = m.button;
  const bar = `<div class="row rt-bar">${`<span class="${b.hot ? "rt-hot" : ""}">${btn(b.label, { goto: b.goto || "", disabled: b.disabled })}</span>`}
    ${m.raid && !m.empty ? rtCheck(m.skip) : ""}
    ${b.why ? `<span class="hint rt-why">${esc(b.why)}</span>` : ""}<span class="spacer"></span><span class="hint">${esc(rtGroupLine(m.group))}</span></div>`;
  return `<div class="row rt-top"><span class="gold rt-label">Raid:</span>${rtPicker(m)}${rtAsOf(m)}</div>${bar}
    ${m.notes.map(([k, t, clear]) => `<div class="note-bar ${k} rt-note"><span>${t}</span>${clear ? btn("Clear", { size: "tiny" }) : ""}</div>`).join("")}`;
}
function rtEmpty(m) {
  const box = (title, text, extra = "") => `<div class="col rt-emptybox"><div class="gold" style="font-size:15px">${title}</div><div class="hint" style="max-width:420px">${text}</div>${extra}</div>`;
  if (m.empty === "noraid") return box("No raids loaded", "Start the desktop helper and type /reload, or paste a raid's reserves on the Sync tab.", `<div style="margin-top:8px">${btn("Go to Sync")}</div>`);
  if (m.empty === "nolists" && m.source === "paste") return box(`This copy of ${esc(RT_RAID)} has no roster`,
    "It was pasted before rosters were added. On the guild site, open the raid, choose <b class=\"white\">Copy reserves</b> and paste it again on the Sync tab.", `<div style="margin-top:8px">${btn("Go to Sync")}</div>`);
  if (m.empty === "nolists") return box(`The helper's copy of ${esc(RT_RAID)} has no roster`, "Type /reload to load it again. If it still has no roster, update the desktop helper.");
  if (!m.raid) return box("Choose a raid", "Two raids are loaded for tonight. Choose which roster to show.");
  return "";
}
function rtNone(text) { return `<div class="hint rt-none">${esc(text)}</div>`; }
function rtCount(list) {
  const n = list.length, inn = list.filter((p) => p.st === "in" || p.st === "you").length;
  return `<span class="grey small narrow">· ${n} · ${inn} in group</span>`;
}

/* ----- The three layouts ----- */
const RT_V = {};

/* A: one scrolling list with role headings, stand-by last. */
RT_V.a = {
  name: "One list with role headings",
  blurb: "One scrolling list: Tanks, Healers and DPS headings like the Awards tab's boss headings, then Stand-by with each person's role.",
  body(m) {
    let rows = "";
    for (const r of ["tank", "healer", "dps"]) {
      const g = m.roster.filter((p) => p.role === r);
      if (!g.length) continue;
      rows += `<tr class="group"><td colspan="3">${RT_ROLES[r]} ${rtCount(g)}</td></tr>`;
      rows += g.map((p) => `<tr><td class="rt-c-name">${rtName(p)}</td><td>${rtBadge(p)}</td><td class="rt-c-act">${rtAction(p, m)}</td></tr>`).join("");
    }
    if (!m.roster.length) rows += `<tr class="group"><td colspan="3">Roster</td></tr><tr><td colspan="3">${rtNone("No one is on the roster yet.")}</td></tr>`;
    rows += `<tr class="group"><td colspan="3">Stand-by ${m.standby.length ? `<span class="grey small narrow">· ${m.standby.length} · in the site's order</span>` : ""}</td></tr>`;
    rows += m.standby.length ? m.standby.map((p) => `<tr><td class="rt-c-name">${rtName(p)} <span class="grey small narrow">${RT_ROLE[p.role]}</span></td><td>${rtBadge(p)}</td><td class="rt-c-act">${rtAction(p, m)}</td></tr>`).join("")
      : `<tr><td colspan="3">${rtNone("No one is on stand-by.")}</td></tr>`;
    return `<div class="rt-scroll rt-a"><table class="list"><tbody>${rows}</tbody></table></div>`;
  },
};

/* B: roster and stand-by side by side, each scrolling; role as a column. */
RT_V.b = {
  name: "Roster and stand-by side by side",
  blurb: "Two columns: the roster on the left with a role column, stand-by on the right, each scrolling on its own.",
  body(m) {
    const table = (list, empty) => list.length
      ? `<table class="list"><thead><tr><th>Character</th><th>Role</th><th>State</th><th></th></tr></thead><tbody>${list.map((p) =>
          `<tr><td class="rt-c-name">${rtName(p)}</td><td class="grey narrow">${RT_ROLE[p.role]}</td><td>${rtBadge(p)}</td><td class="rt-c-act">${rtAction(p, m, true)}</td></tr>`).join("")}</tbody></table>`
      : rtNone(empty);
    return `<div class="rt-b">
      <section class="rt-col"><div class="gold rt-colhead">Roster ${m.roster.length ? rtCount(m.roster) : ""}</div><div class="rt-scroll">${table(m.roster, "No one is on the roster yet.")}</div></section>
      <section class="rt-col rt-col-sb"><div class="gold rt-colhead">Stand-by ${m.standby.length ? `<span class="grey small narrow">· ${m.standby.length} · site's order</span>` : ""}</div><div class="rt-scroll">${table(m.standby, "No one is on stand-by.")}</div></section></div>`;
  },
};

/* C: compact role columns that fit 40 without scrolling; state as a coloured dot, legend below. */
const RT_SHORT = { in: "In group", out: "Not in group", invited: "Invited", declined: "Declined", noanswer: "No answer", notfound: "Not found", other: "Other group", full: "Raid full", you: "You" };
const RT_DOT = { out: "gray", invited: "yellow", in: "green", declined: "red", noanswer: "amber", notfound: "red", other: "amber", full: "red", you: "gold" };
RT_V.c = {
  name: "Compact grid, no scrolling",
  blurb: "The roster as role columns (DPS in two) that fit 40 people without scrolling. A coloured mark and a short word give each state; stand-by is a strip below.",
  body(m) {
    const cell = (p) => {
      const [, label, hint] = RT_BADGE[p.st];
      const act = rtAction(p, m, true);
      return `<div class="rt-cell" title="${esc(p.name)}: ${esc(label)}${hint ? ", " + esc(hint) : ""}"><span class="rt-dot d-${RT_DOT[p.st]}" aria-hidden="true"></span>${rtName(p)}
        ${p.standby ? `<span class="grey small narrow">${RT_ROLE[p.role]}</span>` : ""}${p.st === "in" ? "" : `<span class="rt-word w-${RT_DOT[p.st]}">${esc(RT_SHORT[p.st])}</span>`}${act ? `<span class="rt-cact">${act}</span>` : ""}</div>`;
    };
    const tanks = m.roster.filter((p) => p.role === "tank"), heals = m.roster.filter((p) => p.role === "healer"), dps = m.roster.filter((p) => p.role === "dps");
    const half = Math.ceil(dps.length / 2);
    const col = (title, list, count) => `<div class="rt-gcol">${title ? `<div class="gold rt-colhead">${title} ${count || ""}</div>` : `<div class="rt-colhead">&nbsp;</div>`}${list.map(cell).join("")}</div>`;
    const grid = m.roster.length
      ? `<div class="rt-grid">${col("Tanks", tanks, rtCount(tanks))}${col("Healers", heals, rtCount(heals))}${col("DPS", dps.slice(0, half), rtCount(dps))}${col("", dps.slice(half))}</div>`
      : rtNone("No one is on the roster yet.");
    const legend = `<div class="row rt-legend">${["in", "invited", "out", "noanswer", "other", "declined", "notfound"].map((k) => `<span><span class="rt-dot d-${RT_DOT[k]}"></span>${RT_SHORT[k] || RT_BADGE[k][1]}</span>`).join("")}</div>`;
    const sb = m.standby.length
      ? `<div class="rt-strip">${m.standby.map((p) => `<span class="rt-chip">${cell(p)}</span>`).join("")}</div>`
      : rtNone("No one is on stand-by.");
    return `<div class="rt-c">${grid}<div class="hr-div"></div><div class="row rt-sbhead"><span class="gold rt-colhead">Stand-by ${m.standby.length ? `<span class="grey small narrow">· ${m.standby.length} · in the site's order</span>` : ""}</span><span class="spacer"></span>${legend}</div>${sb}</div>`;
  },
};

/* ----- Switcher and scene ----- */
const RT_GROUPS = [
  ["Inviting, if invites carry on by themselves", ["invite-start", "auto-party", "auto-raid"]],
  ["Inviting, if it takes a second click", ["click-party", "click-raid"]],
  ["Rows and buttons", ["typical", "skip-off", "unmatched", "stopped", "refused", "done", "full", "crowded"]],
  ["Who can invite", ["norights", "norights-party", "fight"]],
  ["Choosing the raid", ["pick-open", "pick-other", "pick-other-open", "pick-tie", "pasted"]],
  ["Empty and missing", ["no-raid", "no-lists-paste", "no-lists-helper", "empty-roster", "empty-standby"]],
];
const RT_LABELS = {
  "invite-start": "Ready: alone, nothing sent", "auto-party": "Pressed: 4 invited, party fills first", "auto-raid": "Party became a raid: the rest invited by themselves",
  "click-party": "Pressed: 4 invited, rest waits for a second click", "click-raid": "Party became a raid: Invite the rest",
  typical: "Mid-raid: every state", "skip-off": "Skip people who declined: off", unmatched: "A game message matched no one", stopped: "Invites stopped",
  refused: "The party didn't become a raid", done: "Nothing left to invite", full: "Raid full", crowded: "40 on the roster, 12 on stand-by, long names",
  norights: "Raid member without assist", "norights-party": "Party member, not the leader", fight: "Boss fight (if the probe shows invites are blocked)",
  "pick-open": "Raid picker open", "pick-other": "Showing another raid's roster", "pick-other-open": "Picker open on another raid", "pick-tie": "Two raids, none picked", pasted: "A pasted copy",
  "no-raid": "No raid loaded", "no-lists-paste": "Pasted copy without the lists", "no-lists-helper": "Helper's copy without the lists",
  "empty-roster": "Empty roster", "empty-standby": "Empty stand-by",
};

function rosterScene(state, V) {
  const m = rtModel(state);
  const S = RT_V[V.rtKey];
  const body = (m.empty || !m.raid) ? rtControls(m) + rtEmpty(m) : rtControls(m) + S.body(m);
  return windowFrame("roster", `<div class="rt">${body}</div>`, { minH: 470 }) + minimap({ badge: 0 });
}

document.addEventListener("keydown", (e) => {
  if (e.key !== "Escape") return;
  const dd = document.querySelector('.dd[aria-expanded="true"]');
  if (dd) { e.preventDefault(); dd.click(); setTimeout(() => { const d = document.querySelector(".dd"); if (d) d.focus(); }, 0); }
});
