'use strict';
// /bots: a list of the bots, with a button to start or stop each one, and the card of the one the camera is on
// (panel.lua), where the player says whether it looks right. Names and what to look at: lanes.js.
const TEXT = {
  en: {
    bots: 'Bots', close: 'Close', others: 'Others', space: 'Space',
    states: { running: 'Going', stopped: 'Stopped', hidden: 'Out of sight' },
    whyNot: { nobot: 'That bot is not in.', incar: 'Get out of the car first.', hidden: 'It is out of sight: start it first.' },
    failed: 'It could not be done.',
    row: ['Row here', 'The usual ones, in a row in front of you (/synctest here)'], stopAll: ['Stop all'], hideAll: ['Hide all'],
    start: 'Start', stop: 'Stop',
    help: 'Drag to turn, scroll to come closer, ↑ ↓ for another bot',
    does: 'What it does', look: 'What to look at', camera: 'Camera', verdict: 'Does it look right?',
    follow: ['Follows', 'The camera goes with the bot'], stay: ['Still', 'The camera stays in its place and looks at the bot: small jumps show best this way'],
    again: ['Repeat', 'Back to the start of its lane'], visit: ['Go to it', 'Takes you to where its lane is seen from'],
    bring: ['Bring here', 'It comes in front of you and starts'], only: ['Leave only this', 'The others go out of sight'], hide: ['Hide', 'It goes out of sight'],
    sides: { front: 'Front', back: 'Back', side: 'Side', top: 'Top' },
    marks: { good: 'Good', bad: 'Bad', unsure: 'Unsure' },
    review: ['Test them one by one', 'Starts the next one you have not marked and leaves only it in sight. Mark it and the next one comes'], leave: 'Leave the test',
    done: ['All tested', 'The result is under the list, on the left.'],
    result: n => `Result: ${n.good} good, ${n.bad} bad, ${n.unsure} unsure`, copy: 'Copy', copied: 'Copied', clear: 'Clear the marks',
    going: (n, all) => `${n} of ${all} going`, tested: (n, all) => `${n} of ${all} tested`,
    away: n => `Not in (${n})`, how: 'They come in with vimp-bot --synctest --lanes and these names:',
    bot: lane => `The bot sync-${lane}.`, smooth: 'That it moves without jumps.', mate: name => `It starts and stops with “${name}”.`,
    readout: (speed, away) => `${speed} m/s, ${away} m from you`,
    none: ['No bots are in', 'Open bots.cmd, in the synctest folder, or start them yourself:'],
    unseen: ['Out of sight', 'Start it and the camera goes with it.'], other: ['Another camera is on', 'Close it to use this one.'],
    far: away => `It is ${away} m away`, farther: 'It is very far away', goTo: 'Go to it to see it.', goOrBring: 'Go to it or bring it to see it.', wait: 'One moment…',
    all: { start: 'The row starts in front of you.', stop: 'All stopped.', hide: 'All out of sight.' },
    said: { start: n => `${n}: starts.`, stop: n => `${n}: stays where it is.`, bring: n => `${n}: comes in front of you.`,
      goto: () => 'You are in front of its lane. Esc to watch from there.', only: n => `Only this one is left: ${n}.`, hide: n => `${n}: out of sight.` },
  },
  es: {
    bots: 'Bots', close: 'Cerrar', others: 'Otros', space: 'Espacio',
    states: { running: 'En marcha', stopped: 'Detenido', hidden: 'Fuera de la vista' },
    whyNot: { nobot: 'Ese bot no está conectado.', incar: 'Bájate del auto primero.', hidden: 'Está fuera de la vista: inícialo primero.' },
    failed: 'No se pudo.',
    row: ['Fila aquí', 'Los de siempre, en fila delante de ti (/synctest here)'], stopAll: ['Detener todos'], hideAll: ['Ocultar todos'],
    start: 'Iniciar', stop: 'Detener',
    help: 'Arrastra para girar, rueda para acercar, ↑ ↓ para cambiar de bot',
    does: 'Qué hace', look: 'Qué mirar', camera: 'Cámara', verdict: '¿Se ve bien?',
    follow: ['Lo sigue', 'La cámara va con el bot'], stay: ['Quieta', 'La cámara se queda en su sitio y mira al bot: así se notan más los tirones'],
    again: ['Repetir', 'Vuelve al principio de su carril'], visit: ['Ir con él', 'Te lleva frente a su carril'],
    bring: ['Traer aquí', 'Se pone delante de ti y empieza'], only: ['Dejar solo este', 'Los demás salen de la vista'], hide: ['Ocultar', 'Sale de la vista'],
    sides: { front: 'Frente', back: 'Espalda', side: 'Lado', top: 'Arriba' },
    marks: { good: 'Bien', bad: 'Mal', unsure: 'Dudoso' },
    review: ['Probar uno por uno', 'Inicia el siguiente que no has marcado y deja solo ese a la vista. Márcalo y viene el siguiente'], leave: 'Salir de la prueba',
    done: ['Todos probados', 'El resultado está debajo de la lista, a la izquierda.'],
    result: n => `Resultado: bien ${n.good}, mal ${n.bad}, dudoso ${n.unsure}`, copy: 'Copiar', copied: 'Copiado', clear: 'Borrar las marcas',
    going: (n, all) => `${n} de ${all} en marcha`, tested: (n, all) => `${n} de ${all} probados`,
    away: n => `Sin conectar (${n})`, how: 'Se conectan con vimp-bot --synctest --lanes y estos nombres:',
    bot: lane => `El bot sync-${lane}.`, smooth: 'Que se mueva sin tirones.', mate: name => `Empieza y para junto a «${name}».`,
    readout: (speed, away) => `${speed} m/s, a ${away} m de ti`,
    none: ['No hay bots conectados', 'Abre bots.cmd, en la carpeta synctest, o ábrelos tú:'],
    unseen: ['Fuera de la vista', 'Inícialo y la cámara va con él.'], other: ['Hay otra cámara activa', 'Ciérrala para usar esta.'],
    far: away => `Está a ${away} m`, farther: 'Está muy lejos', goTo: 'Ve con él para verlo.', goOrBring: 'Ve con él o tráelo para verlo.', wait: 'Un momento…',
    all: { start: 'La fila empieza delante de ti.', stop: 'Todos detenidos.', hide: 'Todos fuera de la vista.' },
    said: { start: n => `${n}: empieza.`, stop: n => `${n}: se queda donde está.`, bring: n => `${n}: viene delante de ti.`,
      goto: () => 'Estás frente a su carril. Esc para mirarlo desde ahí.', only: n => `Solo queda ${n}.`, hide: n => `${n}: fuera de la vista.` },
  },
};

