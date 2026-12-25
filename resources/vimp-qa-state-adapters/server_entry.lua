-- Dedicated QA state adapter controller. Never grants on public server or from a player command.
local M,Q=QAStateAdapters,QAState
local E='vimp-qa-state-adapters:'
local grants,consent={},{}
local scene,run,seq=nil,nil,0
local TTL=900000
local function log(s)print('[qa-state-adapters] '..s)end
local function read(name,...)return Q.read(_ENV,name,...)end
local function profile()
 if GetConvar('vimp_qa_state_adapters','0')~='1' or GetConvar('sv_master','')~='0' then return nil end
 local p=GetConvar('vimp_qa_profile','')
 if p=='local-visual' then return p end
 if p=='remote-visual' and GetConvar('vimp_qa_remote','0')=='1' and tostring(GetConvar('sv_password','')):match('%S') then return p end
end
local function live(id)
 if not Q.integer(id) or id<=0 then return false end
 for _,v in ipairs(GetPlayers())do if tonumber(v)==id then return true end end
 return false
end
local function eligible(id)
 local p=profile();if not p or not live(id) then return false end
 if p=='remote-visual' then return true end
 local ep=read('GetPlayerEndpoint',id)
 return type(ep)=='string' and (ep=='127.0.0.1' or ep=='::1' or ep=='[::1]' or ep:match('^127%.0%.0%.1:%d+$') or ep:match('^%[::1%]:%d+$'))
end
local function now()return GetGameTimer()end
local function elapsed(t)return (now()-t)&0xffffffff end
local function granted(id)local g=grants[id];return g and eligible(id) and g.p==profile() and elapsed(g.t)<TTL end
local function ok(id)local c=consent[id];return c and granted(id) and elapsed(c)<TTL end
local function abort(reason)
 if run then log('ABORTED '..run.id..': '..reason);run=nil end
end
local function drop(id)
 grants[id]=nil;consent[id]=nil
 if live(id) then TriggerClientEvent(E..'revoke',id)end
 if scene and (scene.owner==id or scene.observer==id) then abort('participant grant/consent lost');scene=nil end
end
local function closeTo(id,n)
 local a,b=read('GetEntityCoords',id),read('GetEntityCoords',n)
 local good,d=pcall(function()
  if not(Q.finite(a.x) and Q.finite(a.y) and Q.finite(a.z) and Q.finite(b.x) and Q.finite(b.y) and Q.finite(b.z))then return math.huge end
  return (a.x-b.x)^2+(a.y-b.y)^2+(a.z-b.z)^2
 end)
 return good and d<30^2
end
local function entityInfo(owner,observer,n)
 if not Q.integer(n) or n<1 or n>65535 or read('DoesEntityExist',n)~=true then return nil end
 local t=read('GetEntityType',n);if t~=1 and t~=2 then return nil end
 if t==1 and read('IsPedAPlayer',n)~=false then return nil end
 local m=read('GetEntityModel',n);if type(m)~='number' or math.type(m)~='integer' or m==0 then return nil end
 local o=read('NetworkGetEntityOwner',n);if o~=owner and o~=observer then return nil end
 local bucket=read('GetPlayerRoutingBucket',owner)
 if not Q.integer(bucket) or read('GetPlayerRoutingBucket',observer)~=bucket or read('GetEntityRoutingBucket',n)~=bucket then return nil end
 if not closeTo(owner,n) or not closeTo(observer,n) then return nil end
 return {net=n,kind=t==2 and 'vehicle' or 'npc',model=m,owner=o,bucket=bucket}
end
local function valid()
 if not scene or not ok(scene.owner) or not ok(scene.observer) then return false end
 for _,f in ipairs(scene.fixtures)do
  local n=entityInfo(scene.owner,scene.observer,f.net)
  if not n or n.kind~=f.kind or n.model~=f.model or n.owner~=f.owner or n.bucket~=f.bucket then return false end
 end
 return true
end
local function hasFixture(id,kind)
 for _,f in ipairs(scene.fixtures)do if f.net==id and (kind=='mixed' or f.kind==kind) then return f end end
