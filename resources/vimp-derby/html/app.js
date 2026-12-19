(() => {
	const $ = (id) => document.getElementById(id);
	const esc = (s) => String(s || '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));

	const list = (items) => Array.isArray(items) ? items.filter((item) => item && typeof item === 'object') : [];
	const number = (value, fallback = 0) => typeof value === 'number' && Number.isFinite(value) ? value : fallback;
	const percent = (hp, maxHp) => Math.max(0, Math.min(100, Math.round(100 * number(hp, maxHp) / maxHp)));

	const PHASE_TEXT = {
		waiting: 'Esperando jugadores',
		lobby: 'Próxima partida',
		preparing: 'Preparando autos',
		countdown: '¡Atentos!',
		running: 'En curso',
		ended: 'Fin de la ronda',
	};

	let state = null;
	let me = 0;
	let personal = 'none';
	let clock = { left: 0, at: 0 };
	let bigTimer = null;
	let subTimer = null;
	let countdownValue = null;
	let toastTimer = null;
	let hurtTimer = null;

	const show = (el, on) => el.classList.toggle('hidden', !on);
	const mine = (entry) => me > 0 && entry.id === me;
	const maxHealth = () => Math.max(1, number(state?.maxHealth, 100));
	const aliveMe = () => state?.alive.find(mine);
	const outMe = () => state?.out.find(mine);
	const isPlaying = () => !!aliveMe() && personal !== 'eliminated';
	const hasRound = () => !!state && ['preparing', 'countdown', 'running', 'ended'].includes(state.phase);

	function resetTransient() {
		for (const timer of [bigTimer, subTimer, toastTimer, hurtTimer]) clearTimeout(timer);
		countdownValue = null;
		for (const id of ['big', 'sub', 'warn', 'hit-toast', 'myhp', 'winner']) show($(id), false);
		$('myhp').classList.remove('hurt');
	}

	function hpColor(hp) {
		if (hp > 60) return '#3ee07a';
		if (hp > 30) return '#ffc531';
		return '#ff4f2b';
	}

	function big(text, cls, ms) {
		clearTimeout(bigTimer);
		const el = $('big');
		el.textContent = text;
		el.className = 'pop' + (cls ? ' ' + cls : '');
		void el.offsetWidth;
		show(el, true);
		if (ms) bigTimer = setTimeout(() => show(el, false), ms);
	}

	function sub(text, ms) {
		clearTimeout(subTimer);
		const el = $('sub');
		el.textContent = text;
		show(el, !!text);
		if (ms && text) subTimer = setTimeout(() => show(el, false), ms);
	}

	function mmss(s) {
		s = Math.max(0, Math.floor(s));
		const m = Math.floor(s / 60), r = s % 60;
		return m > 0 ? `${m}:${String(r).padStart(2, '0')}` : `${r}s`;
	}

	function renderBar() {
		if (!state) return;
		show($('bar'), true);
		let text = PHASE_TEXT[state.phase] || state.phase;
		if (state.arena && state.phase !== 'waiting' && state.phase !== 'lobby') {
			text = `${state.arena.name} · ${text}`;
			if (state.phase === 'running' && state.shrinking) text += ' · ¡la zona se cierra!';
		}
		$('bar-text').textContent = text;
		tickClock();
	}

	function tickClock() {
		const el = $('bar-time');
		const left = Math.max(0, clock.left - Math.floor((performance.now() - clock.at) / 1000));
		const timed = state && state.phase !== 'waiting';
		el.textContent = timed ? mmss(left) : '';
		el.classList.toggle('urgent', !!timed && left <= 10 &&
			(state.phase === 'running' || state.phase === 'lobby'));
		const count = state?.phase === 'countdown' && isPlaying() && left > 0 ? left : null;
		if (count !== countdownValue) {
			const wasCounting = countdownValue !== null;
			countdownValue = count;
			if (count !== null) big(String(count));
			else if (wasCounting) show($('big'), false);
		}
	}
	setInterval(tickClock, 250);

	function renderLobby() {
		const inRound = hasRound();
		const eliminated = inRound && (personal === 'eliminated' || !!outMe());
		const observing = inRound && !aliveMe() && !eliminated;
		const visible = !!state && (!inRound || eliminated || observing);
		show($('lobby'), visible);
		if (!visible) return;
		const q = state.queue;
		const queued = q.some(mine);
		$('lobby-title').textContent = eliminated ? 'ELIMINADO' : observing ? 'FUERA DE LA RONDA' : 'LOBBY';
		let status;
		if (eliminated) status = outMe()?.reason || 'Espera la próxima ronda.';
		else if (observing) status = state.phase === 'ended'
			? 'Espera la próxima ronda.'
			: 'No participas en esta ronda. Puedes entrar a la próxima.';
		else if (state.phase === 'waiting') {
			const needed = Math.max(0, number(state.minPlayers) - q.length);
			status = needed === 1 ? 'Falta 1 jugador.' : `Faltan ${needed} jugadores.`;
		} else status = 'La ronda comienza pronto.';
		$('lobby-status').textContent = status;
		$('lobby-count').textContent = `${q.length}/${number(state.maxPlayers, q.length)} en cola · ${queued ? 'Estás en la cola' : 'No estás en la cola'}`;
		$('lobby-list').innerHTML = q.slice(0, 6).map((p) =>
			`<li class="${mine(p) ? 'me' : ''}"><span>${esc(p.name)}${mine(p) ? ' (tú)' : ''}</span></li>`).join('');
		show($('lobby-more'), q.length > 6);
		$('lobby-more').textContent = q.length > 6 ? `+${q.length - 6} en cola` : '';
	}

	function renderRoster() {
		const visible = hasRound();
		show($('roster'), !!visible);
		if (!visible) return;
		$('alive-count').textContent = state.alive.length;
		$('out-count').textContent = state.out.length;
		show($('out-heading'), state.out.length > 0);
		const top = (rows) => {
			const local = rows.find(mine);
			return local ? [local, ...rows.filter((p) => p !== local)].slice(0, 6) : rows.slice(0, 6);
		};
		$('alive-list').innerHTML = top(state.alive).map((p) => {
			const pct = percent(p.hp, maxHealth());
			const kills = Math.max(0, Math.floor(number(p.kills)));
			return `<li class="${mine(p) ? 'me' : ''}">
				<div class="alive-row"><span>${esc(p.name)}${mine(p) ? ' (tú)' : ''}</span><span class="k">${kills ? kills + ' elim. · ' : ''}${pct}%</span></div>
				<div class="mini-hp" aria-hidden="true"><div class="mini-hp-fill" style="width:${pct}%;background:${hpColor(pct)}"></div></div>
			</li>`;
		}).join('') + (state.alive.length > 6 ? `<li class="more">+${state.alive.length - 6} en juego</li>` : '');
		$('out-list').innerHTML = top(state.out).map((p) =>
			`<li class="${mine(p) ? 'me' : ''}"><span>${esc(p.name)}${mine(p) ? ' (tú)' : ''}</span><span class="k">${esc(p.reason || '')}</span></li>`).join('')
			+ (state.out.length > 6 ? `<li class="more">+${state.out.length - 6} fuera</li>` : '');
	}

	function renderMyHp(hp) {
		const playing = state && (state.phase === 'countdown' || state.phase === 'running') && isPlaying();
		show($('myhp'), !!playing);
		if (!playing) return;
		const pct = percent(hp, maxHealth());
		$('myhp-track').setAttribute('aria-valuenow', String(pct));
		$('myhp-val').textContent = `${pct}%`;
		const fill = $('myhp-fill');
		fill.style.width = `${pct}%`;
		fill.style.background = hpColor(pct);
	}

	function hitToast(text, cls) {
		clearTimeout(toastTimer);
		const el = $('hit-toast');
		el.textContent = text;
		el.className = cls;
		show(el, true);
		toastTimer = setTimeout(() => show(el, false), 1400);
	}

	function renderWinner() {
		const w = state && state.phase === 'ended' && state.winner;
		show($('winner'), !!w);
		if (!w) return;
		$('winner-label').textContent = w.draw ? 'EMPATE' : 'GANADOR';
		$('winner-name').textContent = w.name;
		$('winner-detail').textContent = w.draw ? '' : (mine(w) ? '¡Ganaste!' : `${number(w.kills)} eliminación(es)`);
		show($('big'), false);
		show($('warn'), false);
		show($('myhp'), false);
	}

	function onState(s, myId) {
		if (!s || !Object.hasOwn(PHASE_TEXT, s.phase)) {
			state = null;
			me = 0;
			personal = 'none';
			clock = { left: 0, at: performance.now() };
			resetTransient();
			for (const id of ['bar', 'roster', 'lobby']) show($(id), false);
			$('feed').replaceChildren();
			return;
		}
		const nextMe = number(myId);
		if (state && (state.matchId !== s.matchId || nextMe !== me)) {
			resetTransient();
			personal = 'none';
			// Keep the server's start/cancellation announcements, which can arrive before the snapshot.
			for (const el of $('feed').children) {
				if (el.classList.contains('kill') || el.classList.contains('go')) el.classList.add('hidden');
			}
		}
		if (s.phase === 'waiting' || s.phase === 'lobby') personal = 'none';
		if (s.phase === 'ended' && state?.phase !== 'ended') resetTransient();
		state = { ...s, alive: list(s.alive), out: list(s.out), queue: list(s.queue) };
		me = nextMe;
		clock = { left: number(s.timeLeft), at: performance.now() };
		if (!isPlaying()) show($('warn'), false);
		renderBar(); renderRoster(); renderLobby(); renderWinner();
		renderMyHp(aliveMe()?.hp);
	}

	function feed(text, kind) {
		const box = $('feed');
		const el = document.createElement('div');
		el.className = 'feed-item ' + (kind || 'info');
		el.textContent = text;
		box.prepend(el);
		while (box.children.length > 6) box.lastChild.remove();
		setTimeout(() => el.classList.add('fade'), 6000);
		setTimeout(() => el.remove(), 6700);
	}

	function onPersonal(m) {
		if (!['none', 'loading', 'ready', 'eliminated'].includes(m.mode)) return;
		personal = m.mode;
		if (m.mode === 'loading') { sub(`Cargando ${m.arena}...`); }
		else if (m.mode === 'ready') { sub('Listo. Esperando al resto...'); }
		else if (m.mode === 'eliminated') {
			countdownValue = null;
			show($('warn'), false);
			show($('myhp'), false);
			if (hasRound() && state.phase !== 'ended') {
				big('ELIMINADO', 'dead', 3500);
				sub([m.reason, m.place ? 'puesto #' + m.place : ''].filter(Boolean).join(' · '), 3500);
			} else sub('');
		} else { sub(''); }
		renderRoster(); renderLobby();
	}

	function onWarn(m) {
		if (!m.kind || state?.phase !== 'running' || !isPlaying()) return show($('warn'), false);
		show($('warn'), true);
		$('warn-text').textContent = m.text;
		$('warn-time').textContent = typeof m.left === 'number' && Number.isFinite(m.left) ? m.left.toFixed(1) + 's' : '';
	}

	window.addEventListener('message', (e) => {
		const m = e.data || {};
		switch (m.type) {
			case 'state': onState(m.state, m.me); break;
			case 'feed': feed(m.text, m.kind); break;
			case 'countdown':
				if (state?.phase === 'countdown' && m.playing && isPlaying()) tickClock();
				break;
			case 'go':
				if (state?.phase === 'running' && isPlaying()) { sub(''); big('¡YA!', 'go', 1200); }
				break;
			case 'personal': onPersonal(m); break;
			case 'warn': onWarn(m); break;
			case 'myhp': renderMyHp(m.hp); break;
			case 'damage':
				if (state?.phase !== 'running' || !isPlaying()) break;
				renderMyHp(m.hp);
				$('myhp').classList.add('hurt');
				clearTimeout(hurtTimer);
				hurtTimer = setTimeout(() => $('myhp').classList.remove('hurt'), 350);
				hitToast(`-${m.dmg} HP · ${m.by}`, 'hurt');
				break;
			case 'hit':
				if (state?.phase === 'running' && isPlaying()) {
					hitToast(`-${m.dmg} HP a ${m.target} (${percent(m.hp, maxHealth())}%)`, 'hit');
				}
				break;
			case 'toast':
				hitToast(m.text, m.cls || 'hit');
				break;
			case 'copy':
				copyText(m.text || '').then((ok) => {
					fetch(`https://${res}/copyResult`, {
						method: 'POST',
						body: JSON.stringify({ ok: !!ok, seq: m.seq || 0 }),
					}).catch(() => {});
				});
				break;
		}
	});

	async function copyText(text) {
		try {
			if (navigator.clipboard && navigator.clipboard.writeText) {
				await navigator.clipboard.writeText(text);
				return true;
			}
		} catch (_) {}
		try {
			const ta = document.createElement('textarea');
			ta.value = text;
			ta.setAttribute('readonly', '');
			ta.style.position = 'fixed';
			ta.style.top = '-9999px';
			ta.style.left = '-9999px';
			document.body.appendChild(ta);
			ta.focus();
			ta.select();
			const ok = document.execCommand('copy');
			ta.remove();
			if (ok) return true;
		} catch (_) {}
		return false;
	}

	const res = typeof GetParentResourceName === 'function' ? GetParentResourceName() : 'vimp-derby';
	fetch(`https://${res}/ready`, { method: 'POST', body: '{}' }).catch(() => {});
})();
