/* Guided execution adapter. Operator observations are not engine/protocol PASS.
 * No game commands, APIs, recordings, persistence or network transmission.
 * The host MUST authorize each participant and offer true manual consent before
 * calling the state machine. Use only in private QA, never production.
 */
(function(root,factory) {
  const api=factory();
  if(typeof module==='object'&&module.exports) module.exports=api;
  else root.QAGuided=api;
})(typeof globalThis==='object'?globalThis:this,function(){
  'use strict';
  const own = (o,k) => Object.prototype.hasOwnProperty.call(o,k);
  const clean = x => typeof x==='string' && x.trim().length>0 && x.length<=2000;
  const copy = v=>JSON.parse(JSON.stringify(v));
  const modes = ['GUIDED_MANUAL','GUIDED_LAB','GUIDED_LAB_OR_GAME'];
  function create(data,clock=()=>Date.now()) {
    if(!Array.isArray(data)) throw new Error('guided catalog required');
    const catalog = new Map();
    for(const x of data) {
      if(!x||!clean(x.id)||catalog.has(x.id)||!modes.includes(x.mode)) throw new Error('invalid guided adapter ID/mode');
      for(const k of ['preconditions','steps','expected','evidence']) {
        if(!Array.isArray(x[k])||!x[k].length||!x[k].every(clean)) throw new Error('invalid '+k+' '+x.id);
      }
      catalog.set(x.id,copy(x));
    }
    let seq=0,run=null;
    function snapshot(){return run?copy(run):null;}
    function current(id,sid){
      if(!run||run.id!==id||run.session!==sid) throw new Error('stale or unknown guided selection');
      return run;
    }
    function active(id,sid,phase){
      const r=current(id,sid);
      if(r.phase!==phase)throw new Error('wrong guided phase: '+r.phase);
      return r;
    }
    function start(id,consent){
      if(consent!==true)throw new Error('guided QA requires explicit operator consent');
      if(run&&!['CANCELLED','BLOCKED','REVIEW_PENDING'].includes(run.phase))throw new Error('cancel prior guided run');
      if(!catalog.has(id))throw new Error('no guided adapter '+id);
      const d=catalog.get(id);
      run={id,session:++seq,mode:d.mode,phase:'PREFLIGHT',preconditionIndex:0,stepIndex:0,events:[],outcomes:{},references:[],startedAt:clock(),automated:false,verdict:'NOT_RUN'};
      return snapshot();
    }
    function preflight(id,sid,index,confirmed,note=''){
      const r=active(id,sid,'PREFLIGHT'), d=catalog.get(id);
      if(index!==r.preconditionIndex || !Number.isSafeInteger(index) || typeof confirmed!=='boolean')throw new Error('invalid preflight decision');
      if(!confirmed){
        if(!clean(note))throw new Error('blocked reason required');
        r.phase='BLOCKED';r.verdict='BLOCKED';r.reason=note;
        r.events.push({kind:'preflight',index,confirmed:false,note,time:clock()});return snapshot();
      }
      r.events.push({kind:'preflight',index,confirmed:true,time:clock()});
      if(++r.preconditionIndex===d.preconditions.length){r.phase='STEPS';r.verdict='INCONCLUSIVE';}
      return snapshot();
    }
    function confirmStep(id,sid,index,note){
      const r=active(id,sid,'STEPS'),d=catalog.get(id);
      if(!clean(note)||index!==r.stepIndex||!Number.isSafeInteger(index))throw new Error('step index or note invalid');
      r.events.push({kind:'step',index,note,time:clock()});
      if(++r.stepIndex===d.steps.length)r.phase='EVIDENCE';
      return snapshot();
    }
    function recordEvidence(id,sid,index,reference){
      const r=active(id,sid,'EVIDENCE'),d=catalog.get(id);
      if(!Number.isSafeInteger(index)||index<0||index>=d.evidence.length||r.references.some(e=>e.index===index))throw new Error('invalid evidence index');
      // Reference is a user-supplied local filename/token, not bytes nor URL.
      if(!clean(reference)||reference.length>180||/[/\\:\r\n\x00-\x1f]/.test(reference))throw new Error('local evidence basename or token required');
      r.references.push({index,reference,time:clock()});
      return snapshot();
    }
    function recordOutcome(id,sid,index,outcome,note){
      const r=active(id,sid,'EVIDENCE'),d=catalog.get(id);
      if(!Number.isSafeInteger(index)||index<0||index>=d.expected.length||own(r.outcomes,index))throw new Error('invalid criterion');
      if(!['OBSERVED_MATCH','OBSERVED_MISMATCH','NOT_OBSERVED'].includes(outcome)||!clean(note))throw new Error('observation and note required');
      r.outcomes[index]={outcome,note,time:clock()};return snapshot();
    }
    function complete(id,sid){
      const r=active(id,sid,'EVIDENCE'),d=catalog.get(id);
      if(Object.keys(r.outcomes).length!==d.expected.length)throw new Error('each criterion needs an explicit observation');
      if(r.references.length!==d.evidence.length)throw new Error('each evidence request needs a local reference; cancel if evidence unavailable');
      // Evidence references are not verified attachments. Human review pending.
      r.phase='REVIEW_PENDING';r.endedAt=clock();r.verdict='INCONCLUSIVE';return snapshot();
    }
    function cancel(id,sid,note){
      const r=current(id,sid);
      if(['REVIEW_PENDING','CANCELLED','BLOCKED'].includes(r.phase)||!clean(note))throw new Error('cannot cancel or missing reason');
      r.phase='CANCELLED';r.reason=note;r.endedAt=clock();r.verdict='INCONCLUSIVE';return snapshot();
    }
    return {get:id=>catalog.has(id)?copy(catalog.get(id)):null,ids:()=>[...catalog.keys()],start,preflight,confirmStep,recordEvidence,recordOutcome,complete,cancel,snapshot};
  }
  return Object.freeze({create,modes:Object.freeze(modes)});
});
