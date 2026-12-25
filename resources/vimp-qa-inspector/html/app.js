'use strict';
const $=id=>document.getElementById(id); const app=$('app');
let catalog=[],index=new Map(),current=null,filtered=[],pendingSelection=false,closedToken=-1,drag=null,delta={dx:0,dy:0,dz:0},scheduled=false,orbitBusy=false;
let offerId=null,offerBusy=false;
let suiteRows=new Map(),captureChosen=false;
// Local evidence checkpoint: not a certification and never transmitted.
const checkpointKey='vimp-qa-inspector:last-local-suite:v1',checkpointMax=1024*1024;
let checkpointText='';
function validSummary(s){return s&&Number.isInteger(s.done)&&s.done>=0&&s.done<=421&&Number.isInteger(s.total)&&s.total>=s.done&&s.total<=421}
function validRow(r){
  if(!r||typeof r.id!=='string'||!index.has(r.id)||!['PASS','FAIL','BLOCKED','INCONCLUSIVE','ABORTED'].includes(r.status))return false;
  if(r.scope==='server'){
    if(!['EXT.SRV.D04','EXT.SRV.D06'].includes(r.id)||r.visual!=='NOT_RUN'||r.visualApplicable!==false)return false;
    if(!r.lanes)return ['PASS','FAIL'].includes(r.status);
    return r.lanes.headless?.complete_server===true&&['PASS','FAIL'].includes(r.lanes.headless.status)&&r.lanes.local_fixture&&Array.isArray(r.lanes.local_fixture.metrics)&&Array.isArray(r.lanes.headless.metrics);
  }
  if(r.scope!=='combined')return !r.lanes;
  const validLane=l=>l&&['PASS','FAIL','BLOCKED','INCONCLUSIVE','ABORTED','NOT_RUN'].includes(l.status)&&Array.isArray(l.metrics)&&l.metrics.length<=80;
  return r.status!=='PASS'&&r.visual==='NOT_RUN'&&validLane(r.lanes?.local_fixture)&&validLane(r.lanes?.headless);
}
function suiteCheckpoint(summary){
  const report={schema:1,summary,results:[...suiteRows.values()],complete:summary.done===suiteRows.size&&summary.done===summary.total};
  const serialized=JSON.stringify(report);$('suiteExport').value=JSON.stringify(report,null,2);
  if(serialized.length>checkpointMax)return;
  if(serialized===checkpointText)return;
  try{localStorage.setItem(checkpointKey,serialized);checkpointText=serialized}catch(_){/* local export still available */}
}
function restoreCheckpoint(){
  try{const raw=localStorage.getItem(checkpointKey);if(!raw||raw.length>checkpointMax)return;
    const r=JSON.parse(raw);if(r.schema!==1||!validSummary(r.summary)||!Array.isArray(r.results)||r.results.length>421||r.results.some(x=>!validRow(x)))return;
    // Display previous evidence, NOT a live run. Never resume without an explicit consent/start.
    const unique=new Set(r.results.map(x=>x.id));if(unique.size!==r.results.length||r.results.length>r.summary.done)return;
    checkpointText=raw;$('suiteExport').value=JSON.stringify({...r,recovered:true},null,2);
    if(r.summary.nextId&&index.has(r.summary.nextId))text('suiteStatus','Checkpoint anterior: siguiente '+r.summary.nextId+'. Si se reinició el recurso, seleccione ese caso y el alcance Desde este caso; conserve este JSON.');
  }catch(_){/* unavailable or malformed checkpoint */}
}
let guides=new Map(),guideSession=null,guideObservations=new Map(),coverage=new Map(),guidedRuntime=null;
const statuses={NOT_RUN:'NO EJECUTADO',RUNNING:'EN EJECUCIÓN',PASS:'PASS · RUNNER',FAIL:'FAIL · RUNNER',BLOCKED:'BLOQUEADO',INCONCLUSIVE:'NO CONCLUYENTE',ABORTED:'CANCELADO'};
function text(id,value){$(id).textContent=value==null?'':String(value)}
function truncate(value,max){return typeof value==='string'?value.slice(0,max):''}
async function post(name,body={}){
  if(typeof GetParentResourceName!=='function')return {ok:false,reason:'NUI bridge unavailable'};
  const controller=new AbortController();const t=setTimeout(()=>controller.abort(),1800);
  try{const r=await fetch(`https://${GetParentResourceName()}/${name}`,{method:'POST',headers:{'Content-Type':'application/json; charset=UTF-8'},body:JSON.stringify(body),signal:controller.signal});if(!r.ok)return {ok:false,reason:'NUI request failed'};return await r.json()}
  catch(e){return {ok:false,reason:'NUI request interrupted'}}finally{clearTimeout(t)}
}
function send(name,data={}){if(!current)return Promise.resolve({ok:false});return post(name,{token:current.token,rev:current.rev,...data})}
function modeLabels(id){const modes=coverage.get(id)||[];const labels=modes.map(m=>({local:'LOCAL',headless:'BOT',lab:'LAB',guided:'GUIADA'}[m.mode]||m.mode)+(m.partial?' PARCIAL':''));if(guides.has(id)&&!modes.some(x=>x.mode==='guided'))labels.push('GUIADA');return labels}
function renderCoverage(){const ids=catalog.map(c=>c.id);const auto=ids.filter(id=>(coverage.get(id)||[]).some(m=>m.mode==='local'||m.mode==='headless'||m.mode==='lab')).length;const guided=ids.filter(id=>guides.has(id)).length;text('coverageCount',auto+' con ejecución parcial · '+guided+' guías');}
function buildList(scroll=false){
  const q=$('search').value.trim().toLocaleLowerCase(),g=$('group').value,m=$('executionFilter').value||'';
  filtered=catalog.filter(c=>(!g||c.group===g)&&(!m||(coverage.get(c.id)||[]).some(x=>x.mode===m)||(m==='guided'&&guides.has(c.id)))&&(!q||[c.id,c.title,c.group].join(' ').toLocaleLowerCase().includes(q)));
  const list=$('list'),prev=list.scrollTop;list.replaceChildren();
  const frag=document.createDocumentFragment();
  for(const c of filtered){const b=document.createElement('button');b.type='button';b.className='case'+(current?.caseId===c.id?' active':'');b.dataset.id=c.id;b.setAttribute('aria-current',current?.caseId===c.id?'true':'false');const id=document.createElement('span');id.className='case-id';id.textContent=c.id;const title=document.createElement('span');title.className='case-title';title.textContent=c.title;b.append(id,title);const labels=modeLabels(c.id);if(labels.length){const badge=document.createElement('span');badge.className='adapter-badge';badge.textContent=labels.join(' · ');b.append(badge)}b.addEventListener('click',()=>select(c.id));frag.append(b)}
  list.append(frag);text('count',`${filtered.length} de ${catalog.length} casos`);text('catalogTotal',`${catalog.length} DEFINIDOS`);
  if(scroll){const a=list.querySelector('.active');if(a)a.scrollIntoView({block:'nearest'})}else list.scrollTop=prev;
  navState();
}
function navState(){const at=filtered.findIndex(c=>c.id===current?.caseId);$('previous').disabled=!current||current.suite?.running||pendingSelection||!filtered.length||at===0;$('next').disabled=!current||current.suite?.running||pendingSelection||!filtered.length||at===filtered.length-1;}
function setSelected(){
  const list=$('list');for(const b of list.children){const on=b.dataset.id===current?.caseId;b.classList.toggle('active',on);b.setAttribute('aria-current',on?'true':'false')}
  list.querySelector('.active')?.scrollIntoView({block:'nearest'});navState();
}
async function select(id){
  if(!current||current.suite?.running||!index.has(id)||pendingSelection||id===current.caseId)return;
  pendingSelection=true;navState();const session=current.token;
  const r=await send('qaSelect',{id});
  if(current?.token===session&&!r.ok)text('caseMessage',truncate(r.reason,160)||'No se pudo cambiar el caso.');
  pendingSelection=false;navState();
}
function step(dir){if(!current||!filtered.length)return;let i=filtered.findIndex(x=>x.id===current.caseId);if(i<0)i=dir>0?-1:filtered.length;const n=filtered[i+dir];if(n)select(n.id)}
function renderState(s){
  document.querySelector('.private').textContent=s.publicObserver===true?'AUTHORIZED OBSERVER':'PRIVATE QA';
  const c=index.get(s.caseId),state=statuses[s.status]||'SIN RESULTADO';text('caseNumber',`CASE ${String(s.index||0).padStart(3,'0')} / ${s.total||catalog.length}`);text('caseId',s.caseId);text('caseTitle',c?.title||s.caseId);text('caseGroup',c?.group||'');text('notes',c?.notes||'Sin criterio disponible.');$('adapterModes').replaceChildren();for(const label of modeLabels(s.caseId)){const span=document.createElement('span');span.className='adapter-mode';span.textContent=label;$('adapterModes').append(span)}
  const availableModes=coverage.get(s.caseId)||[];const hints=[];
  if(availableModes.some(x=>x.mode==='local'))hints.push('Scene local: selección automática.');
  if(availableModes.some(x=>x.mode==='headless'))hints.push(s.hostAvailable?'Host privado disponible: resultado separado; no certifica visual.':'Bots: python qa_host_runner.py plan '+s.caseId);
  if(availableModes.some(x=>x.runner==='qa_state_adapter sample'))hints.push('Lab: qa_state_adapter sample '+s.caseId+' <NET> (owner/observer autorizados).');
  if(availableModes.some(x=>x.runner==='inspector private fixture'))hints.push('Escena de vehículo: solo QA local-visual privado.');
  text('adapterHelp',hints.join(' '));
  const phases={PREPARING:'PREPARANDO',LOADING_MODEL:'CARGANDO MODELO',CREATING_ACTOR:'CREANDO PED',WAITING_RENDER:'ESPERANDO VISIBILIDAD',PLAYBACK:'REPRODUCCIENDO · LOCAL',BLOCKED:'BLOQUEADO',UNIMPLEMENTED:'SIN ADAPTADOR'}; text('runStatus',phases[s.fixtureStage]||state);$('runStatus').className='status '+(s.status==='PASS'?'pass':s.status==='FAIL'?'fail':s.status==='RUNNING'?'running':'not-run');
  text('runSymbol',s.status==='PASS'?'✓':s.status==='FAIL'?'×':s.status==='RUNNING'?'…':'—');text('caseMessage',s.message||'Sin estado del runner.');text('runId',s.runId?`RUN ${s.runId}`:'');
  $('metrics').replaceChildren();if(Array.isArray(s.metrics)&&s.metrics.length){for(const m of s.metrics.slice(0,8)){const row=document.createElement('div');row.className='metric';const label=document.createElement('span');label.textContent=truncate(m.label,48);const v=document.createElement('b');v.textContent=`${m.value??''} ${truncate(m.unit,12)}`;row.append(label,v);$('metrics').append(row)}}else{const p=document.createElement('p');p.textContent='Sin mediciones: no se ha recibido evidencia del runner.';$('metrics').append(p)}
  text('modeChip',(s.targetMode==='case'||s.targetMode==='bound')?'ACTOR DEL CASO':s.targetMode==='fixture'?'PED QA LOCAL':s.targetMode==='preview'?'PREVIEW LOCAL':'ESPERANDO ACTOR');text('camLabel',s.camera==='tracking'?'CAMERA / TRACKING':s.camera==='starting'?'CAMERA / STARTING':'CAMERA / UNAVAILABLE');text('cameraHint',s.camera==='tracking'?'Vista real del juego':'Sin cámara confirmada');text('targetLabel',(s.targetMode==='case'||s.targetMode==='bound')?'ACTOR DE PRUEBA ASIGNADO':s.targetMode==='fixture'?'PED DE PRUEBA LOCAL · SIN SYNC':s.targetMode==='preview'?'PED LOCAL · NO CERTIFICA EL CASO':'ESPERANDO ACTOR DEL CASO');
  text('zoom',typeof s.zoom==='number'?`${s.zoom.toFixed(2)} m`:'—');text('progressText',`${s.index||0} / ${s.total||catalog.length} · ${s.caseId}`);$('progress').style.width=`${Math.min(100,Math.max(0,100*(s.index||0)/(s.total||1)))}%`;
  $('run').disabled=s.canRun!==true||s.status==='RUNNING';$('replay').disabled=s.canReplay!==true;$('replay').classList.toggle('hidden',s.canReplay!==true);
  const hasGuide=guides.has(s.caseId);$('guide').disabled=!hasGuide;$('guide').classList.toggle('hidden',!hasGuide);
  const running=s.suite?.running===true;
  $('suiteControls').classList.toggle('hidden',s.suiteAllowed!==true);
  const hostRunning=s.host?.status==='RUNNING';
  $('hostControls').classList.toggle('hidden',s.hostAvailable!==true);
  $('hostStart').disabled=running||hostRunning||s.hostAvailable!==true;$('hostCancel').disabled=running||!hostRunning;
  const hs=['RUNNING','PASS','FAIL','BLOCKED','INCONCLUSIVE','ABORTED'].includes(s.host?.status)?s.host.status:'NO EJECUTADO';
  text('hostStatus',hs+(s.host?.completeServer===true?' · Caso completo de servidor · Visual no aplica':' · Headless únicamente · Visual NOT_RUN')+(s.host?.nonce?' · '+truncate(s.host.nonce,32):''));
  for(const opt of $('suiteScope').querySelectorAll('.host-scope')){opt.disabled=s.hostSupported!==true;opt.hidden=s.hostSupported!==true;}
  if(s.hostSupported!==true&&$('suiteScope').value.startsWith('headless'))$('suiteScope').value='all';
  $('suiteStart').disabled=running||hostRunning;$('suiteScope').disabled=running||hostRunning;$('suiteStop').disabled=!running;
  $('suiteCaptureConsent').disabled=running||hostRunning||$('suiteScope').value.startsWith('headless');
  if(running||$('suiteScope').value.startsWith('headless')){$('suiteCaptureConsent').checked=false;captureChosen=false;}
  const resumable=s.resumeSuite?.nextId||(!running&&s.suite?.phase==='STOPPED'&&s.suite?.nextId);
  $('suiteResume').classList.toggle('hidden',!resumable||running);$('suiteResume').disabled=running||hostRunning||!resumable;
  if(s.suite?.combined){const h=s.suite.headlessCounts||{},l=s.suite.localCounts||{};text('suiteStatus',`${s.suite.done}/${s.suite.total} · LOCAL PASS ${l.PASS||0} / FAIL ${l.FAIL||0} / bloqueados ${l.BLOCKED||0} / no concluyentes ${l.INCONCLUSIVE||0} · HEADLESS PASS ${h.PASS||0} / FAIL ${h.FAIL||0} / bloqueados ${h.BLOCKED||0} / sin receta ${h.NOT_RUN||0} · servidor completo PASS ${s.suite.counts?.PASS||0} · Visual remoto NOT_RUN${s.suite.nextId?' · siguiente '+s.suite.nextId:''}`)}
  else if(s.suite?.headless){const z=s.suite.headlessCounts||{};text('suiteStatus',`${s.suite.done}/${s.suite.total} · HEADLESS PASS ${z.PASS||0} · FAIL ${z.FAIL||0} · bloqueados ${z.BLOCKED||0} · no concluyentes ${z.INCONCLUSIVE||0} · Visual NOT_RUN${s.suite.nextId?' · siguiente '+s.suite.nextId:''}`)}else if(s.suite){const z=s.suite.counts||{};text('suiteStatus',`${s.suite.done}/${s.suite.total} · bloqueados ${z.BLOCKED||0} · no concluyentes ${z.INCONCLUSIVE||0} · fallos ${z.FAIL||0}${s.suite.nextId?' · siguiente '+s.suite.nextId:''}`)}
  if(!running&&resumable)text('suiteStatus','Pausada · reanudar desde '+resumable+' con autorización vigente.');
  if(running||hostRunning){$('run').disabled=true;$('replay').disabled=true;$('guide').disabled=true;$('preview').disabled=true}else $('preview').disabled=false;
  navState();
  text('runHelp',s.canRun?'El runner de QA validará roles y requisitos.':s.canReplay?'La escena local se prepara al seleccionar; no certifica sincronización.':hasGuide?'Consulta los pasos de prueba y los requisitos. La ejecución de red requiere un laboratorio.':'No hay runner autorizado para este caso.');$('resetCam').disabled=s.camera==='unavailable';
}
window.addEventListener('message',e=>{
  const d=e.data;if(!d||typeof d!=='object')return;
  if((d.type==='qa:suite-result'||d.type==='qa:suite-snapshot')&&current?.token===d.token&&current.suiteAllowed===true&&validSummary(d.summary)){
    if(d.type==='qa:suite-snapshot'){
      if(!Array.isArray(d.results)||d.results.length!==d.summary.done||d.results.some(r=>!validRow(r))||new Set(d.results.map(r=>r.id)).size!==d.results.length)return;
      suiteRows=new Map(d.results.map(r=>[r.id,r]));
    }else{if(d.summary.done===0)suiteRows.clear();if(validRow(d.result))suiteRows.set(d.result.id,d.result)}
    suiteCheckpoint(d.summary);return;
  }
  if(d.type==='qa:offer'&&Number.isInteger(d.id)&&d.id>0&&!current){offerId=d.id;offerBusy=false;$('qaOffer').classList.remove('hidden');$('qaOffer').setAttribute('aria-hidden','false');return}
  if(d.type==='qa:offer-close'&&d.id===offerId){offerId=null;offerBusy=false;$('qaOffer').classList.add('hidden');$('qaOffer').setAttribute('aria-hidden','true');return}
  if(d.type==='qa:guide-suspend'&&current?.token===d.token&&current?.rev===d.rev){app.classList.add('hidden');app.setAttribute('aria-hidden','true');return}
  if(d.type==='qa:guide-resume'&&current?.token===d.token&&current?.rev===d.rev){app.classList.remove('hidden');app.setAttribute('aria-hidden','false');return}
  if(d.type==='qa:close'&&Number.isInteger(d.token)){closedToken=Math.max(closedToken,d.token);if(current&&d.token===current.token){closeGuide();current=null;pendingSelection=false;drag=null;delta={dx:0,dy:0,dz:0};app.classList.add('hidden');app.setAttribute('aria-hidden','true')}return}
  if(d.type!=='qa:state'||!Number.isInteger(d.token)||!Number.isInteger(d.rev)||typeof d.caseId!=='string'||d.token<=closedToken)return;
  if(current&&(d.token<current.token||(d.token===current.token&&d.rev<current.rev)))return;
  const first=!current||current.token!==d.token, changed=first||current.rev!==d.rev;
  current=d;
  if(first){guideObservations.clear();$('suiteCaptureConsent').checked=false;captureChosen=false;}if(changed){closeGuide();drag=null;delta={dx:0,dy:0,dz:0};$('viewport').classList.remove('dragging')}
  app.classList.remove('hidden');app.setAttribute('aria-hidden','false');renderState(d);if(first){$('search').value='';$('group').value='';$('executionFilter').value='';buildList(true);$('viewport').focus({preventScroll:true})}else if(changed)setSelected();
});
async function replyOffer(accept){if(!offerId||offerBusy)return;offerBusy=true;const id=offerId;await post('qaOffer',{id,accept});if(offerId===id)offerBusy=false}
$('offerAccept').addEventListener('click',()=>replyOffer(true));$('offerDecline').addEventListener('click',()=>replyOffer(false));
$('search').addEventListener('input',()=>buildList());$('group').addEventListener('change',()=>buildList());$('executionFilter').addEventListener('change',()=>buildList());$('previous').addEventListener('click',()=>step(-1));$('next').addEventListener('click',()=>step(1));$('close').addEventListener('click',()=>send('qaClose'));$('resetCam').addEventListener('click',()=>send('qaReset'));$('preview').addEventListener('click',()=>send('qaPreview'));$('run').addEventListener('click',()=>{if(current?.canRun)send('qaRun')});$('replay').addEventListener('click',()=>{if(current?.canReplay)send('qaReplay')});
window.addEventListener('keydown',e=>{if(!current)return;if(e.key==='Escape'){e.preventDefault();e.stopPropagation();if(!$('guidePanel').classList.contains('hidden'))closeGuide();else send('qaClose');return}if(['INPUT','SELECT','TEXTAREA'].includes(e.target?.tagName))return;if(e.key==='ArrowLeft'||e.key==='ArrowRight'){e.preventDefault();e.stopPropagation();if(!e.repeat)step(e.key==='ArrowLeft'?-1:1)}});
$('hostStart').addEventListener('click',async()=>{if(current?.hostAvailable&&!current.suite?.running){const r=await send('qaHostStart');if(!r.ok)text('hostStatus',truncate(r.reason,160));}});
$('hostCancel').addEventListener('click',async()=>{if(current?.host?.status==='RUNNING'){const r=await send('qaHostCancel');if(!r.ok)text('hostStatus',truncate(r.reason,160));}});
$('suiteCaptureConsent').addEventListener('change',e=>{captureChosen=e.isTrusted&&$('suiteCaptureConsent').checked===true;});
$('suiteStart').addEventListener('click',async()=>{if(current?.suiteAllowed&&!current.suite?.running){const captureConsent=!$('suiteScope').value.startsWith('headless')&&captureChosen&&$('suiteCaptureConsent').checked===true;captureChosen=false;$('suiteCaptureConsent').checked=false;const r=await send('qaSuiteStart',{scope:$('suiteScope').value,captureConsent});if(!r.ok)text('suiteStatus',truncate(r.reason,160));}});
$('suiteResume').addEventListener('click',async()=>{if(current?.suiteAllowed&&!current.suite?.running){const captureConsent=captureChosen&&$('suiteCaptureConsent').checked===true;captureChosen=false;$('suiteCaptureConsent').checked=false;const r=await send('qaSuiteResume',{captureConsent});if(!r.ok)text('suiteStatus',truncate(r.reason,160));}});
$('suiteScope').addEventListener('change',()=>{if(current)renderState(current)});
$('suiteStop').addEventListener('click',async()=>{if(current?.suite?.running){const r=await send('qaSuiteStop');if(!r.ok)text('suiteStatus',truncate(r.reason,160));}});
function guideLive(){return guideSession&&current&&guideSession.token===current.token&&guideSession.rev===current.rev}
function rememberGuide(){const r=guidedRuntime?.snapshot();if(r){guideObservations.set(r.id,r);$('guideExport').value=JSON.stringify([...guideObservations.values()],null,2)}return r}
function closeGuide(){if(guideSession&&guideSession.started&&guidedRuntime){const r=guidedRuntime.snapshot();if(r&&!['CANCELLED','BLOCKED','REVIEW_PENDING'].includes(r.phase)){guidedRuntime.cancel(r.id,r.session,'Guide closed or case changed');rememberGuide()}}guideSession=null;$('guidePanel').classList.add('hidden');$('guidePanel').setAttribute('aria-hidden','true')}
function arrayOf(v){return Array.isArray(v)?v.filter(x=>typeof x==='string').slice(0,20):typeof v==='string'?[v]:[]}
function groupGuide(label,items){if(!items.length)return;const h=document.createElement('h3');h.textContent=label;$('guideContent').append(h);const list=document.createElement('ol');for(const x of items){const li=document.createElement('li');li.textContent=x;list.append(li)}$('guideContent').append(list)}
function guideVisibility(id,on){$(id).classList.toggle('hidden',!on)}
function renderGuide(){if(!guideSession)return;const g=guideSession.guide;
  text('guideTitle',g.id+' · '+(index.get(g.id)?.title||g.id));text('guideMode',current?.publicObserver?'Staging público: consulta el procedimiento; la ejecución es exclusiva del laboratorio privado.':'Prueba guiada en laboratorio. No ejecuta acciones automáticamente ni certifica sincronización.');
  $('guideContent').replaceChildren();groupGuide('Precondiciones',arrayOf(g.preconditions));groupGuide('Pasos',arrayOf(g.steps));groupGuide('Resultado esperado',arrayOf(g.expected));groupGuide('Evidencia solicitada',arrayOf(g.evidence));
  const r=guideSession.started?guidedRuntime.snapshot():null,phase=r?.phase||'NEW';
  for(const id of ['guideStart','guideControl','guideContinue','guideBlocked','guideEvidence','guideFinish','guideObserved','guideIssue','guideInconclusive','guideNote','guideNoteLabel'])guideVisibility(id,false);
  $('guideExport').value=JSON.stringify([...guideObservations.values()],null,2);
  let instruction='Vista previa: no hay resultado. Comienza solo si has autorizado a los participantes y el entorno es privado.';
  if(phase==='NEW')guideVisibility('guideStart',current?.publicObserver!==true&&!!guidedRuntime);
  if(phase==='PREFLIGHT'){
    instruction='Confirma requisito '+(r.preconditionIndex+1)+'/'+g.preconditions.length+': '+g.preconditions[r.preconditionIndex];guideVisibility('guideContinue',true);text('guideContinue','CONFIRMAR REQUISITO');guideVisibility('guideBlocked',true);guideVisibility('guideNote',true);guideVisibility('guideNoteLabel',true);
  }
  if(phase==='STEPS'){
    instruction='Realiza paso '+(r.stepIndex+1)+'/'+g.steps.length+': '+g.steps[r.stepIndex];guideVisibility('guideControl',true);guideVisibility('guideContinue',true);text('guideContinue','CONFIRMAR PASO REALIZADO');guideVisibility('guideBlocked',true);guideVisibility('guideNote',true);guideVisibility('guideNoteLabel',true);
  }
  if(phase==='EVIDENCE'){
    const e=g.evidence.findIndex((_,i)=>!r.references.some(x=>x.index===i));const o=g.expected.findIndex((_,i)=>!Object.prototype.hasOwnProperty.call(r.outcomes,i));
    guideVisibility('guideBlocked',true);
    if(e>=0){instruction='Referencia local real '+(e+1)+'/'+g.evidence.length+': '+g.evidence[e]+'. Si no tienes evidencia, cancela como no concluyente.';guideVisibility('guideEvidence',true);guideVisibility('guideNote',true);guideVisibility('guideNoteLabel',true);text('guideNoteLabel','Nombre del archivo de evidencia (referencia no verificada)')}
    else if(o>=0){instruction='Observación '+(o+1)+'/'+g.expected.length+': '+g.expected[o];for(const id of ['guideObserved','guideIssue','guideInconclusive','guideNote','guideNoteLabel'])guideVisibility(id,true);text('guideNoteLabel','Qué se observó realmente')}
    else{instruction='Evidencias referenciadas y observaciones registradas. Falta revisión independiente.';guideVisibility('guideFinish',true)}
  }
  if(phase==='STEPS'||phase==='PREFLIGHT')text('guideNoteLabel','Nota breve o motivo si un requisito falla');
  if(['CANCELLED','BLOCKED','REVIEW_PENDING'].includes(phase))instruction=phase+' · '+r.verdict+' · No certifica sincronización. '+(r.reason||'');
  text('guideResult',instruction);
}
function openGuide(){if(!current)return;const g=guides.get(current.caseId);if(!g)return;guideSession={guide:g,token:current.token,rev:current.rev,started:false};$('guidePanel').classList.remove('hidden');$('guidePanel').setAttribute('aria-hidden','false');renderGuide()}
function guideAction(fn){if(!guideLive()||!guideSession.started)return;try{const r=guidedRuntime.snapshot();fn(r,guideSession.guide,$('guideNote').value.trim());$('guideNote').value='';rememberGuide();renderGuide()}catch(e){text('guideResult',truncate(e.message,200))}}
$('guide').addEventListener('click',openGuide);$('guideClose').addEventListener('click',closeGuide);
$('guideControl').addEventListener('click',async()=>{if(guideLive()&&guideSession.started&&guidedRuntime.snapshot().phase==='STEPS'&&current?.publicObserver!==true){const r=await send('qaGuideControl');if(!r.ok)text('guideResult',truncate(r.reason,180)||'No se pudo ceder control.')}});
$('guideStart').addEventListener('click',()=>{if(guideLive()&&current?.publicObserver!==true&&guidedRuntime){try{guidedRuntime.start(guideSession.guide.id,true);guideSession.started=true;rememberGuide();renderGuide()}catch(e){text('guideResult',truncate(e.message,200))}}});
$('guideContinue').addEventListener('click',()=>guideAction((r,g,n)=>{if(r.phase==='PREFLIGHT')guidedRuntime.preflight(r.id,r.session,r.preconditionIndex,true);else if(r.phase==='STEPS')guidedRuntime.confirmStep(r.id,r.session,r.stepIndex,n)}));
$('guideBlocked').addEventListener('click',()=>guideAction((r,g,n)=>{if(r.phase==='PREFLIGHT')guidedRuntime.preflight(r.id,r.session,r.preconditionIndex,false,n||'Requisito no disponible');else guidedRuntime.cancel(r.id,r.session,n||'Operador canceló sin evidencia suficiente')}));
$('guideEvidence').addEventListener('click',()=>guideAction((r,g,n)=>{const i=g.evidence.findIndex((_,i)=>!r.references.some(x=>x.index===i));guidedRuntime.recordEvidence(r.id,r.session,i,n)}));
for(const [id,value] of [['guideObserved','OBSERVED_MATCH'],['guideIssue','OBSERVED_MISMATCH'],['guideInconclusive','NOT_OBSERVED']])$(id).addEventListener('click',()=>guideAction((r,g,n)=>{const i=g.expected.findIndex((_,i)=>!Object.prototype.hasOwnProperty.call(r.outcomes,i));guidedRuntime.recordOutcome(r.id,r.session,i,value,n)}));
$('guideFinish').addEventListener('click',()=>guideAction(r=>guidedRuntime.complete(r.id,r.session)));
const viewport=$('viewport');
function scheduleOrbit(){if(scheduled||orbitBusy)return;scheduled=true;requestAnimationFrame(async()=>{scheduled=false;if(!current||current.camera==='unavailable'){delta={dx:0,dy:0,dz:0};return}if(!delta.dx&&!delta.dy&&!delta.dz)return;const d=delta;delta={dx:0,dy:0,dz:0};orbitBusy=true;const token=current.token,rev=current.rev;const r=await send('qaOrbit',d);if(current?.token===token&&current?.rev===rev&&r.ok&&Number.isFinite(r.zoom))text('zoom',`${r.zoom.toFixed(2)} m`);orbitBusy=false;if(delta.dx||delta.dy||delta.dz)scheduleOrbit()})}
function queue(dx,dy,dz){if(!Number.isFinite(dx)||!Number.isFinite(dy)||!Number.isFinite(dz))return;const cap=(v,m)=>Math.max(-m,Math.min(m,v));delta.dx=cap(delta.dx+dx,150);delta.dy=cap(delta.dy+dy,150);delta.dz=cap(delta.dz+dz,180);scheduleOrbit()}
viewport.addEventListener('pointerdown',e=>{if(!current||current.camera==='unavailable'||e.button!==0||e.target.closest('button'))return;e.preventDefault();drag={id:e.pointerId,x:e.clientX,y:e.clientY};viewport.setPointerCapture(e.pointerId);viewport.classList.add('dragging')});viewport.addEventListener('pointermove',e=>{if(!drag||drag.id!==e.pointerId)return;queue(e.clientX-drag.x,e.clientY-drag.y,0);drag.x=e.clientX;drag.y=e.clientY});
function stopDrag(){drag=null;viewport.classList.remove('dragging')};for(const name of ['pointerup','pointercancel','lostpointercapture'])viewport.addEventListener(name,stopDrag);window.addEventListener('blur',stopDrag);
viewport.addEventListener('wheel',e=>{if(!current||current.camera==='unavailable')return;e.preventDefault();const unit=e.deltaMode===1?16:e.deltaMode===2?200:1;queue(0,0,e.deltaY*unit)}, {passive:false});
(async()=>{try{const r=await fetch('catalog.json');if(!r.ok)throw new Error('catalog');const a=await r.json();if(!Array.isArray(a)||!a.length||a.length>2000)throw new Error('catalog shape');catalog=a.filter(c=>typeof c.id==='string'&&typeof c.title==='string'&&typeof c.group==='string'&&typeof c.notes==='string');index=new Map(catalog.map(c=>[c.id,c]));if(index.size!==catalog.length)throw new Error('duplicate ids');for(const g of [...new Set(catalog.map(c=>c.group))].sort()){const opt=document.createElement('option');opt.value=g;opt.textContent=g;$('group').append(opt)}try{const gr=await fetch('guided-cases.json');if(gr.ok){const json=await gr.json();const arr=Array.isArray(json)?json:Object.values(json);if(typeof QAGuided==='object')guidedRuntime=QAGuided.create(arr);for(const g of arr)if(g&&typeof g.id==='string'&&index.has(g.id)&&arrayOf(g.steps).length&&arrayOf(g.expected).length)guides.set(g.id,g)}}catch(_){/* optional guide unavailable */}try{const cr=await fetch('coverage.json');if(cr.ok){const items=await cr.json();for(const [id,modes]of Object.entries(items))if(index.has(id)&&Array.isArray(modes))coverage.set(id,modes.filter(x=>x&&['local','headless','lab','guided'].includes(x.mode)))}}catch(_){/* coverage unknown */}renderCoverage();restoreCheckpoint();if(current)renderState(current);buildList();await post('qaReady')}catch(e){text('count','Error de catálogo');text('caseMessage','No fue posible cargar el catálogo. Cierra el inspector.')}})();
