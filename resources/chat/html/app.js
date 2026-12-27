// The chat's page. VI:MP's client gives it what to show and opens it with the player's chat key; it gives back the line
// the player wrote. The messages are in docs/UI.md of VI-MP/VI-MP ("A page of your own"). What a player or a server says
// only ever goes in as text, never as HTML.
//
// Nothing here runs by itself: no timer repeats and nothing asks for frames, so a chat nobody writes in draws nothing.
(() => {
'use strict';
const $ = id => document.getElementById(id);
const chat = $('chat'), list = $('lines'), bar = $('bar'), entry = $('entry'), note = $('note'), hintBox = $('hints');
const SHOWN_MS = 14000, FADE_MS = 1000, KEPT = 200, HINTS = 6;

let config = { show: false, lines: 7, linesTyping: 12, max: 150 };
let lines = [];              // {el, until, timer, copy}, oldest first
let typing = false, fresh = false, scroll = 0, pick = -1;
let commands = [], extra = new Map();   // the client's and the server's; the resources' (chat:addSuggestion)
let sent = [], at = -1, draft = '';     // the lines sent before (Up / Down)
let tabBase = null, tabNext = -1, flashTimer = 0;

const tell = (name, body) => fetch(`https://${GetParentResourceName()}/${name}`, { method: 'POST', body: body || '' }).catch(() => {});
const chars = s => [...s];

// ---- the lines --------------------------------------------------------------------------------------------------
function part(parent, cls, text, tag = 'span') {
  const e = document.createElement(tag);
  if (cls) e.className = cls;
  e.textContent = text;
  parent.append(e);
  return e;
}

// l: {kind: 'player' | 'me' | 'note' | 'system', name, text, color, age (ms), stamp ('14:05')}
function add(l) {
  const el = document.createElement('div'), row = document.createElement('div'), text = document.createElement('span');
  const kind = ['player', 'me', 'note'].includes(l.kind) ? l.kind : 'system';
  el.className = 'line ' + kind;
  if (kind !== 'system' && /^#[0-9a-f]{6}$/i.test(l.color || '')) el.style.setProperty('--edge', l.color);
  row.className = 'row';
  text.className = 'text';
  part(text, 'stamp', l.stamp || new Date().toTimeString().slice(0, 5));
  if (kind === 'note') part(text, 'tag', l.name || '');
  else if (kind === 'me') part(text, 'name', '* ' + (l.name || ''));
  else if (kind === 'player') part(text, 'name', l.name || '');
  part(text, 'body', l.text || '');
  row.append(text);
  el.append(row);
  list.append(el);
  const o = { el, until: performance.now() + SHOWN_MS - (l.age || 0), timer: 0,
    copy: kind === 'player' ? `${l.name}: ${l.text}` : kind === 'me' ? `* ${l.name} ${l.text}` : l.text || '' };
  lines.push(o);
  while (lines.length > KEPT) { const old = lines.shift(); clearTimeout(old.timer); old.el.remove(); }
  if (typing && scroll) scroll++;       // the player reads older lines: they stay where they are
  if (typing && pick >= 0) pick++;
}

// Which lines show: the newest few for a while, or, while the player writes, more of them and all their times.
function layout() {
  const now = performance.now(), most = typing ? config.linesTyping : config.lines;
  scroll = typing ? Math.max(0, Math.min(scroll, lines.length - 1)) : 0;
  if (!typing) pick = -1;
  pick = Math.min(pick, lines.length - 1);
  lines.forEach((l, i) => {
    const back = lines.length - 1 - i, in_ = back >= scroll && back < scroll + most;
    clearTimeout(l.timer);
    const left = l.until - now;
    l.el.hidden = !in_ || (!typing && left <= 0);
    l.el.classList.toggle('picked', typing && back === pick);
    // It fades over its last second, once, and is then taken out of the drawing.
    l.el.classList.toggle('gone', !typing && left > 0 && left <= FADE_MS);
    if (!l.el.hidden && !typing) l.timer = setTimeout(layout, left > FADE_MS ? left - FADE_MS : left);
  });
  $('older').hidden = !typing || scroll + most >= lines.length;
  $('newer').hidden = !scroll;
  $('newer').textContent = scroll ? `${scroll} NEWER BELOW \u00b7 PGDN` : '';
  chat.classList.toggle('typing', typing);
}

// ---- the commands -----------------------------------------------------------------------------------------------
function fitting(prefix, whole) {
  const all = new Map();
  for (const c of [...commands, ...extra.values()]) {
    if (whole ? c.name !== prefix : !c.name.startsWith(prefix)) continue;
    const had = all.get(c.name);
    all.set(c.name, had ? { ...had, args: c.args || had.args, what: c.what || had.what } : c);
  }
  return [...all.values()];
}
function hints() {
  const text = entry.value, open = typing && text.startsWith('/'), args = text.includes(' ');
  const word = args ? text.slice(1).split(' ', 1)[0].toLowerCase() : tabNext >= 0 ? tabBase : text.slice(1).toLowerCase();
  const fit = open ? fitting(word, args) : [];
  hintBox.hidden = !fit.length;
  hintBox.replaceChildren(...fit.slice(0, HINTS).map((c, i) => {
    const row = document.createElement('div');
    row.className = 'hint' + (c.server ? ' server' : '') + (!args && i === Math.max(0, tabNext) ? ' on' : '');
    part(row, '', '/' + c.name, 'b');
    const what = part(row, '', '');
    if (c.args) part(what, '', c.args, 'i');
    what.append(c.what || '');
    part(row, '', c.server ? 'SERVER' : '', 'em');
    return row;
  }));
  if (fit.length > HINTS) part(hintBox, 'more', `+${fit.length - HINTS} MORE \u00b7 TAB`, 'div');
}
// Tab: the command that fits, else what all that fit share; again: each one that fits, in turn.
function complete() {
  const text = entry.value;
  if (!text.startsWith('/') || text.includes(' ')) return;
  if (tabNext < 0) tabBase = text.slice(1).toLowerCase();
  const fit = fitting(tabBase, false).map(c => c.name);
  if (!fit.length) return;
  if (tabNext < 0) {
    let shared = fit[0];
    for (const f of fit) while (!f.startsWith(shared)) shared = shared.slice(0, -1);
    const done = fit.length === 1 ? `/${fit[0]} ` : '/' + shared;
    if (done.length > text.length) return write(done);
  }
  const next = (tabNext + 1) % fit.length;
  write('/' + fit[next]);
  tabNext = next;
  hints();
}

// ---- the entry line --------------------------------------------------------------------------------------------
function write(text) {
  entry.value = text;
  entry.setSelectionRange(text.length, text.length);
  edited();
}
function edited() {
  if (chars(entry.value).length > config.max) entry.value = chars(entry.value).slice(0, config.max).join('');
  tabNext = -1;
  bar.classList.toggle('cmd', entry.value.startsWith('/'));
  $('chip').firstElementChild.textContent = entry.value.startsWith('/') ? 'CMD' : 'SAY';
  status();
  hints();
}
function status(flash) {
  clearTimeout(flashTimer);
  const n = chars(entry.value).length;
  note.className = flash ? 'flash' : n + 10 >= config.max ? 'near' : '';
  note.textContent = flash || (n ? `${n}/${config.max}` : '/HELP COMMANDS \u00b7 ESC CLOSE');
  if (flash) flashTimer = setTimeout(() => status(), 1400);
}
function open(text) {
  typing = true;
  fresh = false;
  scroll = 0; pick = -1; at = -1; draft = '';
  bar.hidden = false;
  write(text || '');
  layout();
  entry.focus();
}
function close() {
  typing = false;
  bar.hidden = true;
  entry.blur();
  hints();
  layout();
}
function copyPicked() {
  const l = lines[lines.length - 1 - pick];
  const keep = entry.value, from = entry.selectionStart;
  entry.value = l.copy;
  entry.select();
  const ok = document.execCommand('copy');
  entry.value = keep;
  entry.setSelectionRange(from, from);
  if (ok) status('LINE COPIED');
}

entry.addEventListener('keydown', e => {
  // The key that opened the chat is still held: Windows repeats it, and its letter is not part of the line.
  if (!e.repeat) fresh = true;
  if (!fresh) return e.preventDefault();
  if (e.isComposing) return;
  switch (e.key) {
    case 'Enter': {
      e.preventDefault();
      if (e.repeat) return;
      const text = entry.value;
      if (text) { if (sent[sent.length - 1] !== text) sent.push(text); if (sent.length > 50) sent.shift(); }
      close();
      if (text) tell('vimp-chat-send', text); else tell('vimp-chat-close', 'Enter');
      return;
    }
    case 'Escape': e.preventDefault(); close(); tell('vimp-chat-close', 'Escape'); return;
    case 'Tab': e.preventDefault(); complete(); return;
    case 'PageUp': e.preventDefault(); scroll += 5; layout(); return;
    case 'PageDown': e.preventDefault(); scroll = Math.max(0, scroll - 5); layout(); return;
    case 'ArrowUp': case 'ArrowDown': {
      e.preventDefault();
      const up = e.key === 'ArrowUp';
      if (e.ctrlKey) {      // pick a line, to copy it
        pick = up ? (pick < 0 ? scroll : Math.min(pick + 1, lines.length - 1)) : Math.max(-1, pick - 1);
        if (pick >= scroll + config.linesTyping) scroll = pick - config.linesTyping + 1;
        if (pick >= 0 && pick < scroll) scroll = pick;
        layout();
      } else if (up ? at < sent.length - 1 : at >= 0) {
        if (at < 0) draft = entry.value;
        at += up ? 1 : -1;
        write(at < 0 ? draft : sent[sent.length - 1 - at]);
      }
      return;
    }
    case 'c': case 'C':
      if (e.ctrlKey && !e.altKey && pick >= 0 && entry.selectionStart === entry.selectionEnd) { e.preventDefault(); copyPicked(); }
  }
});
entry.addEventListener('beforeinput', e => { if (!fresh) e.preventDefault(); });
entry.addEventListener('input', edited);
for (const [what, said] of [['copy', 'COPIED'], ['cut', 'CUT'], ['paste', 'PASTED']])
  entry.addEventListener(what, () => { if (pick < 0 || what !== 'copy') setTimeout(() => status(said)); });
bar.addEventListener('submit', e => e.preventDefault());
// The game hands the keyboard over a moment after it says "open", and may take it for another page.
const again = () => { if (typing && document.activeElement !== entry) entry.focus(); };
window.addEventListener('focus', again);
entry.addEventListener('blur', () => setTimeout(again));

// ---- what VI:MP says ---------------------------------------------------------------------------------------------
const handlers = {
  'vimp:look'(m) {
    const css = document.documentElement.style;
    for (const [name, value] of Object.entries(m.colors || {})) if (/^#[0-9a-f]{6}$/i.test(value)) css.setProperty('--' + name, value);
    if (m.scale > 0) css.setProperty('--scale', m.scale);
    css.setProperty('--lift', m.lift || 0);
  },
  'vimp:chat'(m) { config = { ...config, ...m }; chat.hidden = !config.show; layout(); },
  'vimp:chat:lines'(m) {
    if (m.clear) { lines.forEach(l => clearTimeout(l.timer)); lines = []; list.replaceChildren(); }
    for (const l of m.lines || []) add(l);
    layout();
  },
  'vimp:chat:commands'(m) { commands = m.commands || []; hints(); },
  'vimp:chat:open'(m) { open(m.text); },
  'vimp:chat:close'() { if (typing) close(); },
  // From this resource's client.lua, for scripts that use FiveM's chat events.
  'suggest'(m) { for (const c of m.commands) extra.set(c.name, c); hints(); },
  'unsuggest'(m) { extra.delete(m.name); hints(); },
};
window.addEventListener('message', e => {
  const m = e.data;
  if (m && typeof m === 'object' && Object.hasOwn(handlers, m.type)) handlers[m.type](m);
});
tell('vimp-ready');
})();
