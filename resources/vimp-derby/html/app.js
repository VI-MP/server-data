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
	const mine = (entry) => me > 0 && String(entry.id) === String(me);
	const maxHealth = () => Math.max(1, number(state?.maxHealth, 100));
	const aliveMe = () => state?.alive.find(mine);
	const outMe = () => state?.out.find(mine);
	const isPlaying = () => !!aliveMe() && personal !== 'eliminated';
	const hasRound = () => !!state && ['preparing', 'countdown', 'running', 'ended'].includes(state.phase);


	let zones = [], garageOpen = false, power = null, garageKey = 'J', models = [], selected = null, pending = null;
	let garageNoticeTimer = null, closing = false, ringStamp = '';
	let previewModel = null, previewStatus = 'unavailable', previewSupported = false;
	let previewSeq = 0, previewRequest = 0, previewDebounce = null, previewTimeout = null;
	let modelCards = new Map(), garageNotice = '', equipRequest = null;
	const same = (a, b) => a != null && b != null && String(a) === String(b);
	const myQueue = () => state?.queue.find(mine);
	const near = () => zones.filter(z => z.distance <= 22 || z.inside).sort((a,b) => Number(b.inside) - Number(a.inside) || a.distance - b.distance)[0];
	const raceView = () => !!state && (isPlaying() || !!outMe() || !!myQueue());
	const localView = () => !garageOpen && (raceView() || !!near());
	const hintFor = (z) => {
		if (z.kind === 'garage') return z.inside ? (z.inVehicle ? 'Baja del auto para abrir tu garaje.' : 'Abre tu garaje: ' + (garageKey ? garageKey + ' · ' : '') + '/ddgarage') : 'Acércate para elegir tu auto.';
		if (z.kind === 'lobby') return 'Zona libre. Aquí no entras a ninguna cola.';
		if (same(myQueue()?.arenaId,z.id)) return 'Ya estás en cola. Sal de la zona para retirarte.';
		return z.inside ? (z.inVehicle ? 'Baja del auto para entrar a la cola.' : 'Permanece dentro para entrar a la cola.') : 'Entra a pie en la zona para hacer fila.';
	};
	const zoneTitles = {arena:'ACCESO A LA ARENA',garage:'GARAJE',lobby:'LOBBY LIBRE'};
	const signs = {arena:'A',garage:'G',lobby:'L'};
	const shortText = (v,n=72) => String(v ?? '').slice(0,n);
	function resetZoneView() {
		const box=$('zone-pins'); if(box.firstChild) box.replaceChildren();
		show($('zone-ring'), false); show($('zone-guide'), false);
	}
	const setText = (node, value) => { if (node.textContent !== value) node.textContent = value; };
	const setStyle = (node, prop, value) => { if (node.style[prop] !== value) node.style[prop] = value; };
	function placeRing(ring, outline) {
		show(ring, !!outline);
		if (!outline) return;
		const pts = outline.ring.map(p => [Math.round(p.x*1000), Math.round(p.y*1000)]);
		const points = pts.map(([x,y]) => x+','+y).join(' ');
		const stamp = outline.kind+'|'+points;
		if (stamp===ringStamp) return;
		ringStamp=stamp;
		// Bound the painted viewport to the actual footprint instead of updating a full-screen SVG.
		const sx=pts.map(p=>p[0]), sy=pts.map(p=>p[1]);
		const minX=Math.max(0,Math.min(...sx)-5), minY=Math.max(0,Math.min(...sy)-5);
		const width=Math.max(1,Math.min(1000,Math.max(...sx)+5)-minX);
		const height=Math.max(1,Math.min(1000,Math.max(...sy)+5)-minY);
		ring.dataset.kind=outline.kind;
		setStyle(ring,'left',minX/10+'%'); setStyle(ring,'top',minY/10+'%');
		setStyle(ring,'width',width/10+'%'); setStyle(ring,'height',height/10+'%');
		ring.setAttribute('viewBox',minX+' '+minY+' '+width+' '+height);
		ring.firstElementChild.setAttribute('points',points);
	}
	function renderZones() {
		const anchor = near(), box = $('zone-pins');
		if (!state || garageOpen || isPlaying()) { resetZoneView(); return; }
		const ring = $('zone-ring'), validPt = p => p && Number.isFinite(p.x) && Number.isFinite(p.y) && p.x>=0 && p.x<=1 && p.y>=0 && p.y<=1;
		const outline = zones.filter(z=>(z.kind==='garage'||z.kind==='arena')&&Array.isArray(z.ring)&&z.ring.length===12&&z.ring.every(validPt)).sort((a,b)=>a.distance-b.distance)[0];
		placeRing(ring,outline);
		const occupied = [];
		// Labels only at real projected coordinates. Never invent an offscreen direction or minimap position.
		const points = zones.filter(z=>Number.isFinite(z.sx)&&Number.isFinite(z.sy)&&z.sx>=0.07&&z.sx<=0.93&&z.sy>=0.09&&z.sy<=0.86)
			.sort((a,b)=> a.distance-b.distance);
		const visible = new Set();
		for (const z of points) {
			if (occupied.length===3 || occupied.some(q=>Math.abs(q.sx-z.sx)<0.15 && Math.abs(q.sy-z.sy)<0.075)) continue;
			occupied.push(z);
			const k = z.kind + ':' + z.id;
			visible.add(k);
			let pin = Array.from(box.children).find(p=>p.dataset.zone === k);
			if(!pin) { pin=document.createElement('div'); pin.dataset.zone=k; pin.className='zone-pin '+z.kind; pin.append(document.createElement('b'),document.createElement('span')); box.append(pin); }
			setText(pin.firstChild,signs[z.kind]); setText(pin.lastChild,z.label+' · '+Math.round(z.distance)+' m');
			setStyle(pin,'left',(Math.round(z.sx*1000)/10)+'%'); setStyle(pin,'top',(Math.round(z.sy*1000)/10)+'%');
		}
		for (const el of Array.from(box.children)) if(!visible.has(el.dataset.zone)) el.remove();
		show($('zone-guide'), !!anchor);
		if (!anchor) return;
		const guide=$('zone-guide'); if(guide.dataset.kind!==anchor.kind) guide.dataset.kind=anchor.kind;
		setText($('zone-code'),signs[anchor.kind]);
		setText($('zone-kind'),zoneTitles[anchor.kind] + (anchor.inside ? ' · AQUÍ' : ' · '+Math.round(anchor.distance)+' M'));
		setText($('zone-label'),anchor.label);
		setText($('zone-instruction'),hintFor(anchor));
	}
	function receiveZones(data) {
		const prior=near();
		zones=list(data).filter(z=>Object.hasOwn(signs,z.kind)&& Number.isFinite(z.distance)&&z.distance>=0)
			.map(z=>({...z,label:shortText(z.label||zoneTitles[z.kind]),inside:z.inside===true}));
		renderZones();
		const current=near();
		if (prior?.kind!==current?.kind || prior?.id!==current?.id || prior?.inside!==current?.inside) {
			renderLobby();renderBar();renderRoster();show($('feed'),localView());renderWinner();
		}
	}
	async function post(name, data) {
		const ac=new AbortController(), timer=setTimeout(()=>ac.abort(),2200);
		try {
			const r=await fetch('https://'+res+'/'+name,{method:'POST',headers:{'Content-Type':'application/json; charset=UTF-8'},body:JSON.stringify(data||{}),signal:ac.signal});
			if(!r.ok) return false;
			const out=await r.json(); return out?.ok === true || out===true;
		} catch (_) {return false;} finally {clearTimeout(timer);}
	}
	function refreshCards() {
		const el=$('garage-models');
		if (modelCards.size !== models.length || models.some(({id,label}, i) => modelCards.get(id)?.key !== i+'\0'+label)) {
			const focused=document.activeElement?.dataset?.model;
			modelCards=new Map();
			el.replaceChildren();
			for (const [idx,model] of models.entries()) {
				const b=document.createElement('button'); b.type='button'; b.className='model'; b.dataset.model=model.id;
				const numberTag=document.createElement('span'), title=document.createElement('b'), flag=document.createElement('span');
				numberTag.className='model-no'; numberTag.textContent=String(idx+1).padStart(2,'0');
				title.textContent=model.label; flag.className='model-flag';
				b.append(numberTag,title,flag); el.append(b);
				modelCards.set(model.id,{button:b,flag,key:idx+'\0'+model.label});
			}
			modelCards.get(focused)?.button.focus({preventScroll:true});
		}
		$('garage-total').textContent=String(models.length).padStart(2,'0');
		for (const [id,{button,flag}] of modelCards) {
			button.setAttribute('aria-pressed',String(previewModel===id));
			flag.textContent=pending===id?'GUARDANDO…':selected===id?'✓ EQUIPADO':previewModel===id?'EN VISTA':'VER';
		}
	}
	function drawGarageControls() {
		refreshCards();
		const model=models.find(x=>x.id===previewModel);
		const equipped=models.find(x=>x.id===selected);
		const status=$('garage-preview-status'), label=$('garage-preview-model'), equip=$('garage-equip');
		const fallback=$('garage-preview-fallback'), left=$('garage-previous'), right=$('garage-next');
		if (label) label.textContent=model?.label??'Sin vehículo';
		if (fallback) show(fallback,!!model&&previewStatus==='unavailable');
		const drawing = window.derbyTurntable?.display(previewStatus==='unavailable' ? model?.id : null);
		if (status) status.textContent=!model?'No hay vehículos disponibles.':previewStatus==='ready'?'Cámara del garaje lista.':previewStatus==='loading'?'Preparando el auto…':drawing?'Vista ilustrativa · 360°':'Catálogo · Sin vista previa';
		for (const id of ['garage-orbit-left','garage-orbit-right']) {
			const button=$(id);
			if (button) button.disabled=!model||(!drawing&&previewStatus!=='ready');
		}
		if (equip) {
			equip.disabled=!model||selected===previewModel||!!pending;
			equip.textContent=pending?'Guardando…':model&&selected===previewModel?'Equipado':'Equipar auto';
		}
		for (const button of [left,right]) if (button) button.disabled=models.length < 2;
		$('garage-feedback').textContent=garageNotice || (!model?'No hay autos habilitados.':pending?'Esperando confirmación…':equipped?'Equipado: '+equipped.label:'Elige un auto y presiona Equipar.');
	}
	function clearPreviewTimers() {
		clearTimeout(previewDebounce); clearTimeout(previewTimeout);
		previewDebounce=null; previewTimeout=null;
	}
	function finishPreview(id, request, status) {
		if (!garageOpen||previewModel!==id||previewRequest!==request||previewStatus!=='loading') return;
		clearTimeout(previewTimeout);
		previewStatus=status;
		drawGarageControls();
	}
	function browseModel(id) {
		if (!garageOpen||previewModel===id||!models.some(model=>model.id===id)) return;
		clearPreviewTimers();
		previewModel=id;
		const request=previewRequest=++previewSeq;
		previewStatus=previewSupported?'loading':'unavailable';
		drawGarageControls();
		if (!previewSupported) return;
		previewDebounce=setTimeout(()=>{
			if(!garageOpen||request!==previewRequest) return;
			previewTimeout=setTimeout(()=>finishPreview(id,request,'unavailable'),7000);
			post('garagePreview',{id,request}).then(ok=>{if(!ok)finishPreview(id,request,'unavailable');});
		},110);
	}
	function equipModel() {
		const id=previewModel;
		if (!garageOpen||pending||selected===id||!models.some(model=>model.id===id)) return;
		const request=equipRequest={id,acknowledged:false};
		pending=id; garageNotice=''; drawGarageControls();
		const release=()=>{
			if(!garageOpen||equipRequest!==request)return;
			clearTimeout(garageNoticeTimer);
			equipRequest=null; pending=null;
			garageNotice='No se confirmó el cambio. Puedes reintentarlo.';
			drawGarageControls();
		};
		clearTimeout(garageNoticeTimer);
		garageNoticeTimer=setTimeout(release,5200);
		post('garageSelect',{id}).then(ok=>{if(!ok&&!request.acknowledged)release();});
	}
	function browseAdjacent(direction) {
		const i=models.findIndex(model=>model.id===previewModel);
		if (models.length<2) return;
		const model=models[(i+direction+models.length)%models.length];
		browseModel(model.id);
		modelCards.get(model.id)?.button.focus({preventScroll:true});
	}
	function renderGarage(m) {
		const wasOpen=garageOpen, oldSelected=selected;
		garageOpen=m.open===true;
		if (typeof m.key==='string') garageKey=shortText(m.key,14);
		document.body.classList.toggle('in-garage',garageOpen); show($('garage'),garageOpen);
		if (!garageOpen) {
			window.derbyTurntable?.display(null);
			clearPreviewTimers(); clearTimeout(garageNoticeTimer);
			closing=false; pending=null; equipRequest=null; garageNotice=''; garageEscapeDown=false;
			previewModel=null; previewRequest=0; previewSupported=false;
			if (wasOpen&&$('garage').contains(document.activeElement)) document.activeElement.blur();
			renderZones();renderLobby();renderBar();renderRoster();show($('feed'),localView());return;
		}
		const uniqueIDs=new Set();
		models=list(m.models).filter(x=>typeof x.id==='string'&&x.id.length&&x.id.length<65&&!uniqueIDs.has(x.id)&&uniqueIDs.add(x.id))
			.slice(0,64).map(x=>({id:x.id,label:shortText(x.label||x.id)}));
		const contains=id=>models.some(x=>x.id===id);
		selected=contains(m.selected)?m.selected:null;
		const hostPending=contains(m.pending)?m.pending:null;
		if (equipRequest && (selected===equipRequest.id || (equipRequest.acknowledged&&!hostPending))) {
			clearTimeout(garageNoticeTimer);
			garageNotice=selected===equipRequest.id?'Auto equipado.':'No se confirmó el cambio. Puedes reintentarlo.';
			equipRequest=null;
		}
		if (equipRequest&&hostPending===equipRequest.id) equipRequest.acknowledged=true;
		pending=hostPending??equipRequest?.id??null;
		if (wasOpen&&selected!==oldSelected&&selected) garageNotice='Auto equipado.';
		const hasStatus=['loading','ready','unavailable'].includes(m.previewStatus);
		if (hasStatus) previewSupported=true;
		if (!wasOpen||!contains(previewModel)) {
			clearPreviewTimers();
			previewModel=contains(m.preview)?m.preview:selected??models[0]?.id??null;
			previewRequest=0;
			previewStatus=hasStatus&&m.preview===previewModel?m.previewStatus:'unavailable';
		}
		if (hasStatus&&m.preview===previewModel&&(m.previewRequest??0)===previewRequest) {
			previewStatus=m.previewStatus;
			if (previewStatus!=='loading') clearTimeout(previewTimeout);
		}
		drawGarageControls();
		if (!wasOpen) (modelCards.get(previewModel)?.button||$('garage-close')).focus({preventScroll:true});
		resetZoneView();
	}
	let garageEscapeDown=false;
	async function closeGarage() {
		if(!garageOpen||closing)return; closing=true;
		if(!await post('garageClose',{})&&garageOpen)$('garage-feedback').textContent='No se pudo cerrar. Pulsa Esc para reintentar.';
		closing=false;
	}
	$('garage-models').addEventListener('click',e=>{const b=e.target.closest('[data-model]');if(b)browseModel(b.dataset.model);});
	$('garage-close').addEventListener('click',closeGarage);
	$('garage-equip')?.addEventListener('click',equipModel);
	$('garage-previous')?.addEventListener('click',()=>browseAdjacent(-1));
	$('garage-next')?.addEventListener('click',()=>browseAdjacent(1));
	function orbit(direction) {
		if (!garageOpen || !previewModel) return;
		if (previewStatus==='ready') post('garageRotate',{direction});
		else if (previewStatus==='unavailable') window.derbyTurntable?.rotate(direction);
	}
	$('garage-orbit-left')?.addEventListener('click',()=>orbit(-1));
	$('garage-orbit-right')?.addEventListener('click',()=>orbit(1));
	document.addEventListener('keydown',e=>{
		if(!garageOpen)return;
		// Keep NUI focus through this press: Windows still reports a held Escape to the game after WM_KEYDOWN.
		if(e.key==='Escape'){e.preventDefault();if(!e.repeat)garageEscapeDown=true;return;}
		if ((e.key==='Enter'||e.key===' ')&&e.repeat) {e.preventDefault();return;}
		if (!e.ctrlKey&&!e.altKey&&!e.metaKey&&/^[qe]$/i.test(e.key)) {
			e.preventDefault();
			if (!e.repeat) orbit(e.key.toLowerCase()==='q'?-1:1);
			return;
		}
		if (e.key==='ArrowLeft'||e.key==='ArrowRight') {
			e.preventDefault();
			if (!e.repeat) browseAdjacent(e.key==='ArrowLeft'?-1:1);
			return;
		}
		if (e.key==='Tab') {
			const all=Array.from($('garage').querySelectorAll('button:not(:disabled)'));
			if (!all.length) return;
			const first=all[0],last=all[all.length-1],focused=document.activeElement;
			if (e.shiftKey&&(focused===first||!all.includes(focused))) {e.preventDefault();last.focus();}
			else if (!e.shiftKey&&(focused===last||!all.includes(focused))) {e.preventDefault();first.focus();}
		} else if (e.key==='ArrowDown'||e.key==='ArrowUp') {
			e.preventDefault();
			if (!e.repeat) browseAdjacent(e.key==='ArrowDown'?1:-1);
		}
	});
	document.addEventListener('keyup',e=>{
		if(e.key!=='Escape')return;
		const closingPress=garageEscapeDown;
		garageEscapeDown=false;
		if(!garageOpen||!closingPress)return;
		e.preventDefault();
		closeGarage();
	});
	window.addEventListener('blur',()=>{garageEscapeDown=false;});
	function tickPower(){
		const el=$('power');
		const valid=!!(power?.enabled && state?.phase==='running' && same(power.matchId,state.matchId) && isPlaying() && !garageOpen);
		show(el,valid);if(!valid)return;
		const age=performance.now()-power.at;
		const armed=Math.max(0,power.armedMs-age),cool=Math.max(0,power.cooldownMs-age);
		const phase=armed>0?'armed':cool>0?'cooling':'ready';
		if(el.dataset.phase!==phase) el.dataset.phase=phase;
		setText($('power-label'),armed>0?'Cargado · '+Math.ceil(armed/1000)+' s':cool>0?'Recarga · '+Math.ceil(cool/1000)+' s':'Listo · activar');
		setText($('power-key'),power.key||'/ddpower');
	}

	function resetTransient() {
		for (const timer of [bigTimer, subTimer, toastTimer, hurtTimer]) clearTimeout(timer);
		countdownValue = null;
		for (const id of ['big', 'sub', 'warn', 'hit-toast', 'myhp', 'winner']) show($(id), false);
		$('myhp').classList.remove('hurt');
	}

	function hpColor(hp) {
		if (hp > 60) return '#3ee0a1';
		if (hp > 30) return '#ffc247';
		return '#ff5a3c';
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
		if (!state || !localView() || (!raceView() && !hasRound()) || (state.phase==='lobby' && state.countdownArenaId && myQueue() && !same(myQueue().arenaId,state.countdownArenaId))) return show($('bar'),false);
		show($('bar'), true);
		let text = PHASE_TEXT[state.phase] || state.phase;
		if(state.phase==='lobby' && state.countdownArenaId){const a=state.arenas.find(a=>same(a.id,state.countdownArenaId));if(a)text=a.name+' · '+text;}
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
		setText(el, timed ? mmss(left) : '');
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
	setInterval(() => { tickClock();tickPower(); }, 250);

	function renderLobby() {
		const q=state?.queue||[], self=q.find(mine), a=(state?.arenas||[]).find(x=>same(x.id,self?.arenaId));
		const eliminated=hasRound()&&(personal==='eliminated'||!!outMe());
		const anchor=near();
		const atEntry=anchor?.kind==='arena', visible=!!state&&!garageOpen&&!isPlaying()&&(!!self||eliminated||atEntry&&anchor.inside);
		show($('lobby'),visible);if(!visible)return;
		const entry=a||(state.arenas||[]).find(x=>same(x.id,anchor?.id));
		const mineArena=entry?.id??self?.arenaId??anchor?.id;
		const names=q.filter(x=>same(x.arenaId,mineArena));
		const count=number(entry?.queued,names.length), needed=Math.max(0,number(state.minPlayers)-count);
		$('lobby-title').textContent=eliminated?'ELIMINADO':self?'EN COLA':'ACCESO A LA ARENA';
		$('lobby-status').textContent=eliminated?(outMe()?.reason||'Fuera de la ronda.'):(entry?.name||anchor?.label||'Arena');
		$('lobby-count').textContent=count+' en cola'+(self&&needed>0?' · Faltan '+needed:'');
		$('lobby-list').innerHTML=names.slice(0,4).map(p=>'<li class="'+(mine(p)?'me':'')+'"><span>'+esc(p.name)+(mine(p)?' (tú)':'')+'</span></li>').join('');
		show($('lobby-more'),names.length>4); $('lobby-more').textContent='+'+(names.length-4)+' en cola';
		$('lobby-hint').textContent=self?'Sal de la zona para retirarte.':eliminated?'Puedes esperar en el lobby.':'Solo esta zona te inscribe.';
	}
	function renderRoster() {
		const visible = hasRound() && !garageOpen && (isPlaying() || !!outMe());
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
				<div class="alive-row"><span>${esc(p.name)}${mine(p) ? ' (tú)' : ''}${number(p.armedMs)>0?' · ARIETE':''}</span><span class="k">${kills ? kills + ' elim. · ' : ''}${pct}%</span></div>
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
		const w = state && raceView() && !garageOpen && state.phase === 'ended' && state.winner;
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
			resetTransient();resetZoneView(); power=null;tickPower(); if(garageOpen)renderGarage({open:false});
			for (const id of ['bar', 'roster', 'lobby']) show($(id), false);
			$('feed').replaceChildren();
			return;
		}
		const nextMe = number(Number(myId));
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
		state = { ...s, arenas:list(s.arenas), alive: list(s.alive), out: list(s.out), queue: list(s.queue) };
		me = nextMe;
		clock = { left: number(s.timeLeft), at: performance.now() };
		if (!isPlaying()) show($('warn'), false);
		renderBar(); renderRoster(); renderLobby(); renderWinner();
		renderMyHp(aliveMe()?.hp);renderZones();tickPower();show($('feed'), localView());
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
			case 'garage': renderGarage(m); break;
			case 'zones': receiveZones(m.zones); break;
			case 'power':
				power={matchId:m.matchId,enabled:m.enabled===true,armedMs:number(m.armedMs),cooldownMs:number(m.cooldownMs),key:shortText(m.key||'/ddpower',16),at:performance.now()};tickPower();break;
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
