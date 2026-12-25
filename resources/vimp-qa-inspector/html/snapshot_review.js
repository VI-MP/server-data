'use strict';
/* Human-only frame review, stored in the resource-local vault.
   No game capture or server/report callback, no automated visual grade. */
(() => {
 const $=id=>document.getElementById(id),maxReviews=421;
 const validHex=(v,n)=>typeof v==='string'&&v.length===n&&/^[0-9a-f]+$/.test(v);
 const integer=(v,min,max)=>Number.isSafeInteger(v)&&v>=min&&v<=max;
 const imageValid=r=>r&&integer(r.id,1,0x7fffffff)&&typeof r.caseId==='string'&&/^[A-Za-z0-9._-]{1,80}$/.test(r.caseId)
   &&validHex(r.runId,32)&&validHex(r.sha256,64)&&integer(r.revision,1,0x7fffffff)&&integer(r.attempt,1,0x7fffffff)
   &&integer(r.width,1,320)&&integer(r.height,1,3840)&&integer(r.bytes,1,393216)&&integer(r.created,0,Number.MAX_SAFE_INTEGER)
   &&r.blob instanceof Blob&&r.blob.size===r.bytes&&r.blob.type==='image/jpeg';
 const metadata=r=>({ref:r.id,caseId:r.caseId,runId:r.runId,revision:r.revision,attempt:r.attempt,sha256:r.sha256,width:r.width,height:r.height,bytes:r.bytes,created_ms:r.created});
 const same=(a,b)=>a&&b&&JSON.stringify(metadata(a))===JSON.stringify(metadata(b));
 const allowed=()=>current?.suiteAllowed===true&&current.publicObserver!==true&&!current.suite?.running&&$('snapshotVault').open;
 function create({db,records,label}){
   let recordsView=[],primary=null,comparison=null,urls=[],generation=0,reviewTx=null,busy=false;
   function release(){
     generation++;if(reviewTx)try{reviewTx.abort()}catch(_){};reviewTx=null;busy=false;
     for(const u of urls)URL.revokeObjectURL(u);urls=[];
     $('snapshotReviewA').removeAttribute('src');$('snapshotReviewB').removeAttribute('src');primary=null;comparison=null;
   }
   function info(id,r){
     $(id).textContent=r?`#${r.id} · ${r.caseId} · ${r.width}×${r.height} · run ${r.runId.slice(0,8)}… · rev ${r.revision} · SHA256 ${r.sha256.slice(0,12)}…`:'—';
   }
   function showImage(id,r){if(!r)return;const u=URL.createObjectURL(r.blob);urls.push(u);$(id).src=u}
   function formState(){
     $('snapshotReviewSave').disabled=!allowed()||!primary||busy||!['GOOD','BAD','INCONCLUSIVE'].includes($('snapshotVerdict').value);
   }
   async function readReviews(){
     const d=await db();return new Promise((resolve,reject)=>{
       const r=d.transaction('reviews','readonly').objectStore('reviews').getAll(undefined,maxReviews);
       r.onsuccess=()=>resolve(r.result);r.onerror=()=>reject(r.error);
     });
   }
   async function renderHistory(gen){
     try{
       const rs=await readReviews();if(gen!==generation||!allowed()||!primary)return;
       const valid=rs.filter(r=>r.kind==='USER_REVIEW'&&r.automatic===false&&['GOOD','BAD','INCONCLUSIVE'].includes(r.verdict)&&typeof r.note==='string'&&r.note.length<=240&&r.primary&&recordsView.some(v=>JSON.stringify(metadata(v))===JSON.stringify(r.primary)));
       const latest=new Map();for(const r of valid)latest.set(r.primary.ref,r.verdict);
       for(const opt of $('snapshotList').options){const r=recordsView.find(v=>v.id===Number(opt.value));if(r)opt.textContent=`#${r.id} · ${r.caseId} · ${r.width}×${r.height}${latest.has(r.id)?' · USER_REVIEW '+latest.get(r.id):''}`}
       const history=$('snapshotReviewHistory');history.replaceChildren();
       for(const r of valid.filter(v=>v.primary.ref===primary.id).slice(-5).reverse()){
         const row=document.createElement('p');row.className='notes';row.textContent=`USER_REVIEW · ${r.verdict}${r.comparison?' · vs #'+r.comparison.ref:''}${r.note?' · '+r.note:''}`;history.append(row);
       }
     }catch(_){}
   }
   function select(){
     if(!allowed()){release();$('snapshotReview').classList.add('hidden');$('snapshotReviewExport').disabled=true;return}
     const primaryId=Number($('snapshotList').value),priorCompare=$('snapshotCompare').value;
     release();
     const r=recordsView.find(v=>v.id===primaryId&&imageValid(v));
     $('snapshotReviewExport').disabled=!recordsView.some(imageValid);
     $('snapshotReview').classList.toggle('hidden',!r);
     if(!r){$('snapshotReviewStatus').textContent=label('Captura sin metadatos de ejecución verificables; solo descarga.','Snapshot without verifiable run metadata; download only.');return}
     primary=r;
     const select=$('snapshotCompare');select.replaceChildren(new Option('—',''));
     for(const v of recordsView.filter(v=>imageValid(v)&&v.id!==r.id&&v.caseId===r.caseId)){
       select.append(new Option(`#${v.id} · run ${v.runId.slice(0,8)}… · rev ${v.revision}`,String(v.id)));
     }
     if([...select.options].some(v=>v.value===priorCompare))select.value=priorCompare;
     comparison=recordsView.find(v=>v.id===Number(select.value)&&v.id!==r.id&&v.caseId===r.caseId&&imageValid(v))||null;
     showImage('snapshotReviewA',primary);showImage('snapshotReviewB',comparison);info('snapshotReviewMetaA',primary);info('snapshotReviewMetaB',comparison);
     $('snapshotVerdict').value='';$('snapshotReviewNote').value='';$('snapshotReviewStatus').textContent='';$('snapshotReviewHistory').replaceChildren();formState();renderHistory(generation);
   }
   function refresh(rs){recordsView=rs.filter(imageValid);select()}
   function stateChanged(){
     if(!allowed()){release();$('snapshotReview').classList.add('hidden');$('snapshotReviewExport').disabled=true;return}
     if(!primary)records().then(rs=>{if(allowed())refresh(rs)}).catch(()=>{});
   }
   $('snapshotList').addEventListener('change',select);
   $('snapshotCompare').addEventListener('change',select);
   $('snapshotVerdict').addEventListener('change',formState);
   async function save(primaryRef,comparisonRef,verdict,note,gen){
     const d=await db();if(!allowed()||generation!==gen)throw Error('scope');
     return new Promise((resolve,reject)=>{
       const t=d.transaction(['images','reviews'],'readwrite');reviewTx=t;const images=t.objectStore('images'),reviews=t.objectStore('reviews');
       const fail=()=>{try{t.abort()}catch(_){};reject(Error('scope or review cap'))};
       let a,b=null,remaining=comparisonRef?3:2,n;
       const ready=()=>{
         if(--remaining!==0)return;
         if(!allowed()||generation!==gen||!same(a,primaryRef)||comparisonRef&&!same(b,comparisonRef)||n>=maxReviews){fail();return}
         const rec={kind:'USER_REVIEW',verdict,note,automatic:false,visual_certification:'NOT_CERTIFIED',primary:metadata(a),
            comparison:b?metadata(b):null,created_ms:Date.now()};
         const req=reviews.add(rec);req.onerror=fail;
       };
       const reqA=images.get(primaryRef.id);reqA.onsuccess=()=>{a=reqA.result;if(!imageValid(a))fail();else ready()};reqA.onerror=fail;
       if(comparisonRef){const reqB=images.get(comparisonRef.id);reqB.onsuccess=()=>{b=reqB.result;if(!imageValid(b))fail();else ready()};reqB.onerror=fail}
       const count=reviews.count();count.onsuccess=()=>{n=count.result;ready()};count.onerror=fail;
       t.oncomplete=resolve;t.onerror=()=>reject(t.error);t.onabort=()=>reject(Error('cancelled'));
     });
   }
   $('snapshotReviewSave').addEventListener('click',async e=>{
     const verdict=$('snapshotVerdict').value,note=$('snapshotReviewNote').value.trim();
     if(!e.isTrusted||!allowed()||!primary||busy||!['GOOD','BAD','INCONCLUSIVE'].includes(verdict)||note.length>240)return;
     const gen=generation,a=primary,b=comparison;busy=true;formState();
     try{await save(a,b,verdict,note,gen);if(allowed()&&gen===generation){$('snapshotReviewStatus').textContent=label('USER_REVIEW guardada; no es un PASS automático.','USER_REVIEW saved; not an automated PASS.');$('snapshotVerdict').value='';$('snapshotReviewNote').value='';renderHistory(gen)}}
     catch(_){if(allowed()&&gen===generation)$('snapshotReviewStatus').textContent=label('No se guardó: alcance vencido o límite de revisiones (421).','Not saved: scope expired or review limit (421).')}
     finally{if(gen===generation){reviewTx=null;busy=false;formState()}}
   });
   async function exportData(){
     const d=await db();return new Promise((resolve,reject)=>{
       const t=d.transaction(['images','reviews'],'readonly'),a=t.objectStore('images').getAll(),b=t.objectStore('reviews').getAll();
       t.oncomplete=()=>{const imgs=a.result.filter(imageValid).map(metadata);const byRef=new Map(imgs.map(v=>[v.ref,v]));
         const reviews=b.result.filter(r=>r.kind==='USER_REVIEW'&&r.automatic===false&&r.visual_certification==='NOT_CERTIFIED'
           &&['GOOD','BAD','INCONCLUSIVE'].includes(r.verdict)&&typeof r.note==='string'&&r.note.length<=240
           &&r.primary&&byRef.has(r.primary.ref)&&JSON.stringify(byRef.get(r.primary.ref))===JSON.stringify(r.primary)
           &&(!r.comparison||byRef.has(r.comparison.ref)&&JSON.stringify(byRef.get(r.comparison.ref))===JSON.stringify(r.comparison)&&r.primary.caseId===r.comparison.caseId))
         .slice(0,maxReviews);
         resolve({schema:1,kind:'LOCAL_FRAME_REVIEW',automatic:false,visual_certification:'NOT_CERTIFIED',images:imgs,reviews});
       };t.onerror=()=>reject(t.error);t.onabort=()=>reject(Error('abort'));
     });
   }
   $('snapshotReviewExport').addEventListener('click',async e=>{
     if(!e.isTrusted||!allowed())return;
     try{const report=await exportData();if(!allowed())return;
       const url=URL.createObjectURL(new Blob([JSON.stringify(report,null,2)],{type:'application/json'}));const a=document.createElement('a');
       a.href=url;a.download='vimp-qa-local-frame-reviews.json';document.body.append(a);a.click();a.remove();setTimeout(()=>URL.revokeObjectURL(url),30000);
     }catch(_){}
   });
   return {refresh,stateChanged};
 }
 window.QASnapshotReview=Object.freeze({create});
})();
