'use strict';
// synctest's page (html/panel.js) in a real browser (playwright), with the game's messages and callbacks made up:
// `node tests/synctest_panel_ui.cjs`.
const { chromium } = require('playwright');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const http = require('node:http');
const path = require('node:path');
const root = path.join(__dirname, '../resources/synctest/html');
const types = { '.html': 'text/html', '.js': 'application/javascript', '.css': 'text/css', '.json': 'application/json' };
const server = http.createServer((req, res) => {
  const file = path.join(root, req.url === '/' ? 'index.html' : req.url.slice(1));
  if (!file.startsWith(root + path.sep) || !fs.existsSync(file)) { res.writeHead(404); return res.end(); }
  res.writeHead(200, { 'Content-Type': types[path.extname(file)] || 'application/octet-stream' });
  fs.createReadStream(file).pipe(res);
});

(async () => {
  await new Promise(r => server.listen(0, '127.0.0.1', r));
  const browser = await chromium.launch({ ...(process.env.CHROME_PATH ? { executablePath: process.env.CHROME_PATH } : {}), headless: true, args: ['--no-sandbox'] });
  let checks = 0;
  const check = (ok, label) => { assert.ok(ok, label); checks++; };
  try {
    const page = await browser.newPage({ viewport: { width: 1920, height: 1080 } });
    const errors = [];
    page.on('pageerror', e => errors.push(String(e)));
    await page.addInitScript(() => { window.GetParentResourceName = () => 'synctest'; });
    let calls = [];
    await page.route('https://synctest/**', async route => {
      const name = new URL(route.request().url()).pathname.slice(1);
      calls.push([name, route.request().postDataJSON()]);
      await route.fulfill({ status: 200, contentType: 'application/json', headers: { 'Access-Control-Allow-Origin': '*' }, body: '{}' });
    });
    await page.goto(`http://127.0.0.1:${server.address().port}/`);
    // A message of the game's, handled and drawn.
    const tell = m => page.evaluate(x => new Promise(r => { window.postMessage(x, '*'); requestAnimationFrame(() => setTimeout(r, 0)); }), m);
    const text = sel => page.locator(sel).textContent();
    const settle = () => page.waitForTimeout(60);
    // What the page asked for since the last time.
    const asked = async () => { await settle(); const c = calls; calls = []; return c; };
    const same = async (want, label) => { assert.deepEqual(await asked(), want, label); checks++; };
    const press = async key => { await page.keyboard.press(key); };

    check(await page.locator('#bots').count() === 0, 'nothing until the game opens it');
    await tell({ type: 'bots:list', bots: [] });
    await press('Escape');
    await press('ArrowDown');
    await same([], 'closed, no key is its own');
    await tell({ type: 'bots:open', lang: 'es' });
    check(await page.locator('#bots').isVisible(), 'open');

    // Nothing to look at yet: it says what is missing.
    await tell({ type: 'bots:list', bots: {} });
    check((await text('#bots .note')).includes('vimp-bot --synctest'), 'no bots: how to start them');
    check(await page.locator('#bots .card').isHidden(), 'and no card');
    calls = [];

    // The list, in its order, with the camera on the first one that is going.
    const bots = [{ id: 21, lane: 'car', state: 'running' }, { id: 12, lane: 'run', state: 'running' }, { id: 11, lane: 'walk', state: 'stopped' },
      { id: 18, lane: 'shoot', state: 'running' }, { id: 19, lane: 'melee', state: 'running' }, { id: 40, lane: 'duel', state: 'hidden' }, { id: 60, lane: 'novelty', state: 'running' }];
    const list = () => tell({ type: 'bots:list', bots });
    await list();
    const lanes = await page.evaluate(() => [...document.querySelectorAll('#bots .bot')].map(b => `${b.dataset.lane} ${b.dataset.state}`));
    assert.deepEqual(lanes, ['walk stopped', 'run running', 'shoot running', 'melee running', 'duel hidden', 'car running', 'novelty running']); checks++;
    check((await text('#bots .going')) === '5 de 7 en marcha', 'how many are going');
    check((await text('#bots .bot[data-lane=novelty] .name')) === 'novelty', 'a bot it does not know has its own name');
    check((await text('#bots .away')).includes('swim'), 'the ones that are not in');
    await same([['botsPick', { bot: 12, kind: 'foot' }]], 'the camera goes to the first one that is going');
    check((await text('#bots h2')) === 'Corre' && (await text('#bots .toggle')).startsWith('Detener'), 'its card');
    await list();
    await same([], 'the same list asks for nothing');

    // The mouse: a name moves the camera, the button beside it starts or stops.
    await page.locator('#bots .bot[data-lane=car] .name').click();
    await same([['botsPick', { bot: 21, kind: 'car' }]], 'a car, from farther away');
    await page.locator('#bots .bot[data-lane=car] .stop').click();
    await same([['botsOrder', { what: 'stop', lane: 'car' }]], 'stop');
    await page.locator('#bots .bot[data-lane=walk] .start').click();
    await same([['botsPick', { bot: 11, kind: 'foot' }], ['botsOrder', { what: 'start', lane: 'walk' }]], 'start, with the camera on it');
    await press(' ');
    await same([['botsOrder', { what: 'start', lane: 'walk' }]], 'Space is the bot\'s once, not the last button\'s too');

    // The keys.
    await press('ArrowDown');
    await press('ArrowDown');
    await same([['botsPick', { bot: 12, kind: 'foot' }], ['botsPick', { bot: 18, kind: 'pair' }]], 'down the list; two that fight, from farther away');
    await press('ArrowUp');
    await press(' ');
    await same([['botsPick', { bot: 12, kind: 'foot' }], ['botsOrder', { what: 'stop', lane: 'run' }]], 'up, and stop');
    for (const [key, what] of [['r', 'start'], ['g', 'goto'], ['t', 'bring'], ['o', 'only'], ['h', 'hide']]) {
      await press(key);
      await same([['botsOrder', { what, lane: 'run' }]], what);
    }
    for (const [key, side] of [['1', 'front'], ['2', 'back'], ['3', 'side'], ['4', 'top']]) {
      await press(key);
      await same([['botsSide', { side }]], side);
    }
    await press('c');
    await press('c');
    await same([['botsStill', { still: true }], ['botsStill', { still: false }]], 'still, and with it again');
    for (const [n, what] of [[1, 'start'], [2, 'stop'], [3, 'hide']]) {
      await page.locator(`#bots .all button:nth-child(${n})`).click();
      await same([['botsOrder', { what, lane: 'all' }]], `${what} all`);
    }

    // Over the game: the mouse turns the camera and brings it closer.
    const box = await page.locator('#bots .view').boundingBox();
    const [x, y] = [box.x + box.width / 2, box.y + box.height / 2];
    await page.mouse.move(x, y);
    await page.mouse.down();
    await page.mouse.move(x + 90, y - 45, { steps: 5 });
    await page.mouse.up();
    await page.mouse.move(x, y);
    let turns = await asked();
    const sum = k => turns.reduce((n, [name, d]) => n + (name === 'botsTurn' ? d[k] : 1e9), 0);
    check(sum('dx') === 90 && sum('dy') === -45, 'the drag, whole, and nothing once released');
    await page.mouse.wheel(0, 120);
    turns = await asked();
    check(sum('dz') === 120, 'the wheel');

    // What the camera sees, or why it does not.
    const seen = (state, more = {}) => tell({ type: 'bots:seen', bot: 12, state, away: 23.4, speed: 4.96, still: false, ...more });
    await seen('seen');
    check((await text('#bots .readout')) === '5,0 m/s, a 23 m de ti' && await page.locator('#bots .note').isHidden(), 'the copy\'s speed, and a clear view');
    await seen('far', { away: 320 });
    check((await text('#bots .note')).includes('320 m') && await page.locator('#bots .readout').isHidden(), 'too far');
    await seen('camera');
    check((await text('#bots .note')).includes('otra cámara'), 'another camera is on');
    await seen('none');
    check((await text('#bots .note')).includes('momento'), 'it may be on its way');
    await page.locator('#bots .bot[data-lane=duel] .name').click();
    check((await text('#bots .note')).includes('Inícialo') && (await text('#bots .toggle')).startsWith('Iniciar'), 'out of sight');
    check((await text('#bots .mate')).includes('Duelo: recibe'), 'the bot it goes with');
    check(await page.locator('#bots .orders button:nth-child(1)').isDisabled(), 'nowhere to go to');
    const said = async (m, want) => { await tell({ type: 'bots:answer', lane: 'duel', ok: false, ...m }); check((await text('#bots .answer')).includes(want), want); };
    await said({ what: 'start', ok: true }, 'empieza');
    await said({ what: 'bring', why: 'incar' }, 'auto');
    await said({ what: 'start', why: 'who knows' }, 'No se pudo');
    await said({ what: 'start', lane: 'all', ok: true }, 'fila');
    calls = [];

    // The lane connects again, as another player: the camera goes to that one.
    bots.find(b => b.lane === 'duel').id = 77;
    await list();
    await same([['botsPick', { bot: 77, kind: 'pair' }]], 'another id');

    // A key does nothing while its button is off.
    for (const key of ['g', 'h', 'r']) await press(key);
    await same([], 'out of sight there is nothing to go to, hide or repeat');
    bots.push({ id: 43, lane: 'swim', state: 'running' });
    await list();
    await page.locator('#bots .bot[data-lane=swim] .name').click();
    await press('t');
    await same([['botsPick', { bot: 43, kind: 'foot' }]], 'the one in the sea is not brought');
    await tell({ type: 'bots:seen', bot: 43, state: 'far', away: 6100, speed: 0, still: false });
    check((await text('#bots .note')).includes('Ve con él para verlo'), 'it is gone to');
    await page.locator('#bots .bot[data-lane=duel] .name').click();
    calls = [];

    // It closes when the key goes up, so the game never sees Escape. A key still down from opening it does not count.
    await page.waitForTimeout(320);
    await page.keyboard.down('Escape');
    await same([], 'not yet');
    await page.keyboard.up('Escape');
    await same([['botsClose', {}]], 'closed');
    await tell({ type: 'bots:close' });
    check(await page.locator('#bots').isHidden(), 'hidden');
    await tell({ type: 'bots:open' });
    await press('Home');
    await same([], 'the Home that opened it');
    await page.waitForTimeout(320);
    await list();
    check((await text('#bots h2')) === 'Duelo: dispara', 'the bot of last time');
    calls = [];
    await press('Home');
    await same([['botsClose', {}]], 'Home closes it');

    // One by one: each mark brings the next one without a mark, alone in sight; the one in the sea is the last.
    await tell({ type: 'bots:close' });
    await tell({ type: 'bots:open' });
    await list();
    await asked();
    const orders = async () => (await asked()).filter(([n]) => n !== 'botsPick').map(([n, d]) => (n === 'botsMark' ? `${d.mark} ${d.lane} ${d.ids}` : `${d.what} ${d.lane}`));
    const mark = async (key, want) => { await press(key); assert.deepEqual(await orders(), want, want.join()); checks++; };
    await page.locator('#bots .bot[data-lane=run] .name').click();
    await mark('6', ['BAD run F2 F3']);
    check((await text('#bots .bot[data-lane=run] b')) === 'Mal' && (await text('#bots .going')) === '1 de 8 probados', 'marked in the list');
    await page.locator('#bots .test').click();
    assert.deepEqual(await orders(), ['only walk']); checks++;
    await mark('5', ['GOOD walk F2 F3', 'only shoot']);
    await page.locator('#bots .verdicts [data-mark=unsure]').click();
    assert.deepEqual(await orders(), ['UNSURE shoot C2 C3', 'only melee']); checks++;
    await page.locator('#bots .test').click();
    await mark('5', ['GOOD melee C7']);
    await mark('5', ['NOT MARKED melee C7']);
    await page.locator('#bots .test').click();
    assert.deepEqual(await orders(), ['only melee'], 'where it was left'); checks++;
    await mark('5', ['GOOD melee C7', 'only duel']);
    await mark('5', ['GOOD duel C4 C6', 'only car']);
    await mark('5', ['GOOD car V5', 'only novelty']);
    await mark('5', ['GOOD novelty ', 'only swim']);
    await mark('5', ['GOOD swim F11']);
    check((await text('#bots .note')).includes('Todos probados') && await page.locator('#bots .test').isHidden(), 'all of them');
    check((await text('#bots .result summary')) === 'Resultado: bien 6, mal 1, dudoso 1', 'how many of each');
    const report = await page.locator('#bots textarea').inputValue();
    const lines = report.split('\n');
    assert.deepEqual(lines.slice(0, 4), ['synctest: 6 good, 1 bad, 1 unsure, 46 not tested', 'BAD: run (F2 F3)', 'UNSURE: shoot (C2 C3)',
      'GOOD: walk (F2 F3), swim (F11), melee (C7), duel (C4 C6), car (V5), novelty']); checks++;
    await page.locator('#bots .result button').nth(0).click();
    check((await page.locator('#bots .result button').nth(0).textContent()) === 'Copiado' && await page.evaluate(() => getSelection().toString().length > 0 || document.activeElement.selectionEnd > 0), 'copied');
    calls = [];
    await page.locator('#bots textarea').click();
    for (const key of ['g', '5', ' ']) await press(key);
    await same([], 'in the result the keys are the text\'s');
    // What /synctest watch asks for.
    await tell({ type: 'bots:pick', lane: 'car' });
    await same([['botsPick', { bot: 21, kind: 'car' }]], 'another lane');
    await tell({ type: 'bots:pick', lane: 'nobody' });
    await same([], 'no such lane');
    await tell({ type: 'bots:close' });
    await tell({ type: 'bots:open', lane: 'walk' });
    await list();
    await same([['botsPick', { bot: 11, kind: 'foot' }]], 'opened on a lane');
    check((await text('#bots .result summary')).includes('bien 6'), 'the marks are kept');

    // Nothing cut or on top of something else, at a small screen's size and at a wide one's.
    for (const [width, height] of [[1280, 720], [2560, 1080]]) {
      await page.setViewportSize({ width, height });
      const bad = await page.evaluate(() => [...document.querySelectorAll('#bots nav, #bots .card, #bots .view, #bots button, #bots .card p')].filter(e => {
        const r = e.getBoundingClientRect();
        const inList = e.closest('.rows');
        return r.width && !inList && (r.left < 0 || r.right > innerWidth || r.bottom > innerHeight || e.scrollWidth > e.clientWidth + 1);
      }).map(e => e.className || e.textContent));
      assert.deepEqual(bad, [], `${width}x${height}`); checks++;
      const card = await page.evaluate(() => { const c = document.querySelector('#bots .card'); return c.scrollHeight - c.clientHeight; });
      check(card <= 1, `the card fits at ${width}x${height}`);
    }
    await page.locator('#bots .result button').nth(1).click();
    check(await page.locator('#bots .result').isHidden() && await page.locator('#bots .bot b').count() === 0, 'the marks go');

    // Every lane, in English (for any other language too): every text is there and nothing is cut.
    for (const [lang, all, other] of [['en', 'Walks', 'Camina'], ['pt-BR', 'Walks', 'Camina'], [undefined, 'Walks', 'Camina'], ['es-CL', 'Camina', 'Walks']]) {
      const p = await browser.newPage({ viewport: { width: 1280, height: 720 } });
      p.on('pageerror', e => errors.push(String(e)));
      await p.addInitScript(() => { window.GetParentResourceName = () => 'synctest'; });
      await p.route('https://synctest/**', r => r.fulfill({ status: 200, headers: { 'Access-Control-Allow-Origin': '*' }, body: '{}' }));
      await p.goto(`http://127.0.0.1:${server.address().port}/`);
      const bad = await p.evaluate(async lang => {
        const tell = m => new Promise(r => { postMessage(m, '*'); setTimeout(r, 0); });
        const lanes = LANES.flatMap(g => g.bots.map(b => b.lane));
        await tell({ type: 'bots:open', lang });
        await tell({ type: 'bots:list', bots: lanes.map((lane, i) => ({ id: i + 1, lane, state: 'running' })) });
        const cut = [];
        for (const lane of lanes) {
          await tell({ type: 'bots:pick', lane });
          await tell({ type: 'bots:seen', bot: lanes.indexOf(lane) + 1, state: 'seen', away: 12, speed: 1.4, still: false });
          await tell({ type: 'bots:answer', what: 'goto', lane, ok: true });
          const card = document.querySelector('#bots .card');
          if (card.scrollHeight > card.clientHeight + 1) cut.push(`${lane}: the card is ${card.scrollHeight - card.clientHeight} too tall`);
          for (const e of card.querySelectorAll('button, p, h2')) if (e.scrollWidth > e.clientWidth + 1 || /undefined|=>/.test(e.textContent)) cut.push(`${lane}: ${e.textContent}`);
        }
        for (const e of document.querySelectorAll('#bots nav button, #bots nav p')) if (e.scrollWidth > e.clientWidth + 1 || /undefined/.test(e.textContent)) cut.push(e.textContent);
        return cut;
      }, lang);
      assert.deepEqual(bad, [], `${lang}`); checks++;
      const list = await p.locator('#bots .rows').textContent();
      check(list.includes(all) && !list.includes(other), `${lang}: one language`);
      await p.close();
    }
    assert.deepEqual(errors, [], 'no page errors'); checks++;
    console.log(`synctest panel in a browser: ${checks} checks ok`);
  } finally {
    await browser.close();
    server.close();
  }
})().catch(e => { console.error(e); server.close(); process.exitCode = 1; });