end
local function start(id,target,anim)
 local d=M.ids[id]
 if not d or run or not valid() then log('sample denied: no active authorized fixture or case');return end
 local many=d.mode:find('multi%-entity')~=nil
 local selected={}
 if many then
  for _,f in ipairs(scene.fixtures)do if d.kind=='mixed' or f.kind==d.kind then selected[#selected+1]=f.net end end
  if #selected<2 then log('multi-entity case needs two appropriate fixture IDs');return end
 else
  local f=hasFixture(target,d.kind)
  if not f or f.owner~=scene.owner then log('target not registered/type mismatch/actual owner differs');return end
  selected={target}
 end
 seq=seq+1
 run={id=seq,caseId=id,target=target,ids=selected,t=now(),owner=scene.owner,observer=scene.observer}
 TriggerClientEvent(E..'sample',scene.owner,seq,id,'owner',selected,target,anim)
 TriggerClientEvent(E..'sample',scene.observer,seq,id,'observer',selected,target,anim)
 log('RUNNING '..seq..' '..id..' — readbacks only, visual judgment separate')
end
local function safeName(v)return type(v)=='string' and #v>0 and #v<=120 and v:match('^[%w_%.:/%-]+$')end
RegisterCommand('qa_state_adapter',function(src,a)
 if src~=0 then return end
 local mode,id=a[1],tonumber(a[2])
 if mode=='grant' and eligible(id) then grants[id]={t=now(),p=profile()};consent[id]=nil;TriggerClientEvent(E..'grant',id,TTL);log('grant '..id..'; player must /qa_state_adapter_optin');return end
 if mode=='revoke' and Q.integer(id) then drop(id);return end
 if mode=='status' then log('profile='..tostring(profile())..' individual grant='..tostring(granted(id)==true)..' scene valid='..tostring(valid()));return end
 if mode=='cancel' then abort('console stop');scene=nil;return end
 if mode=='bind' then
  local observer=tonumber(a[3])
  if run or not ok(id) or not ok(observer) or id==observer or #a<4 or #a>19 then log('bind denied: two consented testers, 1–16 fixture IDs');return end
  local items,seen={},{}
  for i=4,#a do
   local n=tonumber(a[i]);if not n or seen[n] then log('invalid/duplicate ID');return end
   local f=entityInfo(id,observer,n);if not f then log('bind denied: wrong type, owner, model, bucket, or distance');return end
   seen[n]=true;items[#items+1]=f
  end
  scene={owner=id,observer=observer,fixtures=items};log('Fixture bound: '..#items..' explicit shared IDs. Register again after owner/scope changes.');return
 end
 if mode=='sample' then start(a[2],tonumber(a[3]),nil);return end
 if mode=='anim' then
  local selector=tonumber(a[6])
  if not safeName(a[4]) or not safeName(a[5]) or (a[6] and (not Q.integer(selector) or selector<0 or selector>127)) then log('invalid verified dict/clip/selector');return end
  start(a[2],tonumber(a[3]),{verified=true,dict=a[4],clip=a[5],selector=selector});return
 end
 log('grant ID | status ID | revoke ID | bind OWNER OBSERVER NET [NET...] | sample CASE NET | anim CASE NET DICT CLIP [verified-selector] | cancel')
end,false)
RegisterNetEvent(E..'consent',function(v)
 local id=tonumber(source)
 if v==true and granted(id) then consent[id]=now();TriggerClientEvent(E..'consentOk',id,true)
 elseif v==false and live(id)then drop(id)end
end)
-- Sanitize evidence from clients before comparison, no arbitrary fields or script execution.
local function sanitize(data,r)
 if type(data)~='table' or data.caseId~=r.caseId or type(data.rows)~='table' or #data.rows~=#r.ids then return nil end
 local rows,seen={},{}
 for i=1,#data.rows do
  local x=data.rows[i]
  if type(x)~='table' or x.netId~=r.ids[i] or seen[x.netId] or type(x.fields)~='table' then return nil end
  seen[x.netId]=true
  local y={netId=x.netId,kind=(x.kind=='vehicle' or x.kind=='npc') and x.kind or 'unknown',scope=x.scope=='visible' and 'visible' or 'absent',fields={}}
  for _,f in ipairs(M.ids[r.caseId].fields)do
   local v=x.fields[f]
   if type(v)=='boolean' or Q.finite(v) or type(v)=='string' and #v<=8192 then y.fields[f]=v end
  end
  rows[#rows+1]=y
 end
 return {caseId=r.caseId,rows=rows}
end
RegisterNetEvent(E..'result',function(id,data)
 local sender=tonumber(source);local r=run
 if not r or id~=r.id or elapsed(r.t)>5000 or (sender~=r.owner and sender~=r.observer) then return end
 if not valid() then abort('fixture identity/scope changed');scene=nil;return end
 local key=sender==r.owner and 'a' or 'b'
 if r[key] then return end
 r[key]=sanitize(data,r)
 if not r[key] then abort('client readback invalid or absent role');return end
 if not r.a or not r.b then return end
 -- One sample is never qualified as settled/repeated. Generation invalidation relies on
 -- documented entityRemoved/entityCreated; + model/owner/bucket held stable during this run.
 local c=M.compare(r.caseId,r.a,r.b,{lab=true,authorized=true,sameGeneration=true,settled=false,repeatConfirmed=false})
 log('RESULT '..r.id..' '..r.caseId..' '..c.status..' match='..tostring(c.matches)..' diff='..tostring(c.differences)..' missing='..tostring(c.unknown)..' scopeAbsent='..tostring(c.absent))
 for _,f in ipairs(c.fields or {})do log('observed discrepancy net='..f.netId..' field='..f.key)end
 if r.caseId=='D4' or r.caseId=='QA.EXTRA.VEHICLE.MECHANISMS' then
  local s=M.serverReadback({caseId=r.caseId,env=_ENV,authorized=true,lab=true,scopeVerified=true,role='server',fixtureNetIds=r.ids,netId=r.target})
  if s.server then log('SERVER lightsKnown='..tostring(s.server.lightsKnown)..' headlights='..tostring(s.server.lights)..' highBeams='..tostring(s.server.high)..' — observer visual required')end
 end
 local msg=('case %s observed match=%s diff=%s missing=%s; check console, not a visual verdict'):format(r.caseId,tostring(c.matches),tostring(c.differences),tostring(c.unknown))
 TriggerClientEvent(E..'summary',r.owner,msg);TriggerClientEvent(E..'summary',r.observer,msg)
 run=nil
end)
AddEventHandler('playerDropped',function()local id=tonumber(source);if id then drop(id)end end)
local function changed(net)
 if scene then for _,f in ipairs(scene.fixtures)do if f.net==net then abort('entity generation changed/removed');scene=nil;return end end end
end
AddEventHandler('entityRemoved',changed)
AddEventHandler('entityCreated',changed)
AddEventHandler('onResourceStop',function(res)if res==GetCurrentResourceName()then for id in pairs(grants)do drop(id)end end end)
CreateThread(function()while true do Wait(500)
 if run and (elapsed(run.t)>5000 or not valid()) then abort('timeout or scope invalid');if not valid()then scene=nil end end
 for id in pairs(grants)do if not granted(id)then drop(id)end end
end end)
