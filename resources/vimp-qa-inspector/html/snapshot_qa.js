'use strict';
/* Local browser vault: only explicit game-only screenshots, no remote requests.
   The sole callback contains bounded metadata, never image bytes. */
(() => {
 const maxBytes=32*1024*1024,maxImages=421,maxImage=393216,dbName='vimp-qa-local-snapshots-v1';
 const $=id=>document.getElementById(id);
 const label=(es,en)=>document.documentElement.lang==='en'?en:es;
 let armed=null,runId=null,pending=null,dbPromise=null,confirmClear=false,review=null;
 const db=()=>dbPromise ||= new Promise((resolve,reject)=>{
   const r=indexedDB.open(dbName,2);
   r.onupgradeneeded=()=>{
     if(!r.result.objectStoreNames.contains('images'))r.result.createObjectStore('images',{keyPath:'id',autoIncrement:true});
     if(!r.result.objectStoreNames.contains('reviews'))r.result.createObjectStore('reviews',{keyPath:'id',autoIncrement:true});
   };
   r.onsuccess=()=>{r.result.onversionchange=()=>r.result.close();resolve(r.result)};r.onerror=()=>reject(r.error);r.onblocked=()=>reject(Error('storage blocked'));
 });
 const validId=s=>typeof s==='string'&&s.length<=80&&/^[A-Za-z0-9._-]+$/.test(s);
 const validMessage=d=>d&&Number.isInteger(d.token)&&Number.isInteger(d.rev)&&Number.isInteger(d.nonce)&&d.nonce>0&&validId(d.caseId);
 const same=(a,b)=>a&&b&&a.token===b.token&&a.rev===b.rev&&a.nonce===b.nonce&&a.caseId===b.caseId;
 const authorized=p=>runId!==null&&armed===p.token&&current?.token===p.token&&current.rev===p.rev&&current.caseId===p.caseId&&current.suite?.running===true&&current.suiteAllowed===true&&current.publicObserver!==true;
 async function ack(p,action,extra={}){
   if(typeof GetParentResourceName!=='function')return;
   // Metadata only, same-resource callback, never a server event.
   try{await fetch(`https://${GetParentResourceName()}/qaSnapshotAck`,{method:'POST',headers:{'Content-Type':'application/json; charset=UTF-8'},body:JSON.stringify({token:p.token,rev:p.rev,caseId:p.caseId,nonce:p.nonce,action,...extra})})}catch(_){}
 }
 function cancel(){
   const p=pending;pending=null;
   if(p?.tx)try{p.tx.abort()}catch(_){}
 }
 function sizeCheck(store,done,fail){
   let count=0,total=0;
   const req=store.openCursor();
   req.onerror=()=>fail(req.error);
   req.onsuccess=()=>{const cur=req.result;if(!cur){done(count,total);return}
     const v=cur.value;if(!(v.blob instanceof Blob)||v.blob.size!==v.bytes||v.bytes<=0||v.bytes>maxImage||!validId(v.caseId)){fail(Error('invalid vault record'));return}
     count++;total+=v.bytes;if(count>maxImages||total>maxBytes){fail(Error('vault cap exceeded'));return}cur.continue();
   };
 }
 async function reserve(){
   const d=await db();return new Promise((resolve,reject)=>{
     const t=d.transaction('images','readonly');sizeCheck(t.objectStore('images'),(n,b)=>resolve(n<maxImages&&b<maxBytes),reject);t.onerror=()=>reject(t.error);
   });
 }
 async function store(p,blob,width,height,sha256){
   const d=await db();if(pending!==p||!authorized(p))throw Error('scope');
   return new Promise((resolve,reject)=>{
     const t=d.transaction('images','readwrite');p.tx=t;const s=t.objectStore('images');let id;
     const fail=()=>{try{t.abort()}catch(_){};reject(Error('vault full or invalid'))};
     sizeCheck(s,(n,b)=>{
       if(pending!==p||!authorized(p)||n>=maxImages||b+blob.size>maxBytes){fail();return}
       const req=s.add({caseId:p.caseId,runId:p.runId,revision:p.rev,attempt:p.nonce,sha256,blob,bytes:blob.size,width,height,created:Date.now()});req.onsuccess=()=>{id=req.result};req.onerror=fail;
     },fail);
     t.oncomplete=()=>resolve(id);t.onerror=()=>reject(t.error);t.onabort=()=>reject(Error('cancelled'));
   });
 }
 async function accept(d,p){
   if(p.received)return;p.received=true;
   try {
     const prefix='data:image/jpeg;base64,';
     if(typeof d.jpeg!=='string'||d.jpeg.length>524288||!d.jpeg.startsWith(prefix)||!Number.isInteger(d.width)||d.width<1||d.width>320||
        !Number.isInteger(d.height)||d.height<1||d.height>3840||!Number.isInteger(d.encodedBytes))throw Error('JPEG shape');
     const encoded=d.jpeg.slice(prefix.length);if(encoded.length!==d.encodedBytes||encoded.length%4||!/^[A-Za-z0-9+/]+={0,2}$/.test(encoded))throw Error('base64 shape');
     const raw=atob(encoded);if(raw.length<4||raw.length>maxImage||raw.charCodeAt(0)!==255||raw.charCodeAt(1)!==216||raw.charCodeAt(raw.length-2)!==255||raw.charCodeAt(raw.length-1)!==217)throw Error('JPEG markers');
     const bytes=Uint8Array.from(raw,c=>c.charCodeAt(0)),blob=new Blob([bytes],{type:'image/jpeg'});
     const bitmap=await createImageBitmap(blob);const dimensions=bitmap.width===d.width&&bitmap.height===d.height;bitmap.close();if(!dimensions)throw Error('JPEG dimensions');
     if(pending!==p||!authorized(p))throw Error('scope');
     const sha256=Array.from(new Uint8Array(await crypto.subtle.digest('SHA-256',bytes)),v=>v.toString(16).padStart(2,'0')).join('');
     const ref=await store(p,blob,d.width,d.height,sha256);
     if(pending===p&&authorized(p)&&Number.isInteger(ref)&&ref>0&&ref<=0x7fffffff)await ack(p,'stored',{ref,width:d.width,height:d.height,bytes:blob.size,runId:p.runId,sha256});
   }catch(_){if(pending===p&&authorized(p))await ack(p,'blocked')}
   finally{if(pending===p)pending=null;refresh()}
 }
 window.addEventListener('message',async e=>{
   const d=e.data;if(!d||typeof d!=='object')return;
   if(d.type==='qa:close'){
     // app.js owns the current token; do not let a delayed close disable a newer run.
     if(current&&d.token!==current.token)return;
     cancel();armed=null;runId=null;review?.stateChanged();return;
   }
   if(d.type==='qa:state'){
     // Ignore stale/malformed state rejected by app.js, including old token/revision.
     if(current!==d)return;
     if(!d.suite?.running||d.token!==armed||d.publicObserver===true||d.suiteAllowed!==true){
       cancel();if(!d.suite?.running||d.publicObserver===true||d.suiteAllowed!==true){armed=null;runId=null}
     }else if(pending&&!authorized(pending))cancel();
     review?.stateChanged();return;
   }
   if(d.type==='qa:snapshot-cancel'&&same(pending,d)){cancel();return}
   if(d.type==='qa:snapshot-prepare'&&validMessage(d)){
     if(!authorized(d)||pending){await ack(d,'blocked');return}
     const p={token:d.token,rev:d.rev,nonce:d.nonce,caseId:d.caseId,runId};pending=p;
     try{if(await reserve()&&pending===p&&authorized(p)){await ack(p,'ready');return}}catch(_){}
     if(pending===p){await ack(p,'blocked');pending=null}return;
   }
   if(d.type==='qa:snapshot-data'&&validMessage(d)&&same(pending,d)&&authorized(pending))await accept(d,pending);
 });
 async function records(){
   const d=await db();return new Promise((resolve,reject)=>{
      const r=d.transaction('images','readonly').objectStore('images').getAll();r.onsuccess=()=>resolve(r.result);r.onerror=()=>reject(r.error);
   });
 }
 async function refresh(){
   const el=$('snapshotList'),info=$('snapshotInfo');if(!el||!info)return;
   try{
     const rs=await records(),prior=el.value;el.replaceChildren();
     for(const r of rs){const opt=document.createElement('option');opt.value=String(r.id);opt.textContent=`#${r.id} · ${r.caseId} · ${r.width}×${r.height}`;el.append(opt)}
     if([...el.options].some(o=>o.value===prior))el.value=prior;
     info.textContent=`${rs.length}/421 · ${(rs.reduce((n,r)=>n+r.bytes,0)/1048576).toFixed(2)}/32 MiB · ${label('evidencia local, no certifica sync','local evidence, not sync certification')}`;
     $('snapshotDownload').disabled=!rs.length;review?.refresh(rs);
   }catch(_){info.textContent=label('Almacenamiento local no disponible; las capturas quedan bloqueadas.','Local storage unavailable; screenshots are blocked.');$('snapshotDownload').disabled=true}
 }
 $('snapshotDownload').addEventListener('click',async e=>{
   if(!e.isTrusted||current?.suiteAllowed!==true||current.publicObserver===true)return;
   try{const id=Number($('snapshotList').value),r=(await records()).find(v=>v.id===id);if(!r||!validId(r.caseId))return;
     const a=document.createElement('a'),url=URL.createObjectURL(r.blob);a.href=url;a.download=`vimp-qa-${r.caseId}-${r.id}.jpg`;document.body.append(a);a.click();a.remove();setTimeout(()=>URL.revokeObjectURL(url),30000)
   }catch(_){}
 });
 $('snapshotClear').addEventListener('click',async e=>{
   if(!e.isTrusted||current?.suiteAllowed!==true||current.publicObserver===true||current.suite?.running)return;
   if(!confirmClear){confirmClear=true;e.target.textContent=label('CONFIRMAR BORRADO DE TODAS','CONFIRM DELETE ALL');return}
   confirmClear=false;e.target.textContent=label('BORRAR CAPTURAS Y REVISIONES','CLEAR SNAPSHOTS AND REVIEWS');
   try{const d=await db();const t=d.transaction(['images','reviews'],'readwrite');t.objectStore('images').clear();t.objectStore('reviews').clear();t.oncomplete=refresh}catch(_){}
 });
 $('snapshotVault').addEventListener('toggle',e=>{if(e.target.open)refresh();else{review?.stateChanged();confirmClear=false;$('snapshotClear').textContent=label('BORRAR CAPTURAS Y REVISIONES','CLEAR SNAPSHOTS AND REVIEWS')}});
 review=window.QASnapshotReview?.create({db,records,refresh,label});
 window.QASnapshotUI=Object.freeze({arm(token,yes){cancel();armed=yes===true?token:null;runId=null;if(armed!==null)try{runId=Array.from(crypto.getRandomValues(new Uint8Array(16)),v=>v.toString(16).padStart(2,'0')).join('')}catch(_){}},refresh});
})();
