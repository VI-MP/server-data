-- Isolated, explicitly authorised local-visual disposable-profile runner.
-- Never connects to selection or events itself. Integrator must supply trust
-- flags from verified operator action, not web/NUI data or a server event.
QAPrivateOutfit={}
local A=QAPrivateOutfit
local ids={L2='piece',['QA.OUTFIT.PIECE']='piece',['QA.OUTFIT.BATCH']='batch',
 ['QA.OUTFIT.BUSY']='busy',['QA.OUTFIT.INCOMPATIBLE']='incompatible',['QA.MODEL.PLAYER.ASSIGN']='model',
 ['QA.EXT.VISE.WARDROBE.SLOTLOCK']='slot-preservation',['QA.EXT.VISE.WARDROBE.PROFILE']='profile'}
local active,quarantined
local function integer(v,min,max) return math.type(v)=='integer' and v>=min and v<=max end
local function elapsed(t) return (GetGameTimer()-t)&0xffffffff end
local function truth(fn) local ok,r=pcall(fn);return ok and r==true end
local function loopback()
 local e=GetCurrentServerEndpoint()
 return type(e)=='string' and (e:match('^127%.0%.0%.1:%d+$') or e:match('^%[::1%]:%d+$'))~=nil
end
local function sameSession(s)
 return active==s and truth(s.ctx.sessionCurrent) and loopback() and PlayerId()==s.playerId
end
local function localSession(s)
 return sameSession(s) and DoesEntityExist(PlayerPedId()) and IsPedAPlayer(PlayerPedId())==true and IsPedInAnyVehicle(PlayerPedId(),false)==false
end
local function allowed(s)
 return localSession(s) and not s.cancelled and truth(s.ctx.current)
end
local function sameModelActor(s)
 return localSession(s) and PlayerPedId()==s.handle and GetEntityModel(s.handle)==s.model
end
local function item(v)
 if type(v)~='table' or not integer(v.hash,1,0xffffffff) or not integer(v.variant,0,0xffffffff) or not integer(v.category,0,0xffffffff) then return nil end
 return {hash=v.hash,variant=v.variant,category=v.category}
