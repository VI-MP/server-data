'use strict';
(() => {
  // Private test panel only. No screen/audio API, JPEG data, storage, external request or typed input collection.
  let session=null,lastClosed=-1,lastNonce=0,suspended=false,probe=null,panel=null;
  const allowed=new Set(['ready','overlay','input','capture','overhead','photo','phone','locale','role']);
  function clear(){ if(panel)panel.remove();panel=null;probe=null; }
  function matches(d){return session&&d.token===session.token&&d.rev===session.rev&&d.caseId===session.caseId;}
  async function ack(p,details){
    if(probe!==p||!matches(p)||p.sent||typeof GetParentResourceName!=='function')return;
    p.sent=true;
    try{await fetch(`https://${GetParentResourceName()}/qaMediaAck`,{method:'POST',headers:{'Content-Type':'application/json; charset=UTF-8'},body:JSON.stringify({token:p.token,rev:p.rev,caseId:p.caseId,nonce:p.nonce,...details})});}catch(_){/* Lua timeout is authoritative; no success inferred */}
  }
  function fixturePanel(title,background='rgba(17, 24, 39, 0.96)'){
    const el=document.createElement('section');el.id='qaMediaFixture';el.setAttribute('role','status');
    Object.assign(el.style,{position:'fixed',left:'40%',top:'30%',width:'248px',minHeight:'80px',padding:'12px',zIndex:'2147483000',background,color:'#fff',font:'14px sans-serif',border:'1px solid #e4be52',borderRadius:'5px',boxSizing:'border-box'});
    const heading=document.createElement('strong');heading.textContent=title;el.append(heading);document.body.append(el);panel=el;return el;
  }
  function button(el,label,handler){const b=document.createElement('button');b.type='button';b.textContent=label;b.style.display='block';b.style.marginTop='10px';b.addEventListener('click',e=>{if(e.isTrusted===true)handler();});el.append(b);return b;}
  function start(d){
    clear();const p={token:d.token,rev:d.rev,caseId:d.caseId,nonce:d.nonce,kind:d.probe,sent:false};probe=p;
    if(p.kind==='ready'){
      if(document.getElementById('app')&&['interactive','complete'].includes(document.readyState))ack(p,{action:'observe',ready:true});return;
    }
    if(p.kind==='overlay'){
      const el=fixturePanel('QA · capa DOM','rgba(17, 24, 39, 0.45)');
      requestAnimationFrame(()=>{if(probe!==p)return;const style=getComputedStyle(el),r=el.getBoundingClientRect();const parts=style.backgroundColor.match(/rgba\([^,]+,[^,]+,[^,]+,\s*([0-9.]+)\)/);const alpha=parts?Number(parts[1]):NaN;
        if(Number.isFinite(alpha)&&r.width>0&&r.height>0&&style.display!=='none')ack(p,{action:'observe',alpha,visible:true,width:r.width,height:r.height});});return;
    }
    if(p.kind==='input'){
      const el=fixturePanel('QA · entrada voluntaria');const note=document.createElement('p');note.textContent='Pulsa una vez el botón. No se leen teclas, texto ni entradas del juego.';el.append(note);
      button(el,'Pulsar prueba',()=>ack(p,{action:'voluntary_button',clickCount:1}));return;
    }
    if(p.kind==='capture'||p.kind==='overhead'||p.kind==='photo'){
      const el=fixturePanel('QA · captura del juego');const note=document.createElement('p');note.textContent=p.kind==='photo'?'Dos capturas del juego, hasta 320 px, con distinto FOV. Solo metadatos; no escritorio, audio, almacenamiento ni envío.':'Solo búfer del juego, sin escritorio ni audio. Una captura de hasta 320 px; se descarta la imagen, no se guarda ni envía.';el.append(note);
      button(el,p.kind==='photo'?'Autorizar ambas capturas':'Autorizar esta captura',()=>ack(p,{action:'confirm_game_capture',accept:true}));return;
    }
    if(p.kind==='locale'||p.kind==='role'){
      const fn=window.QAInspectorChecks?.[p.kind];
      if(typeof fn==='function')Promise.resolve().then(()=>fn()).then(result=>{if(result)ack(p,{action:'observe',...result});}).catch(()=>{});
      return;
    }
    if(p.kind==='phone'){
      const el=fixturePanel('QA · teléfono sintético');const screen=document.createElement('div');const label=document.createElement('p');const page=document.createElement('p');screen.append(label,page);el.append(screen);
      Object.assign(screen.style,{width:'140px',boxSizing:'border-box',border:'1px solid #fff',padding:'4px'});label.lang='es';label.textContent='Inicio';page.textContent='Menú';
      const first=screen.getBoundingClientRect().width;label.lang='en';label.textContent='Home';screen.style.width='180px';page.textContent='Settings';const second=screen.getBoundingClientRect().width;
      const languageChanged=label.lang==='en'&&label.textContent==='Home';const layoutChanged=second>first&&first>0;page.textContent='Menu';const navigationRestored=page.textContent==='Menu';
      ack(p,{action:'observe',languageChanged,layoutChanged,navigationRestored});
    }
  }
  window.addEventListener('message',ev=>{
    const d=ev.data;if(!d||typeof d!=='object')return;
    if(d.type==='qa:state'&&Number.isInteger(d.token)&&Number.isInteger(d.rev)&&typeof d.caseId==='string'&&d.token>lastClosed){
      if(session&&(d.token<session.token||(d.token===session.token&&d.rev<session.rev)))return;
      if(!session||d.token!==session.token||d.rev!==session.rev||d.caseId!==session.caseId){clear();lastNonce=0;suspended=false}session={token:d.token,rev:d.rev,caseId:d.caseId,publicObserver:d.publicObserver===true};return;
    }
    if(d.type==='qa:close'&&Number.isInteger(d.token)){lastClosed=Math.max(lastClosed,d.token);if(session?.token===d.token){clear();session=null}return;}
    if(d.type==='qa:guide-suspend'&&session&&d.token===session.token&&d.rev===session.rev){suspended=true;clear();return;}
    if(d.type==='qa:guide-resume'&&session&&d.token===session.token&&d.rev===session.rev){suspended=false;return;}
    if(d.type==='qa:media-close'&&probe&&matches(d)&&d.nonce===probe.nonce){clear();return;}
    if(d.type!=='qa:media-probe'||!matches(d)||session.publicObserver||suspended||!Number.isInteger(d.nonce)||d.nonce<=lastNonce||!allowed.has(d.probe))return;
    lastNonce=d.nonce;start(d);
  });
})();
