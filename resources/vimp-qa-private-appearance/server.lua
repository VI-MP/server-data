-- Standalone private QA coordinator. The console alone arms exact case/participants.
-- Both clients must explicitly accept the displayed offer; no public execution.
local E='vimp-qa-private-appearance:'
local outfits={L2=true,['QA.OUTFIT.PIECE']=true,['QA.OUTFIT.BATCH']=true,['QA.OUTFIT.BUSY']=true,['QA.OUTFIT.INCOMPATIBLE']=true,['QA.MODEL.PLAYER.ASSIGN']=true,['QA.EXT.VISE.WARDROBE.SLOTLOCK']=true,['QA.EXT.VISE.WARDROBE.PROFILE']=true}
local props={['QA.PROP.SHARED.SPAWN']=true,['QA.PROP.SHARED.DELETE']=true,['QA.PROP.SHARED.LATEJOIN']=true,['QA.CLIENT.ENTITY.NETID.PROP']=true}
local run,serial,joinSerial=nil,0,0
local joins={}
local function now()return GetGameTimer()end
local function elapsed(t)return (now()-t)&0xffffffff end
local function log(s) print('[qa-private-appearance] '..s) end
local function int(n)return math.type(n)=='integer' and n>0 and n<=2147483647 end
local function finite(n)return type(n)=='number' and n==n and math.abs(n)<100000 end
local function connected(id)
 if not int(id) then return false end
 for _,v in ipairs(GetPlayers()) do if tonumber(v)==id then return true end end
 return false
end
local function loopback(id)
 if not connected(id) or type(GetPlayerEndpoint)~='function' then return false end
 local ok,ep=pcall(GetPlayerEndpoint,id)
 return ok and type(ep)=='string' and (ep=='::1' or ep=='[::1]' or ep=='127.0.0.1' or ep:match('^127%.0%.0%.1:%d+$')~=nil or ep:match('^%[::1%]:%d+$')~=nil)
end
local function enabled(outfit)
 if GetConvar('vimp_qa_private_appearance','0')~='1' or GetConvar('vimp_qa_profile','')~='local-visual' or GetConvar('sv_master','')~='0' then return false end
 if outfit and GetConvar('vimp_qa_disposable_nonpersistent_ack','0')~='1' then return false end
 for _,v in ipairs(GetPlayers()) do if not loopback(tonumber(v)) then return false end end
 return true
end
local function sameBucket(a,b)
 if type(GetPlayerRoutingBucket)~='function' then return false end
 local ok,x,y=pcall(function()return GetPlayerRoutingBucket(a),GetPlayerRoutingBucket(b)end)
 return ok and type(x)=='number' and x==y
end
local function join(id)
 if int(id) then joinSerial=joinSerial+1;joins[id]=joinSerial end
end
for _,v in ipairs(GetPlayers()) do join(tonumber(v)) end
AddEventHandler('playerJoining',function() join(tonumber(source)) end)
local function valid(r)
 if not r or elapsed(r.at)>=300000 or not enabled(r.outfit) or not loopback(r.owner) or joins[r.owner]~=r.ownerJoin then return false end
 if r.observer and (not loopback(r.observer) or joins[r.observer]~=r.observerJoin or not sameBucket(r.owner,r.observer)) then return false end
 return true
end
local function cancel(why)
 local r=run;if not r then return end;run=nil
 if connected(r.owner) then TriggerClientEvent(E..'cancel',r.owner,r.id) end
 if r.observer and connected(r.observer) then TriggerClientEvent(E..'cancel',r.observer,r.id) end
 log(('Run %d cancelled/blocked: %s. Discard private scene if restoration uncertain.'):format(r.id,why))
end
local function offer(r,id,role)
 TriggerClientEvent(E..'offer',id,r.id,r.case,r.fixture,role,r.outfit or false)
 log(('Run %d offer to %s %d. Requires local command consent.'):format(r.id,role,id))
end
local function start(r)
 if r.started or not r.ownerAccept or (r.observer and not r.observerAccept) or not valid(r) then return end
 r.started=true;r.phase='starting'
 TriggerClientEvent(E..'start',r.owner,r.id)
 if r.observer then TriggerClientEvent(E..'start',r.observer,r.id) end
