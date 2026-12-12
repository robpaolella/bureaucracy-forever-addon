// Offline keyboard proof for design #214's versions: real key events, network blocked.
import { spawn } from 'node:child_process';
import { mkdtempSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';

const folder = process.argv[2];
// The files to check, from the folder: the two versions before the choice, index.html after it.
const files = process.argv.length > 3 ? process.argv.slice(3) : ['versions/a.html', 'versions/b.html', 'versions/c.html'];
const port = 9334;
const chrome = spawn('google-chrome', ['--headless=new', '--no-sandbox', '--disable-gpu', `--remote-debugging-port=${port}`,
  `--user-data-dir=${mkdtempSync(join(tmpdir(), 'cdp214-'))}`, '--window-size=1440,968', 'about:blank'], { stdio: 'ignore' });
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
let targets;
for (let i = 0; i < 50; i++) { try { targets = await (await fetch(`http://127.0.0.1:${port}/json`)).json(); break; } catch { await sleep(200); } }
const page = targets.find((t) => t.type === 'page');
const ws = new WebSocket(page.webSocketDebuggerUrl);
await new Promise((r) => ws.addEventListener('open', r));
let id = 0; const wait = new Map(); const outside = [];
ws.addEventListener('message', (m) => {
  const d = JSON.parse(m.data);
  if (d.id && wait.has(d.id)) { wait.get(d.id)(d); wait.delete(d.id); }
  if (d.method === 'Network.requestWillBeSent') { const u = d.params.request.url; if (!/^(file|data|about|blob):/.test(u)) outside.push(u); }
});
const send = (method, params = {}) => new Promise((r) => { const i = ++id; wait.set(i, r); ws.send(JSON.stringify({ id: i, method, params })); });
const js = async (expr) => (await send('Runtime.evaluate', { expression: expr, returnByValue: true, awaitPromise: true })).result.result.value;
const key = async (k) => {
  const codes = { Tab: 9, Enter: 13, Escape: 27 };
  for (const type of ['keyDown', 'keyUp']) await send('Input.dispatchKeyEvent', { type, key: k, code: k, windowsVirtualKeyCode: codes[k], ...(k === 'Enter' && type === 'keyDown' ? { text: '\r' } : {}) });
  await sleep(60);
};
const active = () => js(`(() => { const a = document.activeElement; return a ? (a.dataset.act || a.dataset.sec || a.id || a.tagName) + '|' + (a.textContent || '').trim().slice(0, 40) + '|' + getComputedStyle(a).outlineStyle : 'none'; })()`);
const open = async (f, state) => { await send('Page.navigate', { url: `file://${folder}/${f}?state=${state}&theme=default` }); await sleep(1200); };
const has = (text) => js(`document.getElementById('screen').textContent.includes(${JSON.stringify(text)})`);
// Focus a control by selector, then press Enter on it, as a keyboard user would after tabbing to it.
const enterOn = async (sel) => { await js(`document.querySelector(${JSON.stringify(sel)}).focus()`); await key('Enter'); };

await send('Network.enable');
await send('Network.emulateNetworkConditions', { offline: true, latency: 0, downloadThroughput: -1, uploadThroughput: -1 });
await send('Page.enable');
await send('Runtime.enable');
let fails = 0;
const ok = (cond, what) => { console.log((cond ? 'ok   ' : 'FAIL ') + what); if (!cond) fails++; };

for (const f of files) {
  const v = f === 'index.html' ? null : f.match(/([abc])\.html$/)[1];
  console.log(`-- ${f}`);
  await open(f, 'drops');
  ok(await js(`document.documentElement.dataset.state === 'drops' && document.documentElement.dataset.theme === 'default' && document.getElementById('pick').value === 'drops'`), 'URL state, markers and switcher agree (drops)');
  // A roll-off pop-up: Tab from the top reaches its Roll, with the focus ring.
  await open(f, 'roll-popup');
  const seen = [];
  for (let i = 0; i < 12; i++) { await key('Tab'); seen.push(await active()); }
  const roll = seen.find((s) => s.startsWith('roll|'));
  ok(seen.some((s) => s.startsWith('pick|')), 'Tab reaches the state switcher');
  ok(!!roll, 'Tab reaches the pop-up\'s Roll: ' + seen.filter((s) => /^(roll|pass|pop-close)\|/.test(s)).join(' ; '));
  ok(roll && !roll.endsWith('|none'), 'Roll shows the focus ring when Tab reaches it');
  await enterOn('.mpop [data-act="roll"]');
  ok(await has('You rolled 87'), 'Roll (Enter): the pop-up shows the roll');
  await open(f, 'roll-popup');
  await enterOn('.mpop [data-act="pass"]');
  ok(await js(`!document.querySelector('.mpop')`), 'Pass (Enter) closes the pop-up');
  // Loot council: Want it, then Pass instead.
  await open(f, 'council-popup');
  await enterOn('.mpop [data-act="want"]');
  ok(await has("The council has been told you'd like it."), "Want it (Enter): the pop-up says it was sent");
  await enterOn('.mpop [data-act="pass"]');
  ok(await js(`!document.querySelector('.mpop')`), 'Pass instead (Enter) closes the pop-up');
  // A council member's Vote opens Loot at the voting table; voting moves the mark.
  await open(f, 'council-popup-council');
  await enterOn('.mpop [data-act="open-vote"]');
  ok(await js(`!document.querySelector('.mpop') && !!document.querySelector('.win .inset')`), 'Vote (Enter) opens Loot at the voting table');
  await enterOn('.inset [data-act="vote"][data-id="Ivo Marchbank"]');
  ok(await has('Your vote') && await has('votes: 3 of 4'), 'Vote for Ivo Marchbank (Enter): Your vote, votes 3 of 4');
  await enterOn('.inset [data-act="vote"][data-id="Tessaly Quill"]');
  ok(await js(`[...document.querySelectorAll('.inset tr')].find((r) => r.textContent.includes('Tessaly')).textContent.includes('Your vote')`), 'Vote for Tessaly Quill (Enter) moves the vote');
  // Several requests: version A answers in the stack, version B moves on to the next.
  await open(f, 'several');
  await enterOn('.mpop [data-act="roll"]');
  if (v === 'b') ok(await has('Loot council · 2 of 3'), 'Roll (Enter) in "1 of 3" moves on to 2 of 3');
  else ok(await has('2 waiting'), 'Roll (Enter) in the stack folds it: 2 waiting');
  // A closed pop-up: the row keeps the answer buttons.
  await open(f, 'popup-closed');
  await enterOn('.win [data-act="want"][data-id="cloak"]');
  ok(await has("The council has been told you'd like it."), "Want it (Enter) in the row answers it");
  // A council item the player can't use: no pop-up, no buttons in its row.
  await open(f, 'council-cant-use');
  ok(await js(`!document.querySelector('.mpop') && !document.querySelector('[data-row="plate"] button')`) && await has('Not for shamans (plate).'), 'A council item the player can\'t use: not asked');
  // Esc closes the top layer: the notice, then the pop-up, then the window.
  await open(f, 'update-notice');
  await key('Escape');
  ok(await js(`!document.querySelector('.notice')`), 'Esc closes the update notice');
  await open(f, 'caught-up');
  await key('Escape');
  ok(await js(`!document.querySelector('.mpop') && !!document.querySelector('.win')`), 'Esc closes the pop-up first, leaving the window');
  await key('Escape');
  ok(await js(`!document.querySelector('.win')`), 'Esc again closes the window');
}
ok(outside.length === 0, 'no request left the computer' + (outside.length ? ': ' + outside.join(', ') : ''));
ws.close(); chrome.kill();
process.exit(fails ? 1 : 0);
