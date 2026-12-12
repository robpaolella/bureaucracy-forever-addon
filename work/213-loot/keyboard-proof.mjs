// Offline keyboard proof for design #213's versions: real key events, network blocked.
import { spawn } from 'node:child_process';
import { mkdtempSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';

const folder = process.argv[2];
// The files to check, from the folder: the three versions before the choice, index.html after it.
const files = process.argv.length > 3 ? process.argv.slice(3) : ['versions/a.html', 'versions/b.html', 'versions/c.html'];
const port = 9333;
const chrome = spawn('google-chrome', ['--headless=new', '--no-sandbox', '--disable-gpu', `--remote-debugging-port=${port}`,
  `--user-data-dir=${mkdtempSync(join(tmpdir(), 'cdp213-'))}`, '--window-size=1440,968', 'about:blank'], { stdio: 'ignore' });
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
const active = () => js(`(() => { const a = document.activeElement; return a ? (a.dataset.act || a.dataset.tab || a.dataset.pick || a.id || a.tagName) + '|' + (a.textContent || '').trim().slice(0, 40) + '|' + getComputedStyle(a).outlineStyle : 'none'; })()`);

await send('Network.enable');
await send('Network.emulateNetworkConditions', { offline: true, latency: 0, downloadThroughput: -1, uploadThroughput: -1 });
await send('Page.enable');
await send('Runtime.enable');
let fails = 0;
const ok = (cond, what) => { console.log((cond ? 'ok   ' : 'FAIL ') + what); if (!cond) fails++; };

for (const f of files) {
  const v = f === 'index.html' ? 'a' : f.match(/([abc])\.html$/)[1];
  console.log(`-- ${f}`);
  await send('Page.navigate', { url: `file://${folder}/${f}?state=drops&theme=default` });
  await sleep(1500);
  ok(await js(`document.documentElement.dataset.state === 'drops' && document.documentElement.dataset.theme === 'default' && document.getElementById('pick').value === 'drops'`), 'URL state, markers and switcher agree (drops)');
  // Tab from the top: the switcher first, then into the add-on window.
  const seen = [];
  for (let i = 0; i < 12; i++) { await key('Tab'); seen.push(await active()); }
  ok(seen.some((s) => s.startsWith('pick|')), 'Tab reaches the state switcher');
  ok(seen.some((s) => /^(drops|trade|awards|reserves|tonight)\|/.test(s) || /^loot\|/.test(s)), 'Tab reaches the window\'s tabs: ' + seen.filter((s) => !/^(pick|theme|reset|BUTTON)\|/.test(s)).slice(0, 3).join(' ; '));
  ok(seen.every((s) => s.endsWith('|none') ? !/^(drops|awards|reserves|more|award)/.test(s) : true), 'every reached window control shows a focus ring');
  // The first drop's More button, from the keyboard: the menu opens and takes the focus.
  const sel = v === 'b' ? `[data-pick="seal"]` : `[data-act="more"][data-id="seal"]`;
  await js(`document.querySelector('${sel}').focus()`);
  await key('Enter');
  if (v === 'b') { await js(`document.querySelector('[data-act="more"][data-id="seal"]').focus()`); await key('Enter'); }
  ok((await active()).startsWith('someone|'), 'More opens its menu and focuses its first choice: ' + await active());
  await key('Tab');
  ok((await active()).startsWith('menu-pick|'), 'Tab moves to the next choice: ' + await active());
  await key('Escape');
  ok(await js(`!document.querySelector('.menu')`), 'Esc closes the menu');
  // Award to someone else, all from the keyboard: the drop leaves the list.
  await js(`document.querySelector('[data-act="more"][data-id="seal"]').focus()`);
  await key('Enter'); await key('Enter');
  ok(await js(`!!document.querySelector('.menu .mi[data-act="menu-pick"]')`), 'Award to someone else opens the name list');
  await key('Enter');
  ok(await js(`!document.querySelector('[data-id="seal"]') && !document.querySelector('[data-pick="seal"]')`), 'picking a name awards it: the Seal leaves Drops');
  // Award on the next drop by its main button.
  await js(`document.querySelector('[data-act="award"][data-id="pend1"]').focus()`);
  await key('Enter');
  ok(await js(`!document.querySelector('[data-id="pend1"]')`), 'Award (Enter) awards Rimeheart Pendant copy 1');
  // To trade: Handed over ends a trade.
  await send('Page.navigate', { url: `file://${folder}/${f}?state=to-trade&theme=default` });
  await sleep(1200);
  const before = await js(`document.querySelectorAll('[data-act="done"]').length`);
  if (v === 'b') { await js(`document.querySelector('[data-pick="t2"]').focus()`); await key('Enter'); }
  await js(`document.querySelector('[data-act="done"][data-id="t2"]').focus()`);
  await key('Enter');
  ok(await js(`!document.querySelector('[data-act="done"][data-id="t2"]')`) && before > 0, 'Handed over (Enter) clears the Chillwind Mantle trade');
  // Reload, from the keyboard: at an unsafe moment the notice (or card) stays and says why; at a safe one the notice goes.
  if (f === 'index.html') {
    const unsafe = { 'reload-unsafe': 'the loot window is open', 'reload-unsafe-combat': "you're in combat", 'reload-unsafe-takeall': 'Take all is still running',
      'reload-unsafe-roll': 'a roll-off is reading rolls', 'reload-unsafe-trade': 'the trade window is open', 'settings-connection-unsafe': 'a boss fight is on' };
    for (const [state, words] of Object.entries(unsafe)) {
      await send('Page.navigate', { url: `file://${folder}/${f}?state=${state}&theme=default` });
      await sleep(1200);
      await js(`document.querySelector('[data-act="reload"]').focus()`);
      await key('Enter');
      ok(await js(`!!document.querySelector('[data-act="reload"]') && document.body.textContent.includes(${JSON.stringify('Not reloaded: ' + words)})`), `Reload (Enter) in ${state} reloads nothing and says "${words}"`);
    }
    await send('Page.navigate', { url: `file://${folder}/${f}?state=reload-lock&theme=default` });
    await sleep(1200);
    await js(`document.querySelector('[data-act="reload"]').focus()`);
    await key('Enter');
    ok(await js(`!document.querySelector('.notice')`), 'Reload (Enter) at a safe moment: the notice goes (the game reloads)');
  }
}
ok(outside.length === 0, 'no request left the computer' + (outside.length ? ': ' + outside.join(', ') : ''));
ws.close(); chrome.kill();
process.exit(fails ? 1 : 0);
