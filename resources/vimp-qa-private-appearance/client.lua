-- Local consent commands, paired synchronization coordinator browser-free.
local E='vimp-qa-private-appearance:'
local offer,run
local function log(s)print('[qa-private-appearance] '..s)end
local function localEndpoint()
 local ep=GetCurrentServerEndpoint()
 return type(ep)=='string' and (ep:match('^127%.0%.0%.1:%d+$') or ep:match('^%[::1%]:%d+$'))~=nil and ep
end
local function sameSession(r)
 return run==r and localEndpoint()==r.endpoint and PlayerId()==r.player and GetPlayerServerId(PlayerId())==r.serverID
end
local function reportResult(r,stage,status,message)
 log(('%s / %s: %s'):format(tostring(stage),tostring(status),tostring(message)))
 if sameSession(r) and not r.outfitDone then
    r.outfitDone=true
    TriggerServerEvent(E..'report',r.id,'outfitdone',{restored=r.restore==true,status=(status=='BLOCKED' and 'BLOCKED' or 'INCONCLUSIVE')})
 end
 r.completed=true
end
RegisterNetEvent(E..'offer',function(id,case,fixture,role,outfit)
 if not localEndpoint() or run or offer or math.type(id)~='integer' or id<=0 or type(case)~='string' or type(fixture)~='string' or (role~='owner' and role~='observer') or type(outfit)~='boolean' then return end
 if outfit and (role~='owner' or not QAPrivateOutfit.supports(case)) then return end
 if not outfit and not QAPrivateProp.supports(case) then return end
 offer={id=id,case=case,fixture=fixture,role=role,outfit=outfit,at=GetGameTimer()}
 local instruction=outfit and 'DISCARD-TEST-PROFILE' or 'CLEAR-PRIVATE-SCENE'
 log(('Console authorized %s (%s), fixture %s. To consent yourself type /qaappearance accept %d %s'):format(case,role,fixture,id,instruction))
end)
RegisterCommand('qaappearance',function(_,args)
 if args[1]=='status' then log(run and ('Active run '..run.id) or (offer and 'Offered; local acceptance required.' or 'No run.'));return end
 if args[1]=='cancel' then
   if run then run.cancelled=true;QAPrivateOutfit.cancel();QAPrivateProp.cancel();TriggerServerEvent(E..'decline',run.id);log('Cancelled; keep disposable profile until restore reported.') elseif offer then TriggerServerEvent(E..'decline',offer.id) end
   offer=nil;return
 end
 if args[1]~='accept' or not offer or tonumber(args[2])~=offer.id or not localEndpoint() or ((GetGameTimer()-offer.at)&0xffffffff)>120000 then log('No current authorized offer.');return end
 local expected=offer.outfit and 'DISCARD-TEST-PROFILE' or 'CLEAR-PRIVATE-SCENE'
 if args[3]~=expected then log('Exact explicit acknowledgment required: '..expected);return end
 local fixture=QAPrivateAppearanceFixtures[offer.fixture]
 if type(fixture)~='table' or (offer.outfit and fixture.kind~='outfit') or (not offer.outfit and fixture.kind~='prop') then
    log('Operator-approved fixture not installed in local private-fixtures.lua. No mutation.')
    return
 end
 if QAPrivateOutfit.busy() or QAPrivateProp.busy() then log('Previous cleanup still running.');return end
 local r=offer;offer=nil;r.player=PlayerId();r.serverID=GetPlayerServerId(r.player);r.endpoint=localEndpoint();r.localFixture=fixture;run=r
 TriggerServerEvent(E..'accept',r.id,r.case,r.fixture,r.role)
end,false)
RegisterNetEvent(E..'start',function(id)
 local r=run;if not r or r.id~=id or r.started or r.cancelled or not sameSession(r) then return end
 r.started=true
 if r.outfit then
    QAPrivateOutfit.run(r.case,{mode='local-visual',allowPlayerMutation=true,disposableProfile=true,nonPersistent=true,caseConfirmed=r.case,
       fixture=r.localFixture,
       current=function()return sameSession(r) and not r.cancelled end,
       sessionCurrent=function()return sameSession(r) end,
       onRestore=function(ok,msg)r.restore=ok;log(msg)end,
       report=function(stage,status,msg)reportResult(r,stage,status,msg)end
    })
 else
    QAPrivateProp.start(r.case,r.role,{mode='local-visual',privateSceneConfirmed=true,
      current=function()return sameSession(r) and not r.cancelled end,
      sessionCurrent=function()return sameSession(r) end,
      report=function(phase,p)
        log('Prop phase '..phase..(type(p.reason)=='string' and (': '..p.reason) or ''))
        if sameSession(r) then TriggerServerEvent(E..'report',r.id,phase,p) end
        if phase=='blocked' then r.completed=true end
      end
    },r.localFixture)
 end
end)
RegisterNetEvent(E..'reference',function(id,ref)if run and run.id==id and run.started and not run.outfit and run.role=='observer' and sameSession(run) then QAPrivateProp.reference(ref)end end)
RegisterNetEvent(E..'remove',function(id)if run and run.id==id and run.started and not run.outfit and sameSession(run) then QAPrivateProp.delete()end end)
RegisterNetEvent(E..'cancel',function(id)
 if offer and offer.id==id then offer=nil end
 if run and run.id==id then run.cancelled=true;QAPrivateProp.cancel();QAPrivateOutfit.cancel();log('Console cancelled; cleanup/restoration continues in same local session.') end
end)
RegisterNetEvent(E..'finish',function(id)if run and run.id==id then run.completed=true;log('Paired API checks complete; actual visual synchronization still not certified.') end end)
CreateThread(function()
 while true do
    if offer and ((GetGameTimer()-offer.at)&0xffffffff)>120000 then offer=nil end
    if run then
       if not sameSession(run) then
          run.cancelled=true;QAPrivateOutfit.cancel();QAPrivateProp.cancel()
       end
       if (run.completed or run.cancelled) and not QAPrivateOutfit.busy() and not QAPrivateProp.busy() then run=nil end
    end
    Wait(250)
 end
end)
AddEventHandler('onClientResourceStop',function(n)
 if n==GetCurrentResourceName() then
   QAPrivateOutfit.cancel();QAPrivateProp.cancel()
   if run then log('Private resource stopping; restore is not guaranteed. Discard disposable profile and scene.') end
 end
end)