end
local function outfit(v)
 if type(v)~='table' or #v<1 or #v>64 then return nil end
 local a,seen={},{}
 for _,x in ipairs(v) do
   local p=item(x);if not p then return nil end
   local key=('%u:%u'):format(p.hash,p.category)
   if seen[key] then return nil end;seen[key]=true;a[#a+1]=p
 end
 return a
end
local function key(v) return ('%u:%u:%u'):format(v.hash,v.variant,v.category) end
local function equal(a,b)
 if not a or not b or #a~=#b then return false end
 local seen={} for _,v in ipairs(a) do seen[key(v)]=true end
 for _,v in ipairs(b) do if not seen[key(v)] then return false end end
 return true
end
local function removed(a,p)
 if not p then return nil end
 local found,out=0,{}
 for _,v in ipairs(a) do if key(v)==key(p) then found=found+1 else out[#out+1]=v end end
 if found~=1 or #out==0 then return nil end
 return out
end
local function fetch() return outfit(GetPlayerOutfit()) end
local function apply(out)
 local hashes,variants={},{}
 for i,x in ipairs(out) do hashes[i]=x.hash;variants[i]=x.variant end
 return SetPlayerOutfit(hashes,variants)
end
local function settled(s,expected,maxMs,restoring)
 local t=GetGameTimer();local matches=0
 while elapsed(t)<maxMs do
   if not sameModelActor(s) or (not restoring and not allowed(s)) then return false end
   Wait(1000)
   if not sameModelActor(s) or (not restoring and not allowed(s)) then return false end
   if equal(fetch(),expected) then matches=matches+1;if matches>=2 and elapsed(t)>=2000 then return true end
   else matches=0 end
 end
 return false
end
local function notify(s,status,message)
 if truth(s.ctx.current) and type(s.ctx.report)=='function' then pcall(s.ctx.report,'LOCAL_DONE',status,message,{}) end
end
local function restoreReport(s,ok)
 local msg=not s.changed and 'No mutation issued.' or (ok and 'Disposable profile baseline outfit restored (exact item readback).' or 'DISPOSABLE PROFILE RESTORE NOT VERIFIED; do not reuse or persist this test profile.')
 print('[qa-private-outfit] '..msg)
 if type(s.ctx.onRestore)=='function' then pcall(s.ctx.onRestore,ok,msg) end
 return msg
end
local function awaitModel(s,key,restoring)
 local t=GetGameTimer()
 while elapsed(t)<12000 do
   if not sameSession(s) or (not restoring and (s.cancelled or not truth(s.ctx.current))) then return false end
   local status=GetPlayerModelChangeState()
   if status==-1 then return false end
   if status==2 and localSession(s) and GetEntityModel(PlayerPedId())==key then return true end
   Wait(200)
 end
 return false
end
local function restore(s)
 if not s.changed then return true end
 if not sameSession(s) then return false end
 -- Rebuilds are async; let an in-flight outfit request settle before restoring.
 if s.route=='model' then
   local target=s.targetModel
   local t=GetGameTimer()
   while sameSession(s) and GetPlayerModelChangeState()==1 and elapsed(t)<12000 do Wait(200) end
   if not localSession(s) then return false end
   local existing=GetEntityModel(PlayerPedId())
   if existing~=s.model and existing~=target then return false end
   if existing~=s.model then
     if SetPlayerModel(s.playerId,s.model)~=true or not awaitModel(s,s.model,true) then return false end
   end
   s.handle=PlayerPedId()
 else
   if not sameModelActor(s) then return false end
   Wait(3000)
 end
 if not sameModelActor(s) then return false end
 local ok=SetPlayerOutfitRefs(s.refs)
 if ok~=true then return false end
 local t=GetGameTimer()
 Wait(200)
 while sameModelActor(s) and elapsed(t)<10000 do
    local status=GetPlayerOutfitRefsState()
    if status==2 then break elseif status==-1 then return false end
    Wait(200)
 end
 if not sameModelActor(s) or GetPlayerOutfitRefsState()~=2 then return false end
 if apply(s.base)~=true then return false end
 return settled(s,s.base,12000,true)
end
local function execute(s)
 local f=s.ctx.fixture
 if not allowed(s) then return 'BLOCKED','Explicit disposable-profile consent expired.' end
 local model=GetEntityModel(PlayerPedId())
 if math.type(model)~='integer' or model~=f.baseModel then return 'BLOCKED','Current model differs from approved fixture.' end
 s.model=model;s.handle=PlayerPedId()
 s.base=fetch();s.refs=GetPlayerOutfitRefs()
 if not s.base or type(s.refs)~='string' or #s.refs<1 or #s.refs>131072 then return 'BLOCKED','No complete baseline outfit/refs; mutation refused.' end
 if not settled(s,s.base,5000,false) then return 'BLOCKED','Baseline not stable; mutation refused.' end
 if not allowed(s) or not sameModelActor(s) then return 'BLOCKED','Session changed before mutation.' end
 if s.route=='model' then
   local target=f.targetModel
   if math.type(target)~='integer' or target==0 or target==s.model or IsModelValid(target)~=true or IsModelAPed(target)~=true then return 'BLOCKED','Approved target model unavailable/incompatible.' end
   s.targetModel=target;s.changed=true
   if SetPlayerModel(s.playerId,target)~=true then return 'BLOCKED','Model request rejected.' end
   if not awaitModel(s,target,false) then return 'BLOCKED','Target model did not settle; no model completion claim.' end
   return 'INCONCLUSIVE','Target player model confirmed; synchronization/visual evidence still required.'
 elseif s.route=='slot-preservation' then
   -- No wardrobe lock native asserted: this is the documented local
   -- replacement operation with an independently protected unrelated slot.
   local locked,replacement=item(f.locked),item(f.replacement)
   if not locked or not replacement or locked.category==0 or replacement.category==0 or locked.category==replacement.category then
     return 'BLOCKED','Distinct known protected and replacement slots required.'
   end
   local expected,index,protected={},nil,0
   for i,v in ipairs(s.base) do
     expected[i]=v
     if v.category==locked.category then
       if key(v)~=key(locked) then return 'BLOCKED','Protected slot not uniquely matched.' end
       protected=protected+1
     end
     if v.category==replacement.category then
       if index or key(v)==key(replacement) then return 'BLOCKED','Replacement slot ambiguous or unchanged.' end
       index=i
     end
   end
   if protected~=1 or not index then return 'BLOCKED','Both exact worn slots must be available.' end
   expected[index]=replacement
   s.changed=true
   if SetPlayerOutfitItem(replacement.hash,replacement.variant)~=true then return 'BLOCKED','Single-slot replacement refused.' end
   if not settled(s,expected,16000,false) then return 'BLOCKED','Protected slot and complete expected outfit were not confirmed.' end
   return 'INCONCLUSIVE','Single replacement changed only approved slot; unrelated protected item/variant remained exact. No engine-enforced lock or remote visuals claimed.'
 elseif s.route=='piece' or s.route=='busy' then
   local p=item(f.piece);local expected=removed(s.base,p)
   if not expected then return 'BLOCKED','Approved piece must be uniquely worn before request.' end
   local q
   if s.route=='busy' then
     q=item(f.secondPiece)
     if not q or key(q)==key(p) or not removed(s.base,q) then return 'BLOCKED','Two distinct approved worn pieces required.' end
   end
   s.changed=true
   local ok,reason=SetPlayerOutfitPiece(p.hash,p.variant,true)
   if ok~=true then return 'BLOCKED','First piece rejected: '..tostring(reason) end
   if q then
     local ok2,reason2=SetPlayerOutfitPiece(q.hash,q.variant,true)
     if ok2==false and reason2=='busy' then
       if not settled(s,expected,12000,false) then return 'BLOCKED','Busy returned; first mutation not confirmed.' end
       return 'INCONCLUSIVE','Second overlapping request rejected busy; first piece disappearance confirmed.'
     end
     return 'INCONCLUSIVE','Busy not observed on this run; restoring exact baseline without a PASS.'
   end
   if not settled(s,expected,12000,false) then return 'BLOCKED','Requested piece disappearance not confirmed.' end
   return 'INCONCLUSIVE','Approved garment removal confirmed by exact outfit readback.'
 elseif s.route=='batch' or s.route=='profile' then
   local other=outfit(f.batch)
   if not other or equal(s.base,other) then return 'BLOCKED','Approved complete alternate outfit required.' end
   s.changed=true
   if apply(other)~=true then return 'BLOCKED','Alternate outfit rejected.' end
   if not settled(s,other,16000,false) then return 'BLOCKED','Alternate outfit readback not confirmed.' end
   if s.route=='profile' then
     -- Same private profile, repeat from the complete original snapshot.
     -- No file/account persistence or importing unknown outfit assets.
     if not restore(s) then return 'BLOCKED','Intermediate profile snapshot restoration not verified; refusing replay.' end
     if not allowed(s) or not sameModelActor(s) then return 'BLOCKED','Private profile changed before repeat.' end
     if apply(other)~=true or not settled(s,other,16000,false) then return 'BLOCKED','Repeated alternate profile readback not confirmed.' end
     return 'INCONCLUSIVE','Two same-session alternate outfit reads confirmed with baseline snapshot restoration between them. Final restoration required; no persisted profile or network certification.'
   end
   return 'INCONCLUSIVE','Alternate outfit exact readback confirmed; remote/render checks remain.'
 elseif s.route=='incompatible' then
   local p=item(f.incompatible)
   if not p then return 'BLOCKED','Explicit known-incompatible fixture required.' end
   for _,v in ipairs(s.base) do if v.hash==p.hash then return 'BLOCKED','Incompatible fixture already worn.' end end
   s.changed=true -- If build unexpectedly accepts, restore even though negative case.
   local ok,reason=SetPlayerOutfitPiece(p.hash,p.variant,false)
   if ok==false and reason=='unknown item' and settled(s,s.base,5000,false) then
     return 'INCONCLUSIVE','Known incompatible item rejected; exact baseline remained unchanged.'
   end
   return 'INCONCLUSIVE','Expected rejection was not confirmed; baseline restore required.'
 end
 return 'BLOCKED','Route unavailable.'
end
function A.supports(id) return ids[id]~=nil end
function A.cancel() if active then active.cancelled=true end end -- restoration always finishes independently
function A.busy() return active~=nil end
function A.run(id,ctx)
 if not ids[id] then return false end
 if type(ctx)~='table' or type(ctx.report)~='function' then return false end
 local function denied(why) pcall(ctx.report,'BLOCKED','BLOCKED',why,{});return true end
 if quarantined then return denied('Previous restore failed; restart only after operator discards the disposable profile.') end
 if active then return denied('Previous disposable-profile operation or restoration still running.') end
 if ctx.mode~='local-visual' or ctx.allowPlayerMutation~=true or ctx.disposableProfile~=true or ctx.nonPersistent~=true or
    ctx.caseConfirmed~=id or type(ctx.current)~='function' or type(ctx.sessionCurrent)~='function' or type(ctx.fixture)~='table' then
    return denied('Private loopback only; explicitly approved disposable nonpersistent QA profile and case fixture required.')
 end
 local required={'CreateThread','Wait','GetGameTimer','GetCurrentServerEndpoint','PlayerId','PlayerPedId','DoesEntityExist','IsPedAPlayer',
 'IsPedInAnyVehicle','GetEntityModel','GetPlayerOutfit','GetPlayerOutfitRefs','SetPlayerOutfitRefs','GetPlayerOutfitRefsState',
 'SetPlayerOutfit','SetPlayerOutfitPiece'}
 if ids[id]=='slot-preservation' then required[#required+1]='SetPlayerOutfitItem' end
 if ids[id]=='model' then for _,n in ipairs({'SetPlayerModel','GetPlayerModelChangeState','IsModelValid','IsModelAPed'}) do required[#required+1]=n end end
 for _,n in ipairs(required) do if type(_ENV[n])~='function' then return denied('Missing capability: '..n) end end
 if not truth(ctx.current) or not truth(ctx.sessionCurrent) or not loopback() then return denied('Not an active private loopback disposable session.') end
 local s={ctx=ctx,route=ids[id],playerId=PlayerId()};active=s
 CreateThread(function()
   local ok,status,description=pcall(execute,s)
   if not ok then status='BLOCKED';description='Private outfit native failed.';print('[qa-private-outfit] '..tostring(status)) end
   local good,restored=pcall(restore,s)
   local clean=good and restored==true
   local tail=restoreReport(s,clean)
   if not clean then status='BLOCKED';quarantined=true end
   notify(s,status,description..' '..tail)
   if active==s then active=nil end
 end)
 return true
end
