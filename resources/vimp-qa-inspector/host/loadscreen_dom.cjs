'use strict';
const assert=require('node:assert/strict');
const path=require('node:path');
const {pathToFileURL}=require('node:url');
const args=process.argv.slice(2),opts={};
while(args.length){
  const key=args.shift(),value=args.shift();
  if(!['--module-dir','--browser-bin'].includes(key)||!value||opts[key]||!path.isAbsolute(value)) throw new Error('invalid fixed operator dependency option');
  opts[key]=value;
}
const {chromium}=require(opts['--module-dir']?require.resolve('playwright',{paths:[opts['--module-dir']]}):'playwright');
(async()=>{
  // Operator-installed browser only. No network or install.
  const fs=require('node:fs');
  const binary=opts['--browser-bin'] || process.env.CHROME_PATH || (process.platform==='linux' && fs.existsSync('/usr/lib/chromium/chromium')?'/usr/lib/chromium/chromium':undefined);
  const browser=await chromium.launch({headless:true,...(binary?{executablePath:binary}:{})});
  try{
    const page=await browser.newPage({viewport:{width:1280,height:720}});
    await page.route('**/*',route=>route.request().url().startsWith('file:')?route.continue():route.abort());
    let errors=[];page.on('pageerror',e=>errors.push(String(e)));
    await page.goto(pathToFileURL(path.join(__dirname,'../../vimp-loadscreen/html/index.html')).href);
    const text=id=>page.locator('#'+id).textContent();
    const send=async m=>{await page.evaluate(x=>window.postMessage(x,'*'),m);await page.waitForTimeout(25);};
    assert.equal(await text('phaseLabel'),'Connecting');assert.equal(await text('pct'),'4');
    await send({type:'setup',title:'QA ^1loadscreen',player:'Fixture',tips:['A'],links:[]});
    assert.equal(await text('title'),'QA loadscreen');assert.equal(await text('welcome'),'Welcome, Fixture');
    await send({type:'info',hostname:'Foreign title',max:10,players:2,total:3,tags:'a,b'});
    assert.equal(await text('title'),'QA loadscreen');assert.match(await text('chips'),/2 \/ 10/);
    await send({type:'state',phase:'resources',started:1,total:3,progress:.4});
    assert.equal(await text('count'),'1 / 3');assert.equal(await text('pct'),'40');
    await send({type:'state',phase:'world',started:3,total:3,progress:.8});
    assert.equal(await text('phaseLabel'),'World');assert.equal(await text('pctBottom'),'80');
    await send({type:'state',phase:'waiting',started:3,total:3,progress:1});
    assert.equal(await text('phaseLabel'),'Almost there');
    await send({type:'state',phase:'ready',started:3,total:3,progress:1.2});
    assert.equal(await text('phaseLabel'),'Ready');assert.equal(await text('pct'),'100');
    assert.equal(await page.locator('#steps .done').count(),4);
    for(let i=0;i<8;i++) await send({type:'log',line:'item '+i});
    assert.equal(await page.locator('#log > div').count(),6);
    await send({type:'invalid',progress:0});assert.equal(await text('pct'),'100');
    assert.equal(await page.locator('#screen').evaluate(e=>e.classList.contains('gone')),false);
    await send({type:'hide'});
    await page.waitForFunction(()=>getComputedStyle(document.getElementById('screen')).opacity==='0',{},{timeout:2000});
    assert.equal(await page.locator('#screen').evaluate(e=>e.classList.contains('gone')),true);
    assert.deepEqual(errors,[]);
    console.log('loadscreen_dom: chromium layout/messages/fade ok');
  }finally{await browser.close();}
})().catch(e=>{console.error(e);process.exit(1);});
