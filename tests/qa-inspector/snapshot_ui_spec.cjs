const {chromium}=require('playwright'),assert=require('node:assert/strict'),http=require('node:http'),fs=require('node:fs'),path=require('node:path');
const root=path.resolve(__dirname,'../../resources/vimp-qa-inspector/html');
const types={'.html':'text/html','.js':'application/javascript','.css':'text/css','.json':'application/json'};
const server=http.createServer((q,r)=>{const p=path.join(root,q.url==='/'?'index.html':q.url.slice(1));if(!p.startsWith(root+path.sep)||!fs.existsSync(p)){r.writeHead(404);return r.end()}r.writeHead(200,{'content-type':types[path.extname(p)]||'application/octet-stream'});r.end(fs.readFileSync(p))});
(async()=>{
 await new Promise(r=>server.listen(0,'127.0.0.1',r));
 const browser=await chromium.launch({...(process.env.CHROME_PATH?{executablePath:process.env.CHROME_PATH}:{}),headless:true,args:['--no-sandbox']});
 let n=0;const check=(x,why)=>{assert.ok(x,why);n++};
 try{
 const page=await browser.newPage({viewport:{width:1600,height:1000},acceptDownloads:true});await page.addInitScript(()=>window.GetParentResourceName=()=> 'vimp-qa-inspector');
 const calls=[],errors=[];page.on('pageerror',e=>errors.push(String(e)));
 await page.route('https://vimp-qa-inspector/**',async r=>{calls.push({name:new URL(r.request().url()).pathname.slice(1),body:r.request().postDataJSON()});await r.fulfill({status:200,contentType:'application/json',body:'{"ok":true}'})});
 await page.goto(`http://127.0.0.1:${server.address().port}/`);await page.waitForFunction(()=>document.querySelectorAll('.case').length===421);
 let s={type:'qa:state',token:1,rev:1,caseId:'F1',index:1,total:421,status:'INCONCLUSIVE',suiteAllowed:true,publicObserver:false,targetMode:'fixture',camera:'tracking',suite:{running:false,done:0,total:421}};
 const push=async()=>{await page.evaluate(s=>window.postMessage(s,'*'),s);await page.waitForTimeout(30)};
 const send=async d=>{await page.evaluate(d=>window.postMessage(d,'*'),d)};
 const has=(nonce,action)=>calls.some(c=>c.name==='qaSnapshotAck'&&c.body.nonce===nonce&&c.body.action===action);
 async function wait(nonce,action){for(let i=0;i<60&&!has(nonce,action);i++)await page.waitForTimeout(50);assert.ok(has(nonce,action),`missing ${nonce} ${action}`)}
 const jpeg=await page.evaluate(()=>{const c=document.createElement('canvas');c.width=40;c.height=20;c.getContext('2d').fillRect(0,0,40,20);return c.toDataURL('image/jpeg',.75)});
 const prep=n=>({type:'qa:snapshot-prepare',token:s.token,rev:s.rev,caseId:s.caseId,nonce:n});
 const data=n=>({...prep(n),type:'qa:snapshot-data',jpeg,width:40,height:20,encodedBytes:jpeg.split(',')[1].length});
 const dbCall=async action=>page.evaluate(async action=>{
   const db=await new Promise((resolve,reject)=>{let r=indexedDB.open('vimp-qa-local-snapshots-v1',2);r.onupgradeneeded=()=>{r.result.createObjectStore('images',{keyPath:'id',autoIncrement:true});r.result.createObjectStore('reviews',{keyPath:'id',autoIncrement:true});};r.onsuccess=()=>resolve(r.result);r.onerror=()=>reject(r.error)});
   if(action==='reviewcount')return new Promise((resolve,reject)=>{const r=db.transaction('reviews').objectStore('reviews').count();r.onsuccess=()=>resolve(r.result);r.onerror=()=>reject(r.error)});
   if(action==='count')return new Promise((resolve,reject)=>{const r=db.transaction('images').objectStore('images').count();r.onsuccess=()=>resolve(r.result);r.onerror=()=>reject(r.error)});
   return new Promise((resolve,reject)=>{const t=db.transaction('images','readwrite'),st=t.objectStore('images');st.clear();
      if(action==='countcap'){for(let i=0;i<421;i++){const blob=new Blob(['x']);st.add({caseId:'F1',blob,bytes:blob.size,width:1,height:1})}}
      if(action==='bytecap'){let left=32*1024*1024;while(left){const arr=new Uint8Array(Math.min(left,393216)),blob=new Blob([arr]);st.add({caseId:'F1',blob,bytes:blob.size,width:1,height:1});left-=arr.length}}
      t.oncomplete=resolve;t.onerror=()=>reject(t.error);
   });
 },action);
 await push();check(!(await page.locator('#suiteSnapshotConsent').isChecked()),'unchecked by default');
 await page.locator('#suiteStart').click();await page.waitForTimeout(30);check(calls.at(-1).body.snapshotConsent===false,'default no consent');
 s.suite.running=true;await push();await send(prep(1));await wait(1,'blocked');check(await dbCall('count')===0,'no consent no stored image');
 s.suite.running=false;await push();await page.locator('#suiteSnapshotConsent').check();await page.locator('#suiteStart').click();await page.waitForTimeout(30);
 check(calls.at(-1).body.snapshotConsent===true&&calls.at(-1).body.captureConsent===false,'separate real checkbox consent');check(!(await page.locator('#suiteSnapshotConsent').isChecked()),'consent cleared');
 s.suite.running=true;await push();await send(prep(2));await wait(2,'ready');await send(data(2));await wait(2,'stored');
 check(await dbCall('count')===1,'actual IndexedDB JPEG stored');const stored=calls.find(c=>c.name==='qaSnapshotAck'&&c.body.nonce===2&&c.body.action==='stored').body;
 check(stored.width===40&&stored.height===20&&stored.bytes>0&&!('jpeg'in stored)&&/^[0-9a-f]{32}$/.test(stored.runId)&&/^[0-9a-f]{64}$/.test(stored.sha256),'metadata-only ACK with local immutable run and content digest');
 await send(data(2));await page.waitForTimeout(50);check(await dbCall('count')===1,'duplicate data ignored');
 await send(prep(3));await wait(3,'ready');await send({...data(3),width:41});await wait(3,'blocked');check(await dbCall('count')===1,'decoded dimensions verified');
 await send(prep(4));await wait(4,'ready');await send({...prep(4),type:'qa:snapshot-cancel'});await send(data(4));await page.waitForTimeout(60);check(await dbCall('count')===1,'cancelled payload discarded');
 await dbCall('countcap');await send(prep(5));await wait(5,'blocked');check(await dbCall('count')===421,'421 image cap');
 await dbCall('bytecap');await send(prep(6));await wait(6,'blocked');check(await dbCall('count')===86,'32MiB cap');
 await dbCall('clear');await send(prep(7));await wait(7,'ready');await send(data(7));await wait(7,'stored');
 s.suite.running=false;await push();
 await page.locator('#suiteSnapshotConsent').check();await page.locator('#suiteStart').click();await page.waitForTimeout(30);
 s.suite.running=true;s.rev++;await push();await send({type:'qa:close',token:0});await send({...s,rev:s.rev-1,suite:{running:false}});await send(prep(8));await wait(8,'ready');await send(data(8));await wait(8,'stored');
 s.caseId='F2';s.rev++;await push();await send(prep(9));await wait(9,'ready');await send(data(9));await wait(9,'stored');
 s.suite.running=false;await push();await page.locator('#snapshotVault summary').click();await page.waitForFunction(()=>document.querySelector('#snapshotList').options.length===3);
 const options=await page.locator('#snapshotList option').evaluateAll(xs=>xs.map(x=>({id:x.value,text:x.textContent})));
 const f1=options.filter(x=>x.text.includes('F1')),f2=options.find(x=>x.text.includes('F2'));
 await page.locator('#snapshotList').selectOption(f1[0].id);await page.waitForFunction(()=>document.querySelector('#snapshotReviewA').naturalWidth===40);
 check(await page.locator('#snapshotCompare option').count()===2,'same case comparison only');
 await page.locator('#snapshotCompare').selectOption(f1[1].id);await page.waitForFunction(()=>document.querySelector('#snapshotReviewB').naturalWidth===40);
 await page.locator('#snapshotVerdict').selectOption('BAD');await page.locator('#snapshotReviewNote').fill('Synthetic frame only; no motion claim');
 await page.evaluate(()=>document.getElementById('snapshotReviewSave').click());await page.waitForTimeout(40);check(await dbCall('reviewcount')===0,'untrusted scripted review click rejected');
 await page.locator('#snapshotReviewSave').click();await page.waitForFunction(()=>document.getElementById('snapshotReviewStatus').textContent.includes('USER_REVIEW'));check(await dbCall('reviewcount')===1,'trusted human review saved');await page.waitForFunction(()=>document.getElementById('snapshotReviewHistory').textContent.includes('USER_REVIEW · BAD'));check((await page.locator('#snapshotReviewHistory').textContent()).includes('Synthetic frame only'),'visible case review and notes');
 const exported=page.waitForEvent('download');await page.locator('#snapshotReviewExport').click();const reportFile=await exported;
 const report=JSON.parse(fs.readFileSync(await reportFile.path(),'utf8'));check(report.kind==='LOCAL_FRAME_REVIEW'&&report.automatic===false&&report.visual_certification==='NOT_CERTIFIED','human export never certifies sync');
 const rv=report.reviews[0];check(rv.kind==='USER_REVIEW'&&rv.verdict==='BAD'&&rv.primary.caseId==='F1'&&rv.comparison.caseId==='F1'&&rv.primary.ref!==rv.comparison.ref&&rv.primary.runId!==rv.comparison.runId&&rv.primary.sha256===rv.comparison.sha256,'immutable same-case pair across distinct run IDs');
 check(report.images.length===3&&!JSON.stringify(report).includes('data:image'),'metadata only export');
 await page.locator('#snapshotList').selectOption(f2.id);check(await page.locator('#snapshotCompare option').count()===1,'different case excluded from comparisons');
 await page.locator('#snapshotList').selectOption(f1[0].id);
 const dl=page.waitForEvent('download');await page.locator('#snapshotDownload').click();const downloaded=await dl;check(downloaded.suggestedFilename().endsWith('.jpg'),'explicit local JPEG download');
 await page.reload();await page.waitForFunction(()=>document.querySelectorAll('.case').length===421);check(await dbCall('count')===3&&await dbCall('reviewcount')===1,'local vault and review persist refresh');await push();
 await page.locator('#snapshotVault summary').click();await page.locator('#snapshotClear').click();check(await dbCall('count')===3&&await dbCall('reviewcount')===1,'clear requires explicit second click');
 await page.locator('#snapshotClear').click();await page.waitForFunction(()=>document.querySelector('#snapshotList').options.length===0);check(await dbCall('count')===0&&await dbCall('reviewcount')===0,'explicit clear removes images and reviews atomically');
 check(!calls.some(c=>JSON.stringify(c.body).includes('data:image/jpeg')||JSON.stringify(c.body).includes('Synthetic frame only')),'no image bytes or review notes in callbacks');
 check(errors.length===0,'no JS errors: '+errors.join(', '));console.log('snapshot NUI storage: '+n+' PASS (synthetic JPEG, real IndexedDB)');
 }finally{await browser.close();server.close()}
})().catch(e=>{console.error(e);server.close();process.exitCode=1});
