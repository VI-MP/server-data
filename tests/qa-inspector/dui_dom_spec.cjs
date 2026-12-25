'use strict';
const assert=require('node:assert/strict');
const fs=require('node:fs');
const path=require('node:path');
const {chromium}=require('playwright');
(async()=>{
 const browser=await chromium.launch({...(process.env.CHROME_PATH?{executablePath:process.env.CHROME_PATH}:{}),headless:true,args:['--no-sandbox']});
 try{
  const page=await browser.newPage({viewport:{width:320,height:180}});
  await page.route('**/*',route=>route.abort()); // no network even if a test assertion fails
  await page.evaluate(()=>{
   window.acks=[];
   window.GetParentResourceName=()=> 'vimp-qa-inspector';
   window.fetch=async(url,opts)=>{window.acks.push({url,body:JSON.parse(opts.body)});return {ok:true}};
  });
  await page.setContent(fs.readFileSync(path.join(__dirname,'../../resources/vimp-qa-inspector/html/media_dui.html'),'utf8'));
  const msg={type:'qa:dui',token:4,rev:2,caseId:'QA.CLIENT.NUI.DUI',nonce:9};
  async function send(d){await page.evaluate(x=>window.postMessage(x,'*'),d)}
  async function acks(n){await page.waitForFunction(n=>window.acks.length>=n,n);return page.evaluate(()=>window.acks)}
  await send({...msg,step:2});await page.waitForTimeout(100);assert.equal(await page.evaluate(()=>window.acks.length),0);
  await send({...msg,step:1});let a=await acks(1);
  assert.equal(a[0].body.step,1);assert.equal(a[0].body.observed,true);assert.equal(a[0].url,'https://vimp-qa-inspector/qaMediaAck');
  await send({...msg,rev:3,step:2});await page.waitForTimeout(100);assert.equal(await page.evaluate(()=>window.acks.length),1);
  await send({...msg,step:2});a=await acks(2);assert.equal(a[1].body.step,2);
  assert.equal(await page.locator('#probe').textContent(),'QA DUI state B');
  await page.evaluate(()=>document.getElementById('click').click());
  await page.waitForTimeout(100);assert.equal(await page.evaluate(()=>window.acks.length),2,'synthetic DOM click is insufficient');
  await page.mouse.click(84,100);a=await acks(3);assert.equal(a[2].body.step,3);assert.equal(a[2].body.observed,true);
  assert.equal(await page.locator('#probe').textContent(),'QA DUI click observed');
  await page.mouse.click(84,100);await page.waitForTimeout(100);assert.equal(await page.evaluate(()=>window.acks.length),3,'duplicate click ignored');
  for(const x of a){assert.equal(x.body.token,4);assert.equal(x.body.rev,2);assert.equal(x.body.nonce,9)}
  console.log('DUI Chromium DOM: real layout, two staged messages, stale and synthetic clicks rejected, trusted click accepted PASS (native WebView2/capture not tested)');
 }finally{await browser.close()}
})().catch(e=>{console.error(e);process.exit(1)});