end
local function fixtureName(n)return type(n)=='string' and #n<=48 and n:match('^[a-zA-Z0-9_-]+$')~=nil end
RegisterCommand('qa_appearance',function(src,a)
 if src~=0 then return end
 local cmd=a[1]
 if cmd=='status' then log(run and ('Run '..run.id..' / '..run.case..' / '..run.phase) or 'No active run.');return end
 if cmd=='cancel' then cancel('operator cancelled');return end
 if run and not valid(run) then cancel('session expired') end
 if cmd=='attach' then
   local r=run;local b=tonumber(a[2])
   if not r or r.case~='QA.PROP.SHARED.LATEJOIN' or r.observer or r.phase~='created' or not valid(r) or not loopback(b) or b==r.owner or not sameBucket(r.owner,b) or not joins[b] or joins[b]<=r.createdJoinSerial then log('Late observer denied: must genuinely join after owner created shared fixture.');return end
   r.observer=b;r.observerJoin=joins[b];offer(r,b,'observer');return
 end
 if run then log('One active run maximum; finish or cancel it first.');return end
 local owner,observer,case,fixture
 if cmd=='arm' or cmd=='late' then owner=tonumber(a[2]);case=a[3];fixture=a[4]
 elseif cmd=='pair' then owner=tonumber(a[2]);observer=tonumber(a[3]);case=a[4];fixture=a[5]
 else log('Usage: qa_appearance arm OWNER OUTFIT_CASE FIXTURE | pair OWNER OBSERVER PROP_CASE FIXTURE | late OWNER QA.PROP.SHARED.LATEJOIN FIXTURE | attach OBSERVER | status | cancel');return end
 local outfit=outfits[case]==true
 if not enabled(outfit) or not loopback(owner) or not joins[owner] or not fixtureName(fixture) then log('Private QA profile, loopback participant and valid local fixture name required.');return end
 if cmd=='arm' and not outfit then log('arm requires an outfit/model case.');return end
 if cmd=='pair' and (not props[case] or case=='QA.PROP.SHARED.LATEJOIN' or not loopback(observer) or not joins[observer] or observer==owner or not sameBucket(owner,observer)) then log('pair requires distinct loopback participants in same dimension and non-latejoin prop case.');return end
 if cmd=='late' and case~='QA.PROP.SHARED.LATEJOIN' then log('late requires the exact latejoin case.');return end
 serial=serial+1
 run={id=serial,at=now(),phase='offered',case=case,fixture=fixture,outfit=outfit,owner=owner,ownerJoin=joins[owner],observer=observer,observerJoin=observer and joins[observer]}
 offer(run,owner,'owner')
 if observer then offer(run,observer,'observer') end
end,false)
RegisterNetEvent(E..'accept',function(id,case,fixture,role)
 local src=tonumber(source);local r=run
 if not r or id~=r.id or case~=r.case or fixture~=r.fixture or not valid(r) then return end
 if src==r.owner and role=='owner' then if r.ownerAccept then return end;r.ownerAccept=true
 elseif src==r.observer and role=='observer' then
   if r.observerAccept then return end;r.observerAccept=true
   if r.case=='QA.PROP.SHARED.LATEJOIN' and r.phase=='created' then
     TriggerClientEvent(E..'start',src,id);TriggerClientEvent(E..'reference',src,id,r.ref);r.phase='observing';return
   end
 else return end
 start(r)
end)
RegisterNetEvent(E..'decline',function(id)
 local src=tonumber(source);local r=run
 if r and r.id==id and (src==r.owner or src==r.observer) then cancel('participant did not consent or cancelled') end
end)
local function payloadRef(p)
 if type(p)~='table' or not int(p.net) or type(p.model)~='string' or #p.model~=18 or not p.model:match('^0x[%x]+$') or not finite(p.x) or not finite(p.y) or not finite(p.z) or not finite(p.rx) or not finite(p.ry) or not finite(p.rz) or type(p.localNegative)~='boolean' then return nil end
 local key=tonumber(p.model);if math.type(key)~='integer' or key==0 then return nil end
 return {net=p.net,model=('0x%016X'):format(key),x=p.x,y=p.y,z=p.z,rx=p.rx,ry=p.ry,rz=p.rz}
end
RegisterNetEvent(E..'report',function(id,phase,p)
 local src=tonumber(source);local r=run
 if not r or r.id~=id or not valid(r) or not r.started or type(p)~='table' or (src~=r.owner and src~=r.observer) then return end
 if phase=='blocked' then cancel('participant reported blocked (inspect client log)');return end
 if r.outfit then
   if src==r.owner and phase=='outfitdone' and type(p.restored)=='boolean' and (p.status=='BLOCKED' or p.status=='INCONCLUSIVE') then run=nil;log(('Run %d private local outfit complete (%s); restore %s; no synchronization PASS.'):format(id,p.status,p.restored and 'reported safe' or 'NOT VERIFIED')) end
   return
 end
 if phase=='created' and src==r.owner and r.phase=='starting' then
    local ref=payloadRef(p)
    if not ref or (r.case=='QA.CLIENT.ENTITY.NETID.PROP' and p.localNegative~=true) then cancel('invalid fixture identity or local negative control');return end
    r.ref=ref;r.createdJoinSerial=joinSerial
    if r.observer and r.observerAccept then r.phase='observing';TriggerClientEvent(E..'reference',r.observer,id,ref)
    else r.phase='created';log('Owner reports shared fixture; connect new observer then use qa_appearance attach OBSERVER.') end
 elseif phase=='observed' and src==r.observer and r.phase=='observing' and r.ref and p.net==r.ref.net and p.matchingSamples==3 then
    r.phase='deleting'
    TriggerClientEvent(E..'remove',r.observer,id)
    TriggerClientEvent(E..'remove',r.owner,id)
 elseif (phase=='deleted' or phase=='absent') and r.phase=='deleting' and r.ref and p.net==r.ref.net then
    if phase=='deleted' and src==r.owner and p.cleanup==true then r.deleted=true
    elseif phase=='absent' and src==r.observer and p.absenceSamples==3 then r.absent=true
    else return end
    if r.deleted and r.absent then
       run=nil
       log(('Run %d peer API evidence: owner ID/model, observer matching position/rotation/ID (3 samples), owner deletion and in-range observer absence (3 samples). Visual/sync continuity remains uncertified.'):format(id))
       TriggerClientEvent(E..'finish',r.owner,id)
       TriggerClientEvent(E..'finish',r.observer,id)
    end
 end
end)
AddEventHandler('playerDropped',function()local id=tonumber(source);if not int(id) then return end;joins[id]=nil;if run and (run.owner==id or run.observer==id) then cancel('participant disconnected') end end)
AddEventHandler('onResourceStop',function(r)if r==GetCurrentResourceName() then cancel('resource stopped')end end)
CreateThread(function()while true do Wait(1000);if run and not valid(run) then cancel('profile, participant, dimension or deadline changed')end end end)
