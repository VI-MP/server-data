const fs=require('node:fs'), vm=require('node:vm'), assert=require('node:assert/strict');
const real=fs.readFileSync(process.argv[2] ?? __dirname+'/../html/app.js','utf8');
const code=real.slice(real.indexOf('let zones ='),real.indexOf('const same ='))+
	real.slice(real.indexOf('function refreshCards()'),real.indexOf('function tickPower'));
const models=[{id:'a',label:'Alpha'},{id:'b',label:'Bravo'},{id:'c',label:'Charlie'}], posts=[];
const handlers={}, buttons=new Map(), nodes=new Map();
function node() {
	return {dataset:{},attributes:{},children:[],classList:{toggle(){}},listeners:{},replaceChildren(){this.children=[];},
		append(...items){this.children.push(...items);},setAttribute(k,v){this.attributes[k]=v;},contains(){return false;},
		addEventListener(k,fn){this.listeners[k]=fn;},focus(){doc.activeElement=this;},disabled:false,textContent:''};
}
const doc={activeElement:null,body:node(),createElement:node,addEventListener:(k,fn)=>handlers[k]=fn};
const $=id=>{if(!nodes.has(id))nodes.set(id,node());return nodes.get(id);};
$('garage').querySelectorAll=()=>[];
const env={document:doc,window:{addEventListener:(k,fn)=>handlers[k]=fn},$,
	list:m=>m||[],shortText:v=>String(v),show:(node,shown)=>node.shown=shown,
	resetZoneView(){},renderZones(){},renderLobby(){},renderBar(){},renderRoster(){},localView(){},
	setTimeout,clearTimeout,performance,
	post:(route,body)=>{posts.push({route,body});return Promise.resolve(route!==rejected);}};
let rejected='';
const context=vm.createContext(env);
vm.runInContext(code+'\nthis.renderGarage=renderGarage;',context);
const open=(values={})=>context.renderGarage({open:true,models,selected:'a',preview:'a',previewStatus:'ready',...values});
const click=id=>$('garage-models').listeners.click({target:{closest:()=>({dataset:{model:id}})}});
const activate=id=>$(id).listeners.click();
const key=(type,value,repeat=false)=>handlers[type]({key:value,repeat,preventDefault(){}});
const wait=ms=>new Promise(resolve=>setTimeout(resolve,ms));
(async ()=>{
	open();
	key('keydown','q'); key('keydown','e',true); activate('garage-orbit-right');
	assert.deepEqual(posts.map(p=>[p.route,p.body.direction]),[['garageRotate',-1],['garageRotate',1]]);
	posts.length=0;
	assert.equal($('garage-preview-model').textContent,'Alpha');
	assert.equal($('garage-equip').disabled,true);
	click('b'); click('b'); click('c');
	assert.equal($('garage-preview-model').textContent,'Charlie');
	assert.equal($('garage-preview-status').textContent,'Preparando el auto…');
	assert.deepEqual(posts,[]);
	await wait(135);
	assert.equal(posts.length,1);
	assert.equal(posts[0].route,'garagePreview');
	assert.equal(posts[0].body.id,'c');
	const previewRequest=posts[0].body.request;
	open({preview:'c',previewRequest:previewRequest-1});
	assert.equal($('garage-preview-status').textContent,'Preparando el auto…');
	open({preview:'c',previewRequest});
	assert.equal($('garage-preview-status').textContent,'Cámara del garaje lista.');
	activate('garage-equip'); activate('garage-equip');
	assert.equal(posts.length,2);
	assert.equal(posts[1].route,'garageSelect');
	assert.equal(posts[1].body.id,'c');
	open({preview:'c',previewRequest,pending:'c'});
	open({preview:'c',previewRequest,selected:'c'});
	assert.equal($('garage-feedback').textContent,'Auto equipado.');
	assert.equal($('garage-equip').disabled,true);
	key('keydown','Escape');assert.equal(posts.length,2);
	key('keyup','Escape');assert.equal(posts[2].route,'garageClose');
	context.renderGarage({open:false});
	open({preview:undefined,previewStatus:undefined});
	key('keydown','ArrowRight'); await wait(135);
	assert.equal($('garage-preview-model').textContent,'Bravo');
	assert.equal(posts.length,3);
	assert.equal($('garage-preview-fallback').shown,true);
	assert.equal($('garage-equip').disabled,false);
	rejected='garageSelect';activate('garage-equip');await wait(0);
	assert.match($('garage-feedback').textContent,/No se confirmó/);
	context.renderGarage({open:false});
	console.log('PASS: debounced preview, stale response, model navigation, explicit equip/confirmation, Escape, fallback, rejection');
})().catch(error=>{console.error(error);process.exitCode=1});