// Builds the page in the language of the game's launcher (English unless it is Spanish) and returns what takes the
// game's messages.
function panel(lang) {
  const spanish = /^es/i.test(lang || '');
  const T = spanish ? TEXT.es : TEXT.en;
  const say = pair => pair[spanish ? 1 : 0];
  const known = window.LANES.flatMap(g => g.bots.map(b => (
    { ...b, group: say(g.group), name: say(b.name), does: say(b.does), look: say(b.look) })));

  const SWIMS = 'swim'; // in the sea, so the player goes to it

  let open = false;
  let bots = new Map(); // lane -> { id, state }
  let picked = null; // the lane the camera is on; kept for the next time the panel opens
  let told = null; // the bot id the game was last told to look at
  let since = 0; // when it was, or when its last order was given
  let seen = null; // the last bots:seen
  let still = false; // the camera stays in its place
  let opened = 0; // when the panel opened
  let drawn = ''; // what the list shows, to draw it only when it changes
  const marks = new Map(); // lane -> 'good', 'bad' or 'unsure': what the player said of it
  let finished = false; // the last one has just been marked
  let review = false; // one by one: each mark brings the next one

  function el(tag, props = {}, ...children) {
    const e = Object.assign(document.createElement(tag), props);
    e.append(...children);
    return e;
  }
  function button(text, onclick, title = '', key = '') {
    const b = el('button', { type: 'button', title, onclick }, text);
    if (key) b.append(el('kbd', {}, key));
    return b;
  }
  function post(name, body = {}) {
    fetch(`https://${GetParentResourceName()}/${name}`, { method: 'POST', body: JSON.stringify(body) }).catch(() => {});
  }
  const infoOf = lane => known.find(b => b.lane === lane) || { lane, name: lane, ids: '', does: '', look: '', group: T.others };
  const number = (n, digits) => n.toLocaleString(spanish ? 'es' : 'en', { minimumFractionDigits: digits, maximumFractionDigits: digits });
  // Every bot that is in, in the order of the list.
  function inList() {
    const lanes = known.filter(b => bots.has(b.lane)).map(b => b.lane);
    return lanes.concat([...bots.keys()].filter(l => !lanes.includes(l)));
  }

  // The page ---------------------------------------------------------------------------------------------------------

  const count = el('p', { className: 'going' });
  const test = button(T.review[0], () => (review ? leave() : next()), T.review[1]);
  const all = el('div', { className: 'all' },
    ...[['start', T.row], ['stop', T.stopAll], ['hide', T.hideAll]].map(([what, [text, tip]]) => button(text, () => order(what, 'all'), tip)));
  const list = el('div', { className: 'rows' });
  const tally = el('summary');
  const report = el('textarea', { readOnly: true, rows: 6 });
  const copy = button(T.copy, copyReport);
  const result = el('details', { className: 'result' }, tally, report, el('div', { className: 'pair' }, copy, button(T.clear, clearMarks)));
  const away = el('details', { className: 'away' });
  const note = el('p', { className: 'note' });
  const view = el('div', { className: 'view' }, note, el('p', { className: 'help' }, T.help));
  const title = el('h2');
  const ids = el('span', { className: 'ids' });
  const state = el('p', { className: 'state' });
  const does = el('p');
  const look = el('p');
  const mate = el('p', { className: 'mate' });
  const toggle = button('', () => flip(picked), '');
  const readout = el('p', { className: 'readout' });
  const answer = el('p', { className: 'answer' });
  answer.setAttribute('aria-live', 'polite');
  const follow = button(T.follow[0], () => setStill(false), T.follow[1]);
  const stay = button(T.stay[0], () => setStill(true), T.stay[1]);
  const again = button(T.again[0], () => order('start'), T.again[1], 'R');
  const visit = button(T.visit[0], () => order('goto'), T.visit[1], 'G');
  const bring = button(T.bring[0], () => order('bring'), T.bring[1], 'T');
  const only = button(T.only[0], () => order('only'), T.only[1], 'O');
  const hide = button(T.hide[0], () => order('hide'), T.hide[1], 'H');
  const sides = Object.entries(T.sides).map(([side, name], i) => button(name, () => post('botsSide', { side }), '', String(i + 1)));
  const verdicts = Object.entries(T.marks).map(([mark, name], i) => {
    const b = button(name, () => setMark(mark), '', String(i + 5));
    b.dataset.mark = mark;
    return b;
  });
  const card = el('aside', { className: 'card' },
    el('header', {}, title, ids), state,
    el('h3', {}, T.does), does, mate,
    el('h3', {}, T.look), look,
    el('h3', {}, T.verdict), el('div', { className: 'verdicts' }, ...verdicts),
    el('div', { className: 'run' }, toggle, again), el('div', { className: 'orders' }, visit, bring, only, hide),
    el('h3', {}, T.camera), el('div', { className: 'pair' }, follow, stay), el('div', { className: 'sides' }, ...sides), readout, answer);
  toggle.className = 'toggle';
  test.className = 'test';
  follow.append(el('kbd', {}, 'C'));

  const root = el('section', { id: 'bots', hidden: true },
    el('nav', {},
      el('header', {}, el('h1', {}, T.bots), count, button(T.close, close, '', 'Esc')),
      test, all, list, result, away),
    view, card);
  root.lang = spanish ? 'es' : 'en';
  root.setAttribute('aria-label', 'synctest');
  document.body.append(root);

  function drawList() {
    const now = JSON.stringify([[...bots].map(([lane, b]) => [lane, b.state, marks.get(lane)]), picked, review]);
    if (now === drawn) return;
    drawn = now;
    const groups = new Map();
    for (const lane of inList()) {
      const b = infoOf(lane);
      const state = bots.get(lane).state;
      const act = state === 'running' ? T.stop : T.start;
      const row = el('div', { className: lane === picked ? 'bot picked' : 'bot' },
        el('button', { type: 'button', className: 'name', title: T.states[state], onclick: () => pick(lane) }, el('i'), el('span', {}, b.name)),
        el('button', { type: 'button', className: state === 'running' ? 'stop' : 'start', title: act, onclick: () => { pick(lane); flip(lane); } }));
      Object.assign(row.dataset, { lane, state });
      if (marks.has(lane)) row.firstChild.append(el('b', { className: marks.get(lane) }, T.marks[marks.get(lane)]));
      row.lastChild.setAttribute('aria-label', `${act} ${b.name}`);
      if (!groups.has(b.group)) groups.set(b.group, []);
      groups.get(b.group).push(row);
    }
    const at = list.scrollTop;
    list.replaceChildren(...[...groups].map(([name, rows]) => el('section', {}, el('h3', {}, name), ...rows)));
    list.scrollTop = at;
    list.querySelector('.picked')?.scrollIntoView({ block: 'nearest' });

    const running = [...bots.values()].filter(b => b.state === 'running').length;
    const tested = [...bots.keys()].filter(l => marks.has(l)).length;
    count.textContent = !bots.size ? '' : review || tested ? T.tested(tested, bots.size) : T.going(running, bots.size);
    test.textContent = review ? T.leave : T.review[0];
    test.hidden = !bots.size || (!review && tested === bots.size);
    result.hidden = !marks.size;
    tally.textContent = T.result(tallied());
    report.value = reported();
    const missing = known.filter(b => !bots.has(b.lane));
    all.hidden = !bots.size;
    away.hidden = !bots.size || !missing.length;
    away.replaceChildren(el('summary', {}, T.away(missing.length)),
      el('p', {}, T.how),
      el('p', { className: 'names' }, missing.map(b => b.lane).join(', ')));
  }

  function drawCard() {
    const bot = bots.get(picked);
    card.hidden = !bot;
    if (bot) {
      const b = infoOf(picked);
      const on = bot.state === 'running';
      title.textContent = b.name;
      ids.textContent = b.ids;
      state.textContent = T.states[bot.state];
      state.dataset.state = bot.state;
      does.textContent = b.does || T.bot(picked);
      look.textContent = b.look || T.smooth;
      mate.textContent = b.mate ? T.mate(infoOf(b.mate).name) : '';
      toggle.replaceChildren(on ? T.stop : T.start, el('kbd', {}, T.space));
      toggle.classList.toggle('start', !on);
      follow.classList.toggle('on', !still);
      stay.classList.toggle('on', still);
      const there = seen && seen.bot === bot.id && seen.state === 'seen';
      readout.textContent = there ? T.readout(number(seen.speed, 1), number(seen.away, 0)) : '';
      again.disabled = !on;
      visit.disabled = hide.disabled = bot.state === 'hidden';
      bring.disabled = picked === SWIMS;
      for (const v of verdicts) v.classList.toggle('on', marks.get(picked) === v.dataset.mark);
    }
    note.replaceChildren(...noteLines(bot));
  }

  // Why the camera is not on a bot, over the game; nothing when it is.
  function noteLines(bot) {
    const lines = ([head, text]) => [el('b', {}, head), text];
    if (!bot) return [...lines(T.none), el('code', {}, 'vimp-bot --synctest --server <ip>:<port>')];
    if (finished) return lines(T.done);
    if (bot.state === 'hidden') return lines(T.unseen);
    if (!seen || seen.bot !== bot.id || seen.state === 'seen') return [];
    if (seen.state === 'camera') return lines(T.other);
    const how = picked === SWIMS ? T.goTo : T.goOrBring;
    if (seen.state === 'far') return lines([T.far(number(seen.away, 0)), how]);
    // (A copy takes a moment to appear.)
    return Date.now() - since < 3000 ? [T.wait] : lines([T.farther, how]);
  }

  function draw() {
    if (!open) return;
    drawList();
    drawCard();
  }

  // What the buttons and the keys do ---------------------------------------------------------------------------------

  // Tells the game which bot the camera is on, when it is another one (also: the same lane, connected again).
  function watch() {
    const bot = bots.get(picked);
    if ((bot ? bot.id : null) === told) return;
    told = bot ? bot.id : null;
    since = Date.now();
    const b = infoOf(picked);
    post('botsPick', { bot: told, kind: b.car ? 'car' : b.mate || picked === 'shoot' && bots.has('melee') ? 'pair' : 'foot' });
  }

  function pick(lane) {
    if (lane !== picked) answer.textContent = '';
    finished = false;
    picked = lane;
    watch();
    draw();
  }

  function step(by) {
    const lanes = inList();
    if (lanes.length) pick(lanes[(lanes.indexOf(picked) + by + lanes.length) % lanes.length]);
  }

  function order(what, lane = picked) {
    if (!lane) return;
    since = Date.now();
    post('botsOrder', { what, lane });
  }

  function flip(lane) {
    if (bots.has(lane)) order(bots.get(lane).state === 'running' ? 'stop' : 'start', lane);
  }

  function setStill(on) {
    still = on;
    post('botsStill', { still });
    draw();
  }

  // One by one -------------------------------------------------------------------------------------------------------

  // The next one without a mark, alone in sight. The one in the sea is the last: the others come in front of the player.
  function next() {
    const left = inList().filter(l => !marks.has(l)).sort((a, b) => (a === SWIMS) - (b === SWIMS));
    review = left.length > 0;
    if (!review) {
      finished = true;
      result.open = true;
      return draw();
    }
    pick(left[0]);
    order('only');
  }

  function leave() {
    review = false;
    draw();
  }

  // The same mark again takes it away.
  function setMark(mark) {
    const off = marks.get(picked) === mark;
    if (off) marks.delete(picked);
    else marks.set(picked, mark);
    post('botsMark', { mark: off ? 'NOT MARKED' : mark.toUpperCase(), lane: picked, ids: infoOf(picked).ids });
    if (review && !off) next();
    else draw();
  }

  function clearMarks() {
    marks.clear();
    finished = false;
    draw();
  }

  function tallied() {
    const n = { good: 0, bad: 0, unsure: 0 };
    for (const mark of marks.values()) n[mark]++;
    return n;
  }

  // To paste in a report, so in English for everyone (docs/SYNC-TESTING.md in VI-MP).
  function reported() {
    const n = tallied();
    const lanes = [...known.map(b => b.lane), ...[...bots.keys()].filter(l => !known.some(b => b.lane === l))];
    const those = mark => lanes.filter(l => marks.get(l) === mark).map(l => (infoOf(l).ids ? `${l} (${infoOf(l).ids})` : l)).join(', ');
    return [`synctest: ${n.good} good, ${n.bad} bad, ${n.unsure} unsure, ${lanes.filter(l => !marks.has(l)).length} not tested`,
      ...[['BAD', 'bad'], ['UNSURE', 'unsure'], ['GOOD', 'good'], ['NOT TESTED', undefined]].map(([name, mark]) => [name, those(mark)])
        .filter(([, l]) => l).map(([name, l]) => `${name}: ${l}`)].join('\n');
  }

  function copyReport() {
    report.focus();
    report.select();
    if (!document.execCommand('copy')) return; // (it stays selected: Ctrl+C)
    copy.textContent = T.copied;
    setTimeout(() => { copy.textContent = T.copy; }, 1500);
  }

  function close() { post('botsClose'); }

  function said(m) {
    if (!m.ok) return T.whyNot[m.why] || T.failed;
    if (m.lane === 'all') return T.all[m.what] || '';
    return T.said[m.what] ? T.said[m.what](infoOf(m.lane).name) : '';
  }

  function message(m) {
    if (m.type === 'bots:open') {
      open = true;
      opened = Date.now();
      [told, seen, still, drawn] = [null, null, false, ''];
      answer.textContent = '';
      if (m.lane) picked = m.lane;
      root.hidden = false;
    } else if (m.type === 'bots:close') {
      open = false;
      root.hidden = true;
    } else if (m.type === 'bots:pick') {
      if (open && bots.has(m.lane)) pick(m.lane);
    } else if (m.type === 'bots:list') {
      bots = new Map((Array.isArray(m.bots) ? m.bots : []).map(b => [b.lane, b]));
      if (!bots.has(picked)) {
        const lanes = inList();
        picked = lanes.find(l => bots.get(l).state === 'running') || lanes[0] || null;
      }
      watch();
    } else if (m.type === 'bots:seen') {
      seen = m;
      still = m.still === true;
    } else if (m.type === 'bots:answer') {
      answer.textContent = said(m);
    }
    draw();
  }

  // Mouse: over the game ---------------------------------------------------------------------------------------------

  let drag = null;
  const turn = { dx: 0, dy: 0, dz: 0 };
  function turned(dx, dy, dz) {
    if (!turn.dx && !turn.dy && !turn.dz) {
      requestAnimationFrame(() => {
        post('botsTurn', turn);
        turn.dx = turn.dy = turn.dz = 0;
      });
    }
    turn.dx += dx;
    turn.dy += dy;
    turn.dz += dz;
  }
  view.addEventListener('pointerdown', e => {
    if (e.button !== 0) return;
    drag = { x: e.clientX, y: e.clientY };
    view.setPointerCapture(e.pointerId);
  });
  view.addEventListener('pointermove', e => {
    if (!drag) return;
    turned(e.clientX - drag.x, e.clientY - drag.y, 0);
    drag = { x: e.clientX, y: e.clientY };
  });
  for (const end of ['pointerup', 'pointercancel', 'lostpointercapture']) view.addEventListener(end, () => { drag = null; });
  view.addEventListener('wheel', e => {
    e.preventDefault();
    turned(0, 0, e.deltaY);
  }, { passive: false });
  // A clicked button does not keep the keyboard: Space is for the bot, not for the last button.
  root.addEventListener('click', e => { if (e.detail > 0 && document.activeElement !== report) document.activeElement?.blur(); });

  // Keyboard ---------------------------------------------------------------------------------------------------------

  // Each key is a button of the card, and does nothing while that button is off.
  const KEYS = { ' ': toggle, r: again, g: visit, t: bring, o: only, h: hide, ...Object.fromEntries([...sides, ...verdicts].map((b, i) => [i + 1, b])) };
  let closing = false; // Escape or Home is down
  window.addEventListener('keydown', e => {
    if (!open) return;
    if (e.target === report && e.key !== 'Escape' && e.key !== 'Home') return; // (Ctrl+C, the arrows)
    if (e.key === 'Escape' || e.key === 'Home') {
      // It closes when the key goes up: the game would take one that is still down as its own (Escape: its menu). The
      // Home that opened the panel may still be down.
      e.preventDefault();
      if (!e.repeat && Date.now() - opened > 300) closing = true;
    } else if (e.key === 'ArrowDown' || e.key === 'ArrowUp') {
      e.preventDefault();
      step(e.key === 'ArrowDown' ? 1 : -1);
    } else if (!e.repeat && !e.ctrlKey && !e.altKey && !card.hidden) {
      const key = e.key.toLowerCase();
      const button = key === 'c' ? (still ? follow : stay) : KEYS[key];
      // (With a button reached by Tab, Space is that button's.)
      if (!button || (key === ' ' && document.activeElement?.tagName === 'BUTTON')) return;
      e.preventDefault();
      button.click();
    }
  });
  window.addEventListener('keyup', e => {
    if (!closing || (e.key !== 'Escape' && e.key !== 'Home')) return;
    closing = false;
    if (open) close();
  });
  window.addEventListener('blur', () => { closing = false; });

  return message;
}

let take = null;
window.addEventListener('message', e => {
  const m = e.data;
  if (!m || typeof m.type !== 'string' || !m.type.startsWith('bots:')) return;
  if (!take && m.type === 'bots:open') take = panel(m.lang);
  if (take) take(m);
});
