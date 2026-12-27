// The player list's page. VI:MP's client says who to show, in order, at most four times a second and only when something
// changed. Names only ever go in as text, never as HTML.
(() => {
'use strict';
const $ = q => document.querySelector(q);
const colour = c => /^#[0-9a-f]{6}$/i.test(c || '') ? c : '';
// The game's own way of writing a distance.
const metres = m => m >= 1000 ? `${(m / 1000).toFixed(1)} km` : `${Math.round(m)} m`;

function row() {
  const e = document.createElement('div');
  for (const c of ['dot', 'name', 'state', 'health', 'far']) {
    const s = document.createElement('span');
    s.className = c;
    if (c === 'dot' || c === 'health') s.append(document.createElement('i'));
    e.append(s);
  }
  return e;
}
const put = (e, text) => { if (e.textContent !== text) e.textContent = text; };

// r: {name, state, color, word, me, down, away, talking, health (0 to 1, or -1), bar, dist (metres, or -1)}
function fill(e, r) {
  const [dot, name, state, health, far] = e.children;
  e.className = 'row' + ['me', 'down', 'away', 'talking'].filter(k => r[k]).map(k => ' ' + k).join('');
  dot.style.setProperty('--state', colour(r.color));
  put(name, r.name || '');
  put(state, r.state || '');
  state.style.setProperty('--word', colour(r.word));
  health.classList.toggle('on', r.health >= 0);
  health.firstElementChild.style.width = r.health > 0 ? `${Math.min(100, r.health * 100)}%` : '0';
  health.style.setProperty('--bar', colour(r.bar));
  put(far, r.dist >= 0 ? metres(r.dist) : '');
}

const handlers = {
  'vimp:look'(m) {
    const css = document.documentElement.style;
    for (const [name, value] of Object.entries(m.colors || {})) if (colour(value)) css.setProperty('--' + name, value);
    if (m.scale > 0) css.setProperty('--scale', m.scale);
  },
  'vimp:players'(m) {
    $('#list').hidden = !m.show;
    if (!m.show) return;
    put($('h1'), m.title || 'PLAYERS');
    put($('#summary'), m.summary || '');
    put($('kbd'), m.key || '');
    $('kbd').hidden = !m.key;
    const rows = $('#rows'), all = m.rows || [];
    while (rows.children.length > all.length) rows.lastElementChild.remove();
    while (rows.children.length < all.length) rows.append(row());
    all.forEach((r, i) => fill(rows.children[i], r));
    $('footer').hidden = !m.more;
    put($('footer'), m.more ? `AND ${m.more} MORE` : '');
  },
};
window.addEventListener('message', e => {
  const m = e.data;
  if (m && typeof m === 'object' && Object.hasOwn(handlers, m.type)) handlers[m.type](m);
});
fetch(`https://${GetParentResourceName()}/vimp-ready`, { method: 'POST', body: '' }).catch(() => {});
})();
