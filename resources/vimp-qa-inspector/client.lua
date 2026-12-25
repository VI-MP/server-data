-- QA inspector. Selection prepares an authorized LOCAL fixture only; network tests always require an explicit start.
local E='vimp-qa-inspector:'
local active, awaiting, grantUntil, sessionSeq, stateRev = nil,nil,nil,0,0
local catalogue, byId=QAInspectorCatalog,{}
local volunteered=false
local invitation,lastOffer=nil,0
local releaseFixture
local suite, resumeSuite
local hostSeq=0
local cameraSeq=0
local hostTerminal={PASS=true,FAIL=true,BLOCKED=true,INCONCLUSIVE=true,ABORTED=true}
local function hostBusy(s)return s and s.host and s.host.status=='RUNNING' end
local function cancelHost(s)
    if hostBusy(s) then
        if s.host.sent then TriggerServerEvent(E..'headlessCancel',s.host.case,s.host.rev,s.host.tag) end
        s.host.status='ABORTED'
    end
end
for i,v in ipairs(catalogue) do byId[v.id]=i end
local function elapsed(a,b) return (a-b)&0xffffffff end
local function now() return GetGameTimer() end
local function available(names)
    for _,n in ipairs(names) do if type(_ENV[n])~='function' then return false,n end end
    return true
end
local function publish()
    local s=active;if not s then return end
    SendNUIMessage({type='qa:state',token=s.token,rev=s.rev,caseId=s.id,index=byId[s.id],total=#catalogue,
        targetMode=s.targetMode,qaProfile=grantUntil and grantUntil.mode or nil,publicObserver=grantUntil and grantUntil.mode=='public-observer' or false,camera=s.cam and s.target and (s.rendered and 'tracking' or 'starting') or 'unavailable',
        fixtureStage=s.fixtureStage,status=s.report.status,runId=s.report.runId,metrics=s.report.metrics,canRun=s.canRun==true,
        message=s.message,zoom=s.orbit.radius,canReplay=s.localAdapter==true,canPrepareCurrent=s.reprepare==true and not hostBusy(s) and not (suite and suite.running),
        suiteAllowed=grantUntil and grantUntil.mode=='local-visual' or false,suite=suite and QASuite.summary(suite) or nil,resumeSuite=grantUntil and grantUntil.mode=='local-visual' and resumeSuite and QASuite.summary(resumeSuite) or nil,
        hostAvailable=grantUntil and grantUntil.headless and grantUntil.headless[s.id]==true or false,
        hostSupported=grantUntil and grantUntil.headless~=nil or false,host=s.host and {status=s.host.status,nonce=s.host.nonce,awaitingSelection=s.host.status=='RUNNING' and not s.host.sent,completeServer=s.host.completeServer==true} or nil})
end
local function printReason(msg) print('[qa-inspector] '..msg) end
-- VI:MP wraps its pause hook as IsPauseMenuActive (CLIENT-API.md).
-- Do not attempt to close or override the game's menu.
local function gameplayAvailable()
    if type(IsPauseMenuActive)~='function' then return false end
    local ok,paused=pcall(IsPauseMenuActive)
    if not ok or paused~=false then return false end
    if type(VimpIsLoadingScreenShown)=='function' then
        local valid,loading=pcall(VimpIsLoadingScreenShown)
        if not valid or loading~=false then return false end
    end
    return true
end
local function cameraClose(s)
    if not s or not s.cam then return end
    local c=s.cam;s.cam=nil
    local good,rendering=pcall(IsCamRendering,c)
    -- RenderScriptCams is global; never turn off another resource's camera.
    local gameplayOk,gameplay=pcall(IsGameplayCamRendering)
    if (good and rendering==true) or (s.requested and not s.rendered and gameplayOk and gameplay==true) then pcall(RenderScriptCams,false,false,0,true,false,0) end
    pcall(SetCamActive,c,false)
    pcall(DestroyCam,c,false)
end
local function dismissOffer()
    if not invitation then return end
    local id=invitation.id;invitation=nil
    pcall(SendNUIMessage,{type='qa:offer-close',id=id})
    pcall(SetNuiFocusKeepInput,false);pcall(SetNuiFocus,false,false)
end
local function close(reason)
    dismissOffer()
    local s=active;cancelHost(s);if type(QASnapshot)=='table' then QASnapshot.cancel() end;active=nil;awaiting=nil
    if suite and suite.running then QASuite.stop(suite,now(),reason or "Inspector closed.");pcall(SendNUIMessage,{type="qa:suite-result",token=s and s.token,result=suite.results[#suite.results],summary=QASuite.summary(suite)}) end
    if suite and suite.phase=='STOPPED' and suite.ids[suite.index] then resumeSuite=suite end
    suite=nil
    if releaseFixture then releaseFixture() end
    if type(QAAppearance)=='table' and type(QAAppearance.cancel)=='function' then pcall(QAAppearance.cancel) end
    if not s then return end
    cameraClose(s)
    if s.focus then
        -- NUI focus is resource-scoped in the VI:MP transport. Stop only our page.
        pcall(SetNuiFocusKeepInput,false);pcall(SetNuiFocus,false,false)
    end
    pcall(SendNUIMessage,{type='qa:close',token=s.token,reason=reason})
    if reason then printReason(reason) end
end
local function pedValid(p)
    return type(p)=='number' and p>0 and p%1==0 and p<=2147483647 and DoesEntityExist(p)==true and IsEntityAPed(p)==true
end
local function ownedObject(s,h)
    if not s or not s.appearanceObject or s.appearanceObject.handle~=h or type(h)~='number' or h<=0 or h%1~=0 then return false end
    local ok,valid=pcall(function() return DoesEntityExist(h)==true and IsEntityAnObject(h)==true and NetworkGetEntityIsNetworked(h)==false and GetEntityModel(h)==s.appearanceObject.model end)
    return ok and valid==true
end
local function targetValid(s,h) return pedValid(h) or ownedObject(s,h) end
local function snapshotVisible(s)
    if not s or s.targetMode~='fixture' or not s.target or not s.cam or not s.rendered then return false end
    local ok,visible=pcall(function()
        return targetValid(s,s.target) and IsCamRendering(s.cam)==true and IsEntityOnScreen(s.target)==true
            and IsEntityVisible(s.target)==true and GetEntityAlpha(s.target)>0
    end)
    return ok and visible==true
end
local function pose(s)
    if not s.target or not targetValid(s,s.target) then return false end
    local pos=GetEntityCoords(s.target,false)
    if not pos then return false end
    local p,t=QAOrbit.pose(s.orbit,pos.x,pos.y,pos.z)
    if not p then return false end
    SetCamCoord(s.cam,vector3(p.x,p.y,p.z),false)
    PointCamAtCoord(s.cam,vector3(t.x,t.y,t.z))
    return true
end
local function cameraOpen(s)
    if not targetValid(s,s.target) then return false,'Target actor unavailable.' end
    if IsGameplayCamRendering()~=true then return false,'Another camera is active; inspector did not take it.' end
    local c=CreateCamera(GetHashKey('DEFAULT_SCRIPTED_CAMERA'),false)
    if type(c)~='number' or c<=0 or c%1~=0 or c>2147483647 then return false,'Camera creation failed.' end
    cameraSeq=cameraSeq+1;s.cameraGeneration=cameraSeq
    s.cam=c;s.rendered=false;s.requested=false;s.started=now()
    if not DoesCamExist(c) or not pose(s) then cameraClose(s);return false,'Camera pose unavailable.' end
    SetCamFov(c,48.0);SetCamActive(c,true);s.requested=true
    RenderScriptCams(true,false,0,true,false,0)
    return true
end
local function setTarget(s,handle,mode)
    if not targetValid(s,handle) then return false,'Target must be a live ped or explicitly owned local fixture.' end
    -- While tracking the same camera we only update the target; no global render toggles per selection.
    s.target=handle;s.targetMode=mode;s.waitSince=nil
    if not s.cam then
        local ok,success,why=pcall(cameraOpen,s)
        if not ok or not success then cameraClose(s);return false,ok and why or 'Camera native failed.' end
    end
    return true
end
local function currentAllowed(s) return grantUntil and elapsed(now(),grantUntil.start)<grantUntil.duration and s==active end
local function open()
    if active then return end
    if not gameplayAvailable() then printReason('Close the game pause menu/loading screen before opening QA.');return end
    local ok,n=available({'CreateCamera','DoesCamExist','DoesEntityExist','IsEntityAPed','GetEntityCoords','GetGameTimer','IsCamRendering',
        'IsGameplayCamRendering','PointCamAtCoord','RenderScriptCams','SetCamActive','SetCamCoord','SetCamFov','DestroyCam',
        'GetHashKey','vector3','PlayerPedId','SetNuiFocus','SetNuiFocusKeepInput','IsNuiFocused','SendNUIMessage','GetInvokingResource'})
    if not ok then printReason('BLOCKED: missing capability '..n);return end
    if IsNuiFocused() then printReason('Other NUI page holds focus; close it first.');return end
    if IsGameplayCamRendering()~=true then printReason('Another camera is active.');return end
    sessionSeq=sessionSeq+1;stateRev=stateRev+1
    local nextCase=grantUntil and grantUntil.mode=='local-visual' and resumeSuite and resumeSuite.combined and resumeSuite.ids[resumeSuite.index]
    local s={token=sessionSeq,rev=stateRev,id=nextCase or catalogue[1].id,orbit=QAOrbit.new(),report={status='NOT_RUN',runId='',metrics={}},
        targetMode='preview',canRun=false,focus=false,reprepare=nextCase~=nil and nextCase~=false,message='Local ped preview only. No QA runner attached; changing case does not execute it.'}
    active=s
    local worked,success,why=pcall(setTarget,s,PlayerPedId(),'preview')
    if not worked or not success then close(worked and why or 'Camera setup failed.');return end
    local focusOk=pcall(function() s.focus=true;SetNuiFocusKeepInput(false);SetNuiFocus(true,true) end)
    if not focusOk then close('NUI focus failed.');return end
    publish()
    if not nextCase then TriggerEvent(E..'selected',s.id,s.rev) end -- no implicit repeat of pending checkpoint case.
    TriggerServerEvent(E..'caseRequest',s.id,s.rev)
end
RegisterCommand('qa_inspect',function()
    if active then close('Inspector closed.');return end
    dismissOffer();awaiting=now();TriggerServerEvent(E..'request')
end,false)
RegisterNetEvent(E..'permission',function(ok,remaining,mode,discoverProps,longSuite,headlessIds)
    if ok~=true then dismissOffer();grantUntil=nil;if active then close('QA permission revoked.') else awaiting=nil;printReason('Not authorized. Ask the lab console to grant access.') end;return end
    local limit=mode=='local-visual' and longSuite==true and 14400000 or 900000
    if not awaiting or elapsed(now(),awaiting)>5000 or type(remaining)~='number' or remaining~=remaining or remaining<=0 or remaining>limit then return end
    awaiting=nil;grantUntil={start=now(),duration=remaining,mode=mode,discoverProps=mode=='local-visual' and discoverProps==true,longSuite=mode=='local-visual' and longSuite==true}
    if grantUntil.longSuite and type(headlessIds)=='table' and #headlessIds>0 and #headlessIds<=#catalogue then
        local ids={};local valid=true;for _,id in ipairs(headlessIds) do if type(id)~='string' or not byId[id] or ids[id] then valid=false;break end;ids[id]=true end
        if valid then grantUntil.headless=ids end
    end
    open()
end)
RegisterNetEvent(E..'offer',function(id,remaining)
    if active or awaiting or invitation or type(id)~='number' or id%1~=0 or id<=lastOffer or
        type(remaining)~='number' or remaining<1000 or remaining>120000 or remaining~=remaining then return end
    if not gameplayAvailable() then printReason('Invite deferred: close pause/loading screen and request a new offer.');return end
    if type(IsNuiFocused)~='function' or type(IsGameplayCamRendering)~='function' or IsNuiFocused() or IsGameplayCamRendering()~=true then return end
    lastOffer=id;invitation={id=id,at=now(),duration=remaining}
    local ok=pcall(function() SetNuiFocusKeepInput(false);SetNuiFocus(true,true);SendNUIMessage({type='qa:offer',id=id}) end)
    if not ok then dismissOffer() end
end)
local function same(d,s,revRequired)
    return type(d)=='table' and s and currentAllowed(s) and not s.pausedForGuide and d.token==s.token and (not revRequired or d.rev==s.rev)
end
RegisterCommand('qa_resume',function()
    local s=active
    if not s or not s.pausedForGuide or not currentAllowed(s) then return end
    if not gameplayAvailable() or IsNuiFocused() or IsGameplayCamRendering()~=true then printReason('Close the game pause/loading screen or other UI/camera before resuming QA.');return end
    local ok=pcall(function()SetNuiFocusKeepInput(false);SetNuiFocus(true,true)end)
    if not ok then close('Guide resume focus failed.');return end
    s.focus=true;s.pausedForGuide=false;s.message='Guided QA resumed; no automatic network result.'
    pcall(SendNUIMessage,{type='qa:guide-resume',token=s.token,rev=s.rev});publish()
end,false)
local function response(cb,ok,reason,extra) cb({ok=ok,reason=reason,zoom=extra and extra.zoom or nil}) end
local function register(name,fn)
    RegisterNUICallback(name,function(d,cb)
        local ok,accepted,why,extra=pcall(fn,d)
        if ok then response(cb,accepted==true,why,extra) else response(cb,false,'Inspector callback failed');close('NUI callback failure.') end
    end)
end
register('qaOffer',function(d)
    if type(d)~='table' or not invitation or d.id~=invitation.id or elapsed(now(),invitation.at)>=invitation.duration or type(d.accept)~='boolean' then return false,'Invite expired' end
    dismissOffer()
    printReason(d.accept and 'Offer accepted; requesting authorization.' or 'Offer declined.')
    if d.accept then awaiting=now();TriggerServerEvent(E..'request') end
    return true
end)
register('qaReady',function(d)
    if active then
        publish()
        if suite and grantUntil and grantUntil.mode=='local-visual' then
            pcall(SendNUIMessage,{type='qa:suite-snapshot',token=active.token,summary=QASuite.summary(suite),results=suite.results})
        end
    end
    return true
end)
register('qaMediaAck',function(d)
    local roleRemote=active and active.id=='QA.EXT.TRAINER.UI.ROLE' and grantUntil and grantUntil.mode=='remote-visual'
    if type(QAMedia)~='table' or not same(d,active,true) or not grantUntil or (grantUntil.mode~='local-visual' and not roleRemote) then return false,'Private authorized probe required' end
    return QAMedia.ack(d)
end)
register('qaSnapshotAck',function(d)
    if type(QASnapshot)~='table' or not same(d,active,true) or not grantUntil or grantUntil.mode~='local-visual'
        or not suite or not suite.running or suite.snapshotConsent~=true or not suite.snapshotPending then return false,'Snapshot scope expired' end
    return QASnapshot.ack(d)
end)
register('qaClose',function(d) if not same(d,active,false) then return false,'Stale session' end;close();return true end)
local function selectCase(s,id,force,headlessOnly)
    if id==s.id and not force then return true end
    cancelHost(s);if type(QASnapshot)=='table' then QASnapshot.cancel() end;s.host=nil;s.hostAccepted=nil;s.reprepare=false;s.headlessOnly=headlessOnly==true
    if type(QAAppearance)=='table' and type(QAAppearance.cancel)=='function' then pcall(QAAppearance.cancel) end
    stateRev=stateRev+1;s.id=id;s.rev=stateRev;s.canRun=false;s.localAdapter=false;s.fixtureStage=nil;s.report={status='NOT_RUN',runId='',metrics={}}
    -- Do not keep displaying prior case's real actor after navigating.
    s.boundActor=nil;s.boundHandle=nil;s.viewerPerf=nil;s.viewerPerfDone=nil
    if s.targetMode=='case' or s.targetMode=='bound' or s.targetMode=='fixture' or s.targetMode=='awaiting' then s.target=nil;s.targetMode='awaiting';s.waitSince=now();s.message='Waiting for the selected case actor.'
    else s.message='Local ped preview only. No QA runner attached.' end
    if s.headlessOnly then
        if releaseFixture then releaseFixture() end;cameraClose(s);s.target=nil;s.targetMode='awaiting';s.message='Host protocol test only; no visual result.'
    end
    publish();if not s.headlessOnly then TriggerEvent(E..'selected',s.id,s.rev) end;TriggerServerEvent(E..'caseRequest',s.id,s.rev);return true
end
register('qaSelect',function(d)
    local s=active;if not same(d,s,true) or type(d.id)~='string' or not byId[d.id] then return false,'Invalid selection' end
    if suite and suite.running then return false,'Stop automatic suite before changing case.' end
    return selectCase(s,d.id,d.id==s.id and s.reprepare==true and not hostBusy(s))
end)
local function dispatchAccepted(s)
    local h=s and s.host
    if not h or h.sent or not hostBusy(s) or not currentAllowed(s) or s.hostAccepted~=h.rev
        or s.id~=h.case or s.rev~=h.rev or not grantUntil.headless or grantUntil.headless[h.case]~=true then return false end
    h.sent=true;h.at=now();h.pulse=h.at
    s.message='Headless protocol test requested; no game-native/visual certification.'
    publish();TriggerServerEvent(E..'headlessStart',h.case,h.rev,h.tag);return true
end
RegisterNetEvent(E..'caseAccepted',function(case,rev)
    local s=active
    if not s or not currentAllowed(s) or grantUntil.mode~='local-visual' or not grantUntil.headless
        or grantUntil.headless[case]~=true or s.id~=case or s.rev~=rev then return end
    s.hostAccepted=rev;dispatchAccepted(s)
end)
local function startHost(s)
    if not currentAllowed(s) or not grantUntil.headless or not grantUntil.headless[s.id] or hostBusy(s) then return false,'Private host bridge or recipe unavailable.' end
    hostSeq=hostSeq+1;if hostSeq>2147483647 then return false,'Host request sequence exhausted; reconnect.' end
    -- The observer is NOT part of the disposable test server; release scene and camera.
    if type(QASnapshot)=='table' then QASnapshot.cancel() end
    if releaseFixture then releaseFixture() end
    if type(QAAppearance)=='table' and type(QAAppearance.cancel)=='function' then pcall(QAAppearance.cancel) end
    cameraClose(s);s.target=nil;s.targetMode='awaiting';s.boundActor=nil;s.boundHandle=nil;s.canRun=false;s.localAdapter=false;s.fixtureStage=nil
    s.headlessOnly=true;s.reprepare=true
    s.host={case=s.id,rev=s.rev,tag=hostSeq,status='RUNNING',at=now(),pulse=now(),selectionAt=now(),selectionRetry=now(),sent=false}
    s.report={status='NOT_RUN',runId='',metrics={}};s.message='Waiting for server to accept the exact selected case/revision.'
    publish();dispatchAccepted(s);return true
end
RegisterNetEvent(E..'headlessUpdate',function(case,rev,tag,status,nonce,completeServer)
    local s=active;local h=s and s.host
    if not s or not currentAllowed(s) or not h or not h.sent or h.status~='RUNNING' or h.case~=case or h.rev~=rev or h.tag~=tag or s.rev~=rev or s.id~=case then return end
    if status~='RUNNING' and not hostTerminal[status] then return end
    local validNonce=type(nonce)=='string' and #nonce==32 and nonce:match('^[0-9a-f]+$')~=nil
    if not validNonce and not (status=='BLOCKED' and nonce=='') then return end
    if h.nonce and h.nonce~=nonce then return end
    h.completeServer=completeServer==true and (case=='EXT.SRV.D04' or case=='EXT.SRV.D06') and grantUntil.headless and grantUntil.headless[case]==true
        and validNonce and h.nonce==nonce and (status=='PASS' or status=='FAIL') or false
    h.status=status;h.nonce=validNonce and nonce or nil;publish()
end)
register('qaHostStart',function(d)
    local s=active;if not same(d,s,true) or suite and suite.running then return false,'Stop the automatic suite first.' end
    return startHost(s)
end)
register('qaHostCancel',function(d)
    local s=active;if not same(d,s,true) or not hostBusy(s) or suite and suite.running then return false,'No manual headless run.' end
    cancelHost(s);publish();return true
end)
local function suiteReport()
    pcall(SendNUIMessage,{type='qa:suite-result',token=active and active.token,result=suite.results[#suite.results],summary=QASuite.summary(suite)})
    publish()
end
register('qaSuiteStart',function(d)
    local s=active
    if not same(d,s,true) or not grantUntil or grantUntil.mode~='local-visual' or type(QASuite)~='table' then return false,'Private local QA grant required.' end
    if suite and suite.running or hostBusy(s) then return false,'Suite or host job already running.' end
    local remaining=grantUntil.duration-elapsed(now(),grantUntil.start)
    if remaining<3000 then return false,'Renew the private lab grant.' end
    local ids={}
    local combined=d.scope=='combined' or d.scope=='combined_remaining' or d.scope=='combined_group'
    local headless=d.scope=='headless' or d.scope=='headless_remaining' or d.scope=='headless_group'
    if d.scope~='all' and d.scope~='remaining' and d.scope~='group' and not headless and not combined then return false,'Invalid suite scope.' end
    if headless and not grantUntil.headless then return false,'Explicit private host bridge is required.' end
    local from=(d.scope=='remaining' or d.scope=='headless_remaining' or d.scope=='combined_remaining') and byId[s.id] or 1
    local group=catalogue[byId[s.id]].group
    local byGroup=d.scope=='group' or d.scope=='headless_group' or d.scope=='combined_group'
    for i=from,#catalogue do local c=catalogue[i];if (not byGroup or c.group==group) and (not headless or grantUntil.headless[c.id]) then ids[#ids+1]=c.id end end
    if #ids==0 then return false,'No recipes in this scope.' end
    -- A full 421-case run must fit even if every case reaches its deadline.
    if not headless and not combined and #ids*(d.snapshotConsent==true and 32000 or 26000)+1000>remaining then return false,'Not enough grant time for this scope. In a private lab, use qa_inspector grant-suite <id> and reopen.' end
    resumeSuite=nil
    suite=QASuite.new(ids,now(),{limit=remaining-1000,headless=headless,combined=combined,hostIds=grantUntil.headless,hostEnabled=grantUntil.headless~=nil,timeout=headless and 950000 or nil});suite.scope=d.scope;suite.captureConsent=not headless and d.captureConsent==true;suite.snapshotConsent=not headless and d.snapshotConsent==true;suiteReport();return true
end)
register('qaSuiteResume',function(d)
    local s=active
    if not same(d,s,true) or not grantUntil or grantUntil.mode~='local-visual' or suite and suite.running or hostBusy(s) then return false,'Private local QA grant required.' end
    local old=resumeSuite or suite
    local remaining=grantUntil.duration-elapsed(now(),grantUntil.start)
    if not old or old.phase~='STOPPED' or not old.ids[old.index] or remaining<3000 then return false,'No resumable suite with fresh grant.' end
    if old.headless and not grantUntil.headless then return false,'Private host bridge required for headless resume.' end
    if not QASuite.resume(old,now(),{limit=remaining-1000,hostIds=grantUntil.headless,hostEnabled=grantUntil.headless~=nil,captureConsent=d.captureConsent==true,snapshotConsent=d.snapshotConsent==true}) then return false,'Unable to resume suite.' end
    suite=old;resumeSuite=nil
    pcall(SendNUIMessage,{type='qa:suite-snapshot',token=s.token,summary=QASuite.summary(suite),results=suite.results})
    publish();return true
end)
register('qaSuiteStop',function(d)
    local s=active
    if not same(d,s,false) or not suite or not suite.running then return false,'No suite running.' end
    cancelHost(s);if type(QASnapshot)=='table' then QASnapshot.cancel() end;QASuite.stop(suite,now(),'Operator stopped suite.');resumeSuite=suite.ids[suite.index] and suite or nil;if releaseFixture then releaseFixture() end
    if type(QAAppearance)=='table' and type(QAAppearance.cancel)=='function' then pcall(QAAppearance.cancel) end
    cameraClose(s);s.target=nil;s.targetMode='awaiting';s.canRun=false;s.localAdapter=false;s.fixtureStage='BLOCKED'
    s.report={status='ABORTED',runId='',metrics={}};s.reprepare=true;s.message='Automatic suite stopped; fixtures released.'
    suiteReport();return true
end)
register('qaGuideControl',function(d)
    if suite and suite.running then return false,'Stop automatic suite first.' end
    local s=active
    if hostBusy(s) or not same(d,s,true) or not grantUntil or grantUntil.mode=='public-observer' or s.targetMode=='bound' or s.targetMode=='case' then return false,'Guided gameplay requires a private lab and no bound actor.' end
    if releaseFixture then releaseFixture() end
    if type(QAAppearance)=='table' and type(QAAppearance.cancel)=='function' then pcall(QAAppearance.cancel) end
    s.pausedForGuide=true;s.localAdapter=false;s.target=nil;s.targetMode='awaiting';s.boundActor=nil;s.boundHandle=nil;s.canRun=false;s.fixtureStage=nil
    cameraClose(s)
    pcall(SetNuiFocusKeepInput,false);pcall(SetNuiFocus,false,false);s.focus=false
    pcall(SendNUIMessage,{type='qa:guide-suspend',token=s.token,rev=s.rev})
    printReason('Guided QA: return with /qa_resume when done.')
    return true
end)
register('qaReplay',function(d)
    if suite and suite.running then return false,'Stop automatic suite first.' end
    local s=active
    if not same(d,s,true) or not s.localAdapter or s.targetMode=='bound' or s.targetMode=='case' then return false,'Local replay unavailable' end
    if type(QAAppearance)=='table' and type(QAAppearance.cancel)=='function' then pcall(QAAppearance.cancel) end
    if releaseFixture then releaseFixture() end
    stateRev=stateRev+1;s.rev=stateRev;s.hostAccepted=nil;s.reprepare=false;s.fixtureStage=nil;s.canRun=false;s.report={status='NOT_RUN',runId='',metrics={}}
    s.target=nil;s.targetMode='awaiting';s.waitSince=now();s.message='Replaying local fixture.'
    publish();TriggerEvent(E..'selected',s.id,s.rev);TriggerServerEvent(E..'caseRequest',s.id,s.rev);return true
end)
register('qaOrbit',function(d)
    local s=active;if not same(d,s,true) or s.viewerPerf or not s.cam or not s.target then return false,'Camera unavailable' end
    if not QAOrbit.adjust(s.orbit,d.dx,d.dy,d.dz) then return false,'Invalid orbit delta' end
    return true,nil,{zoom=s.orbit.radius}
end)
register('qaReset',function(d)
    local s=active;if not same(d,s,true) or s.viewerPerf then return false,'Invalid session or receiver timing active' end
    s.orbit=QAOrbit.new();publish();return true
end)
register('qaPreview',function(d)
    if suite and suite.running then return false,'Stop automatic suite first.' end
    local s=active;if hostBusy(s) or not same(d,s,true) then return false,'Invalid session' end
    -- Explicitly select local player preview and cancel any preparation.
    if releaseFixture then releaseFixture() end;if type(QAAppearance)=='table' and type(QAAppearance.cancel)=='function' then pcall(QAAppearance.cancel) end;s.fixtureStage=nil
    s.canRun=false;s.reprepare=true;s.boundActor=nil;s.boundHandle=nil;s.viewerPerf=nil;s.viewerPerfDone=true;s.report={status='NOT_RUN',runId='',metrics={}}
    local ok,why=setTarget(s,PlayerPedId(),'preview');s.message=ok and 'Local ped preview only.' or why;publish();return ok,why
end)
register('qaRun',function(d)
    if suite and suite.running then return false,'Stop automatic suite first.' end
    local s=active;if hostBusy(s) or not same(d,s,true) or not s.canRun then return false,'QA runner unavailable' end
    s.canRun=false;s.message='Run requested; awaiting QA runner confirmation.';publish()
    TriggerEvent(E..'runRequested',s.id,s.rev) -- core MUST recheck operator, participants, capability and lab.
    return true
end)
-- Future vimp-qa core: only the named resource may supply a case actor or real report.
RegisterCommand('qa_observe_me',function() volunteered=not volunteered;TriggerServerEvent(E..'volunteer',volunteered);printReason(volunteered and 'Requested voluntary local QA observation (up to 15 minutes if allowed).' or 'Observation consent withdrawn.') end,false)
local function resolveActor(id)
    local ok=available({'GetPlayerFromServerId','GetPlayerServerId','GetPlayerPed'})
    if not ok then return nil end
    local idx=GetPlayerFromServerId(id)
    if type(idx)~='number' or idx<0 or GetPlayerServerId(idx)~=id then return nil end
    local handle=GetPlayerPed(idx)
    if pedValid(handle) then
        if grantUntil and grantUntil.mode=='public-observer' then
            local viewer=PlayerPedId()
            if viewer==handle or not pedValid(viewer) then return nil end
            local p,q=GetEntityCoords(viewer,false),GetEntityCoords(handle,false)
            if not p or not q then return nil end
            local x,y,z=p.x-q.x,p.y-q.y,p.z-q.z;local d=x*x+y*y+z*z
            if d~=d or d>225 then return nil end
        end
        return handle
    end
end
-- Private viewer observation: measure only from the authorized bind receipt,
-- not the server send, network spawn event or first rendered pixel. No model
-- request, stream/focus/culling change, screenshot or actor mutation occurs.
local viewerCase='QA.PERF.VIEWER'
local function finishViewer(s,status,message)
    local v=s.viewerPerf;s.viewerPerf=nil;s.viewerPerfDone=true;s.canRun=false
    local metrics={}
    if v then
        metrics={{label='Initially resident at bind',value=tostring(v.initial),unit=''},
            {label='Profile',value='no prefill requested',unit=''},
            {label='Bind to model resident',value=v.resident or 'not observed',unit=v.resident and 'ms' or ''},
            {label='Bind to actor resolved',value=v.resolved or 'not observed',unit=v.resolved and 'ms' or ''},
            {label='Bind to visibility flags',value=v.visible or 'not observed',unit=v.visible and 'ms' or ''},
            {label='Consecutive flag samples',value=v.samples or 0,unit=''}}
    end
    s.report={status=status,runId='',metrics=metrics};s.message=message
    if status~='INCONCLUSIVE' then cameraClose(s);s.boundActor=nil;s.boundHandle=nil;s.target=nil;s.targetMode='awaiting' end
    publish()
end
local function beginViewer(s,actor,key)
    cameraClose(s);s.target=nil;s.targetMode='awaiting';s.boundActor=nil;s.boundHandle=nil
    if releaseFixture then releaseFixture() end
    local mode=grantUntil and grantUntil.mode
    if mode~='local-visual' and mode~='remote-visual' then return end
    local k=type(key)=='string' and #key==18 and key:match('^0x[0-9A-F]+$') and tonumber(key)
    local ok=available({'HasModelLoaded','GetEntityModel','IsEntityVisible','IsEntityOnScreen','GetEntityAlpha'})
    if not ok or math.type(k)~='integer' or k==0 then finishViewer(s,'BLOCKED','Expected exact model or viewer visibility readbacks unavailable.');return end
    local checked,loaded=pcall(HasModelLoaded,k)
    if not checked or type(loaded)~='boolean' then finishViewer(s,'BLOCKED','Model residency readback unavailable.');return end
    s.orbit=QAOrbit.new()
    s.viewerPerf={actor=actor,key=k,initial=loaded,started=now(),resident=loaded and 0 or nil,samples=0,rev=s.rev}
    s.fixtureStage=nil;s.canRun=false;s.report={status='RUNNING',runId='',metrics={}}
    s.message='Timing private receiver from bind; waiting for matching model, actor and visibility flags (no prefill).';publish()
end
local function tickViewer(s)
    local v=s.viewerPerf;if not v then return end
    local dt=elapsed(now(),v.started)
    if s.rev~=v.rev or not currentAllowed(s) or s.pausedForGuide or grantUntil.mode=='public-observer' then finishViewer(s,'ABORTED','Viewer grant or selection changed.');return end
    local ok,reason=pcall(function()
        local loaded=HasModelLoaded(v.key)
        if type(loaded)~='boolean' then error('Model residency unreadable') end
        if loaded and v.resident==nil then v.resident=dt end
        local ped=resolveActor(v.actor)
        if ped and ped==PlayerPedId() then error('Local ped is not a receiver actor') end
        if ped and GetEntityModel(ped)~=v.key then error('Bound actor model differs from exact server identity') end
        if v.actorHandle and ped~=v.actorHandle then error('Bound actor generation left scope before observation ended') end
        if ped and not v.actorHandle then v.actorHandle=ped;v.resolved=dt end
        if ped and loaded and not v.ped then
            v.ped=ped
            local accepted,why=setTarget(s,ped,'bound');if not accepted then error(why or 'Camera failed') end
            s.boundActor=v.actor;s.boundHandle=ped
        end
        if v.ped then
            if not loaded then error('Model residency lost before observation ended') end
            if not s.cam or not DoesCamExist(s.cam) then error('Viewer camera unavailable') end
            if IsCamRendering(s.cam)~=true then
                if s.rendered or elapsed(now(),s.started)>1200 then error('Viewer camera stopped rendering') end
                return
            end
            s.rendered=true
            if not pose(s) then error('Viewer pose unavailable') end
            local visible,onScreen,alpha=IsEntityVisible(ped),IsEntityOnScreen(ped),GetEntityAlpha(ped)
            if type(visible)~='boolean' or type(onScreen)~='boolean' or type(alpha)~='number' or alpha~=alpha or alpha<0 or alpha>255 then error('Viewer visibility flags invalid') end
            if visible and onScreen and alpha>0 then
                if not v.visible then v.visible=dt end
                v.samples=v.samples+1
                if v.samples>=3 and dt-v.visible>=100 then finishViewer(s,'INCONCLUSIVE','Receiver baseline measured from bind to exact model/actor and sustained visibility flags; no prefill comparison, pixel or animation claim.') end
            else v.samples=0;v.visible=nil end
        end
    end)
    if not ok and s.viewerPerf==v then finishViewer(s,'BLOCKED','Viewer baseline blocked: '..tostring(reason):sub(1,120))
    elseif s.viewerPerf==v and dt>=8000 then finishViewer(s,'BLOCKED','Viewer baseline timed out; no visibility evidence assumed.') end
end
RegisterNetEvent(E..'caseActor',function(case,rev,actor,key)
    if suite and suite.running then return end
    local s=active;if not s or s.headlessOnly or hostBusy(s) or s.pausedForGuide or not currentAllowed(s) or case~=s.id or rev~=s.rev or type(actor)~='number' or actor<=0 or actor%1~=0 or s.targetMode=='case' then return end
    if case==viewerCase and grantUntil.mode~='public-observer' then if not s.viewerPerf and not s.viewerPerfDone then beginViewer(s,actor,key) end;return end
    local success,ped=pcall(resolveActor,actor)
    if not success or not ped then s.target=nil;s.targetMode='awaiting';s.waitSince=now();s.message='Assigned QA actor is not streamed in.';publish();return end
    local worked,ok,why=pcall(setTarget,s,ped,'bound')
    if not worked or not ok then cameraClose(s);s.target=nil;s.targetMode='awaiting';s.message=worked and why or 'Actor camera failed.';publish();return end
    if releaseFixture then releaseFixture() end;if type(QAAppearance)=='table' and type(QAAppearance.cancel)=='function' then pcall(QAAppearance.cancel) end
    s.fixtureStage=nil;s.localAdapter=false;s.boundActor=actor;s.boundHandle=ped;s.message='Lab actor bound to this case. Visual observation only; no runner result.';publish()
end)
RegisterNetEvent(E..'actorGone',function(case,actor)
    local s=active;if s and s.id==case and s.viewerPerf and s.viewerPerf.actor==actor then finishViewer(s,'ABORTED','Private actor binding revoked.');return end
    if s and s.id==case and s.boundActor==actor then cameraClose(s);s.boundActor=nil;s.boundHandle=nil;s.target=nil;s.targetMode='awaiting';s.message='Actor binding revoked or actor left scope.';publish() end
end)
local function trusted() return type(GetInvokingResource)=='function' and GetInvokingResource()=='vimp-qa' end
exports('GetSelection',function() if not trusted() or not active or not currentAllowed(active) then return nil end;return active.id,active.rev end)
-- Read-only observation by the trusted core. A local preview is not a case actor.
exports('GetCaseActor',function(id,rev)
    local s=active
    if not trusted() or not s or s.headlessOnly or hostBusy(s) or s.pausedForGuide or not currentAllowed(s) or id~=s.id or rev~=s.rev or s.targetMode~='bound' or not s.boundActor or not s.boundHandle then return nil end
    local ok,ped=pcall(resolveActor,s.boundActor)
    if not ok or ped~=s.boundHandle or not pedValid(ped) or ped==PlayerPedId() then return nil end
    return ped,s.boundActor,grantUntil.mode
end)
-- Private script-camera observation only. This never invokes VimpSpectate,
-- changes routing/culling/focus, or exposes the raw camera handle.
local function boundCameraCase(id,rev)
    local s=active
    if id~='I5' or not trusted() or not s or s.headlessOnly or hostBusy(s) or s.pausedForGuide or not currentAllowed(s)
       or (grantUntil.mode~='local-visual' and grantUntil.mode~='remote-visual') or id~=s.id or rev~=s.rev
       or (suite and suite.running) or s.targetMode~='bound' or not s.boundActor or not s.boundHandle or not s.cam
       or s.target~=s.boundHandle then return nil end
    local ok,ped=pcall(resolveActor,s.boundActor)
    if not ok or ped~=s.boundHandle or not pedValid(ped) or ped==PlayerPedId() then return nil end
    return s,ped
end
local function cameraVector(v)
    if not v or not QAOrbit.finite(v.x) or not QAOrbit.finite(v.y) or not QAOrbit.finite(v.z) then return nil end
    return {x=v.x,y=v.y,z=v.z}
end
exports('GetBoundCameraState',function(id,rev)
    local s,ped=boundCameraCase(id,rev)
    if not s then return nil,'Requires private live bound actor' end
    local ok,n=available({'DoesCamExist','IsCamActive','IsCamRendering','GetCamCoord','GetCamFov','GetEntityCoords'})
    if not ok then return nil,'Missing camera read capability: '..n end
    local good,value=pcall(function()
        if DoesCamExist(s.cam)~=true or IsCamActive(s.cam)~=true or IsCamRendering(s.cam)~=true then return nil end
        local actor=cameraVector(GetEntityCoords(ped,false))
        if not actor then return nil end
        local expected=QAOrbit.pose(s.orbit,actor.x,actor.y,actor.z)
        local actual=cameraVector(GetCamCoord(s.cam));local fov=GetCamFov(s.cam)
        if not actual or not expected or not QAOrbit.finite(fov) then return nil end
        return {generation=s.cameraGeneration,actor=actor,expected=expected,actual=actual,fov=fov}
    end)
    if not good or not value then return nil,'Camera render/pose readback unavailable' end
    return value
end)
-- Finish only the exact camera that this private observation sampled. Returning
-- to gameplay does not revoke permission or modify actor/spectator scope.
exports('FinishBoundCameraObservation',function(id,rev,generation,actor)
    local s=boundCameraCase(id,rev)
    if not s or generation~=s.cameraGeneration or actor~=s.boundActor then return nil,'Observation moved or expired' end
    local c=s.cam
    cameraClose(s)
    s.target=nil;s.targetMode='awaiting';s.boundActor=nil;s.boundHandle=nil;s.canRun=false
    local ok,gone,restored=pcall(function()return DoesCamExist(c)==false,IsGameplayCamRendering()==true end)
    publish()
    return {removed=ok and gone==true,gameplay=ok and restored==true}
end)
exports('SetCaseTarget',function(id,rev,ped)
    if suite and suite.running then return false,'Automatic local suite owns the case' end
    local s=active;if not trusted() or not s or s.headlessOnly or hostBusy(s) or s.pausedForGuide or not currentAllowed(s) or id~=s.id or rev~=s.rev or grantUntil.mode=='public-observer' then return false,'Stale/unauthorized case' end
    local worked,ok,why=pcall(setTarget,s,ped,'case');if not worked or not ok then cameraClose(s);s.target=nil;s.targetMode='awaiting';s.message=worked and why or 'Case camera failed.';publish();return false,s.message end
    s.boundActor=nil;s.boundHandle=nil;s.message='Case actor supplied by QA runner.';publish();return true
end)
local statuses={NOT_RUN=true,RUNNING=true,PASS=true,FAIL=true,BLOCKED=true,INCONCLUSIVE=true,ABORTED=true}
local function cleanText(t,max) if type(t)~='string' then return '' end;return t:sub(1,max) end
exports('SetCaseReport',function(id,rev,r)
    if suite and suite.running then return false end
    local s=active;if not trusted() or not s or s.headlessOnly or hostBusy(s) or s.pausedForGuide or not currentAllowed(s) or id~=s.id or rev~=s.rev or type(r)~='table' or not statuses[r.status] then return false end
    if s.fixtureStage or s.targetMode=='fixture' then return false end -- local fixture never represents an observed network result
    local metrics={}; if type(r.metrics)=='table' then for i=1,math.min(#r.metrics,8) do local v=r.metrics[i]; if type(v)=='table' and (type(v.value)=='string' or QAOrbit.finite(v.value)) then metrics[#metrics+1]={label=cleanText(v.label,48),value=type(v.value)=='string' and cleanText(v.value,80) or v.value,unit=cleanText(v.unit,12)} end end end
    s.report={status=r.status,runId=cleanText(r.runId,48),metrics=metrics};s.canRun=r.canRun==true and r.status~='RUNNING' and (grantUntil.mode~='public-observer' or (s.targetMode=='bound' and s.boundActor~=nil));s.message=cleanText(r.message,220);publish();return true
end)
CreateThread(function()
    while true do
        if invitation and not gameplayAvailable() then dismissOffer() end
        if invitation and elapsed(now(),invitation.at)>=invitation.duration then printReason('Offer expired.');dismissOffer() end
        local s=active
        if s then
            if not currentAllowed(s) then close('QA grant expired.')
            elseif not s.pausedForGuide and not gameplayAvailable() then close('Game pause/loading screen opened; QA released its camera and fixture.')
            elseif s.viewerPerf then tickViewer(s)
            elseif s.cam then
                local ok,keep,why=pcall(function()
                    if not DoesCamExist(s.cam) then return false,'Camera destroyed' end
                    if IsCamRendering(s.cam) then if not s.rendered then s.rendered=true;publish() end
                    elseif s.rendered or elapsed(now(),s.started)>1200 then return false,'Another view took over or camera start timed out' end
                    if not s.target then
                        if s.waitSince and elapsed(now(),s.waitSince)>2000 then cameraClose(s);publish() end
                        return true
                    end
                    if (s.targetMode=='preview' and PlayerPedId()~=s.target) or (s.targetMode=='bound' and resolveActor(s.boundActor)~=s.boundHandle) or not pose(s) then
                        cameraClose(s);s.target=nil;s.targetMode='awaiting';s.message='Actor unavailable; select another case or local preview.';publish()
                    end
                    return true
                end)
                if not ok or not keep then close(why or 'Camera unavailable; released without taking over another view.') end
            end
            if active==s and hostBusy(s) then
                local h=s.host;local t=now()
                if not h.sent then
                    if elapsed(t,h.selectionAt)>=3000 then
                        h.status='BLOCKED';s.message='Host selection acknowledgement timed out; no host test launched.';publish()
                    elseif elapsed(t,h.selectionRetry)>=250 then
                        h.selectionRetry=t;TriggerServerEvent(E..'caseRequest',h.case,h.rev)
                    end
                elseif elapsed(t,h.at)>950000 or not h.nonce and elapsed(t,h.at)>25000 then
                    cancelHost(s);h.status='BLOCKED';publish()
                elseif elapsed(t,h.pulse)>=2000 then
                    h.pulse=t;TriggerServerEvent(E..'headlessPulse',h.case,h.rev,h.tag)
                end
            end
            if active==s and suite and suite.running and grantUntil and grantUntil.mode=='local-visual' then
                local t=now()
                local op,id=QASuite.next(suite,t)
                if suite.snapshotPending and op~='expire' then
                    -- Terminal local stimulus is latched. Snapshot failure cannot overwrite its verdict.
                    local r=suite.snapshotPending;local evidence=QASnapshot.poll()
                    if evidence then
                        suite.snapshotPending=nil
                        if QASuite.record(suite,t,s.id,s.rev,r.status,r.stage,r.message,r.metrics,'local',evidence) then
                            if releaseFixture then releaseFixture() end
                            if type(QAAppearance)=='table' and type(QAAppearance.cancel)=='function' then pcall(QAAppearance.cancel) end
                            if not suite.running then cameraClose(s);s.target=nil;s.targetMode='awaiting';s.localAdapter=false;s.canRun=false;s.reprepare=true end
                            suiteReport()
                        end
                    end
                elseif op=='select' then
                    selectCase(s,id,true,suite.headless);QASuite.selected(suite,id,s.rev,t);suiteReport()
                elseif op=='expire' then
                    QASuite.stop(suite,t,'Grant window ending; renew and resume at the next case.');suiteReport()
                    close('QA suite reached grant limit.')
                elseif op=='host' then
                    -- Local stimulus is terminal and saved. Do not replay it while waiting for the independent host lane.
                    if QASuite.hostStarted(suite,s.id,s.rev,t) then
                        local ok=startHost(s);if not ok then s.host={status='BLOCKED'};publish() end
                    end
                elseif op=='timeout' or op=='host_timeout' then
                    cancelHost(s);QASuite.timeout(suite,t);if releaseFixture then releaseFixture() end
                    if type(QAAppearance)=='table' and type(QAAppearance.cancel)=='function' then pcall(QAAppearance.cancel) end
                    if not suite.running then cameraClose(s);s.target=nil;s.targetMode='awaiting';s.localAdapter=false;s.canRun=false;s.reprepare=true end
                    suiteReport()
                elseif s.id==suite.ids[suite.index] and s.rev==suite.rev and (suite.headless or suite.combined and suite.phase=='WAIT_HOST') then
                    -- The server selection notice precedes the start request; allow it time to arrive.
                    if not s.host and elapsed(t,suite.caseStarted)>=500 then
                        local ok=startHost(s);if not ok then s.host={status='BLOCKED'};publish() end
                    elseif s.host and hostTerminal[s.host.status] then
                        local h=s.host;local status=not suite.combined and not h.completeServer and h.status=='PASS' and 'INCONCLUSIVE' or h.status
                        local metrics={{label='Headless',value=h.status,unit=''},{label='Visual',value='NOT_RUN',unit=''}}
                        if h.completeServer then metrics[#metrics+1]={label='Server full case',value=h.status,unit=''} end
                        if h.nonce then metrics[#metrics+1]={label='Host nonce',value=h.nonce,unit=''} end
                        if QASuite.record(suite,t,s.id,s.rev,status,'HEADLESS',h.completeServer and 'Full verified pure-server case; visual not applicable.' or 'Host protocol/simulator result; visual/network-native behavior NOT_RUN.',metrics,h.completeServer and 'server' or 'headless') then suiteReport() end
                    end
                elseif s.id==suite.ids[suite.index] and s.rev==suite.rev then
                    local r=s.report
                    local status=r.status
                    if s.fixtureStage=='UNIMPLEMENTED' then status='BLOCKED' end
                    local evidence
                    if suite.snapshotConsent==true and QASuite.localReady(suite,t,status,s.fixtureStage) then
                        local eligible=s.localAdapter==true and snapshotVisible(s) and (status=='PASS' or status=='FAIL' or status=='INCONCLUSIVE')
                        if eligible and type(QASnapshot)=='table' then
                            local owner=suite;local case,rev=s.id,s.rev
                            owner.snapshotPending={status=status,stage=s.fixtureStage,message=s.message,metrics=r.metrics}
                            -- No capture after navigation, lost target/camera, expired grant, host handoff or cancellation.
                            QASnapshot.start({token=s.token,rev=rev,caseId=case,current=function()
                                return active==s and suite==owner and owner.running and owner.snapshotConsent==true and owner.snapshotPending~=nil
                                    and currentAllowed(s) and gameplayAvailable() and grantUntil.mode=='local-visual' and s.id==case and s.rev==rev
                                    and snapshotVisible(s)
                            end})
                        else evidence={status='BLOCKED',reason='No confirmed owned local visual fixture or snapshot capability.',visual='NOT_CERTIFIED'} end
                    end
                    if not suite.snapshotPending and QASuite.record(suite,t,s.id,s.rev,status,s.fixtureStage,s.message,r.metrics,'local',evidence) then
                        if releaseFixture then releaseFixture() end
                        if type(QAAppearance)=='table' and type(QAAppearance.cancel)=='function' then pcall(QAAppearance.cancel) end
                        if not suite.running then cameraClose(s);s.target=nil;s.targetMode='awaiting';s.localAdapter=false;s.canRun=false;s.reprepare=true end
                        suiteReport()
                    end
                end
            end
        elseif awaiting and elapsed(now(),awaiting)>5000 then awaiting=nil;printReason('Permission request timed out.') end
        Wait(active and 0 or 125)
    end
end)
AddEventHandler('onClientResourceStop',function(r) if r==GetCurrentResourceName() then close() elseif r=='vimp-qa' and (active or invitation) then close('QA core stopped.') end end)

-- Local visual fixture only: one explicitly owned non-networked ped on nearby ground.
-- No shared entity, player, traffic or resource state is modified.
local previewActor,previewEpoch,sceneRevision,modelClaim=nil,0,nil,nil
local vehicleCleanup=nil
local fixtures={F1='turn',F2='walk-away',F7='jump',L1='model',N5='hands-up'}
-- A non-player ambient model confirmed visible in the tester's own Beta 3 log.
local fixtureModel='0x09F52475B7518AE5'
local fixtureKey=0x09F52475B7518AE5
local function ownFixture(f)
    if not f or not pedValid(f.handle) then return false end
    local ok,localOnly=pcall(function()
        return NetworkGetEntityIsNetworked(f.handle)==false and IsPedAPlayer(f.handle)==false and GetEntityModel(f.handle)==f.model
    end)
    return ok and localOnly==true
end
local function fixtureRenderProbe(f,label)
    if not ownFixture(f) then return nil end
    local ok,v,a,o=pcall(function()return IsEntityVisible(f.handle),GetEntityAlpha(f.handle),IsEntityOnScreen(f.handle) end)
    if not ok then printReason('fixture '..label..' rendering readback unavailable');return nil end
    printReason(('fixture %s model=%s visible=%s alpha=%s onscreen=%s'):format(label,fixtureModel,tostring(v),tostring(a),tostring(o)))
    return v,a,o
end
local function releaseModel(claim)
    if not claim or claim.released then return end
    claim.released=true
    if modelClaim==claim then modelClaim=nil end
    if claim.requested then pcall(SetModelAsNoLongerNeeded,fixtureKey) end
end
releaseFixture=function()
    previewEpoch=previewEpoch+1
    if type(QANextState)=='table' and type(QANextState.cancel)=='function' then pcall(QANextState.cancel) end
    if type(QARuntimeState)=='table' and type(QARuntimeState.cancel)=='function' then pcall(QARuntimeState.cancel) end
    if type(QAMedia)=='table' and type(QAMedia.cancel)=='function' then pcall(QAMedia.cancel) end
    local cleanup=vehicleCleanup;vehicleCleanup=nil;if cleanup then pcall(cleanup) end
    releaseModel(modelClaim)
    local previous=previewActor;previewActor=nil
    if ownFixture(previous) then pcall(DeletePed,previous.handle) end
end
local function fixtureCurrent(s,id,rev,epoch)
    return s==active and not s.pausedForGuide and gameplayAvailable() and currentAllowed(s) and s.id==id and s.rev==rev and previewEpoch==epoch and
        s.targetMode~='bound' and s.targetMode~='case'
end
local function fixtureReport(s,text,stage,status,metrics)
    s.fixtureStage=stage or 'BLOCKED'
    s.canRun=false;s.report={status=status or 'BLOCKED',runId='',metrics=metrics or {}};s.message=text;publish()
end
local function stage(s,phase,text,metrics)
    fixtureReport(s,text,phase,'NOT_RUN',metrics)
end
local function action(f,s,kind)
    if not ownFixture(f) then return false end
    local p=GetEntityCoords(f.handle,false)
    if not p then return false end
    if kind=='turn' then
        f.turn=not f.turn
        TaskTurnPedToFaceCoord(f.handle,vector3(p.x+(f.turn and 4 or -4),p.y,p.z),1500)
    elseif kind=='walk-away' then
        TaskWalkAway(f.handle,PlayerPedId())
    elseif kind=='jump' then
        TaskJump(f.handle,false)
    elseif kind=='hands-up' then
        TaskHandsUp(f.handle,-1,PlayerPedId(),-1,0)
    end
    return true
end
-- Explicit local operator command, never supplied by NUI or a remote event. Approval is tied to this inspector token.
RegisterCommand('qa_state_fixture',function(_,args)
    local s=active
    if type(QARuntimeState)~='table' or not s or not currentAllowed(s) or grantUntil.mode~='local-visual' or type(args)~='table' or #args~=2 then printReason('Private local QA grant and qa_state_fixture door|entity <handle> required.');return end
    local h=tonumber(args[2]);local ctx={mode='local-visual',authorized=true,token=s.token,current=function()return s==active and currentAllowed(s) and grantUntil.mode=='local-visual' end}
    local ok,why=QARuntimeState.register(args[1],h,ctx);printReason(why or (ok and 'Fixture approved.' or 'Fixture blocked.'))
end,false)
AddEventHandler(E..'selected',function(id,rev)
    local s=active
    if not s or not currentAllowed(s) or s.id~=id or s.rev~=rev or sceneRevision==rev then return end
    sceneRevision=rev;releaseFixture()
    s.appearanceObject=nil
    if id==viewerCase then
        if grantUntil.mode=='public-observer' then return end
        if suite and suite.running then fixtureReport(s,'Receiver timing needs a separately bound authorized actor; automatic local suite cannot supply it.','BLOCKED','BLOCKED');return end
        cameraClose(s);s.target=nil;s.targetMode='awaiting';s.canRun=false
        s.report={status='NOT_RUN',runId='',metrics={}};s.message='Bind an authorized lab actor, then reselect this case for receiver timing.';publish();return
    end
    local captureCase=id=='QA.CLIENT.CAPTURE.NATIVE' or id=='QA.CLIENT.CAPTURE.OVERHEAD' or id=='QA.EXT.VISE.CAMERA.PHOTO'
    local captureSuite=suite and suite.running and captureCase and suite or nil
    if captureSuite and captureSuite.captureConsent~=true then
        fixtureReport(s,'Game-only capture not authorized for this run; unattended case not executed.','BLOCKED','BLOCKED');return
    end
    if type(QAMedia)=='table' and QAMedia.supports(id) then
        local roleCase=id=='QA.EXT.TRAINER.UI.ROLE'
        local mode=grantUntil and grantUntil.mode
        local function allowed()return grantUntil and grantUntil.mode==mode and (mode=='local-visual' or (roleCase and mode=='remote-visual')) end
        s.localAdapter=allowed()==true
        cameraClose(s);s.target=nil;s.targetMode='awaiting'
        if not s.localAdapter then fixtureReport(s,'UI/capture probe requires private authorized lab.','BLOCKED','BLOCKED');return end
        stage(s,'PREPARING','Preparing private UI probe; game capture requires explicit per-run or per-case consent.')
        local epoch=previewEpoch
        local ctx={mode=mode,roleOnly=roleCase,authorized=true,token=s.token,rev=rev,
            current=function()return allowed()==true and fixtureCurrent(s,id,rev,epoch)==true end,
            report=function(phase,status,message,metrics)if allowed()==true and fixtureCurrent(s,id,rev,epoch) then fixtureReport(s,message,phase,status,metrics)end end}
        if captureSuite then
            ctx.suiteCaptureAllowed=function()
                return suite==captureSuite and suite.running and suite.captureConsent==true
                    and suite.ids[suite.index]==id and ctx.current()==true
            end
        end
        local ok,accepted,why=pcall(QAMedia.run,id,ctx)
        if fixtureCurrent(s,id,rev,epoch) and (not ok or accepted~=true) then fixtureReport(s,'UI probe blocked: '..(type(why)=='string' and why or 'adapter unavailable.'),'BLOCKED','BLOCKED')end
        return
    end
    if type(QARuntimeState)=='table' and QARuntimeState.supports(id) then
        s.localAdapter=grantUntil and grantUntil.mode=='local-visual'
        cameraClose(s);s.target=nil;s.targetMode='awaiting'
        if not s.localAdapter then fixtureReport(s,'Runtime state probe needs private loopback grant.','BLOCKED','BLOCKED');return end
        stage(s,'PREPARING','Preparing scoped runtime state readback. No remote certification.')
        local epoch=previewEpoch
        local ctx={mode='local-visual',authorized=true,token=s.token,focusRequested=s.focus==true,
            current=function()return grantUntil and grantUntil.mode=='local-visual' and fixtureCurrent(s,id,rev,epoch)==true end,
            report=function(phase,status,message,metrics)if grantUntil and grantUntil.mode=='local-visual' and fixtureCurrent(s,id,rev,epoch) then fixtureReport(s,message,phase,status,metrics)end end}
        local ok,accepted,why=pcall(QARuntimeState.run,id,ctx)
        if fixtureCurrent(s,id,rev,epoch) and (not ok or accepted~=true) then fixtureReport(s,'Runtime state blocked: '..(type(why)=='string' and why or 'adapter unavailable.'),'BLOCKED','BLOCKED')end
        return
    end
    -- Own player/world/resource-local observations only; no fixture handle or key supplied by UI.
    -- Other QANextState routes remain available to an approved private fixture-ledger runner, not case selection.
    if type(QANextState)=='table' and QANextState.inspectorSupports(id) then
        s.localAdapter=grantUntil and grantUntil.mode=='local-visual'
        cameraClose(s);s.target=nil;s.targetMode='awaiting'
        if not s.localAdapter then
            fixtureReport(s,'State readback requires a private loopback lab. Public observation remains read-only.','BLOCKED','BLOCKED')
            return
        end
        stage(s,'PREPARING','Preparing own-player/world state readback. No remote certification.')
        local epoch=previewEpoch
        local ctx={lab=true,authorized=true,scopeVerified=true,
            current=function()return grantUntil and grantUntil.mode=='local-visual' and fixtureCurrent(s,id,rev,epoch)==true end,
            report=function(phase,status,message,metrics)
                if grantUntil and grantUntil.mode=='local-visual' and fixtureCurrent(s,id,rev,epoch) then
                    fixtureReport(s,message,phase,status,metrics)
                end
            end}
        local ok,accepted,why=pcall(QANextState.run,id,ctx)
        if fixtureCurrent(s,id,rev,epoch) and (not ok or accepted~=true) then
            fixtureReport(s,'State readback blocked: '..(type(why)=='string' and why or 'adapter unavailable.'),'BLOCKED','BLOCKED')
        end
        return
    end
    if type(QAVehicleAdapters)=='table' and QAVehicleAdapters.byId[id] then
        s.localAdapter=grantUntil and grantUntil.mode=='local-visual'
        if not s.localAdapter then
            cameraClose(s);s.target=nil;s.targetMode='awaiting'
            fixtureReport(s,'Vehicle/marker/blip fixture requires a private loopback lab. Staging public remains read-only.','BLOCKED','BLOCKED')
            return
        end
        stage(s,'PREPARING','Preparing private lab fixture...')
        local epoch=previewEpoch
        local ctx={
            mode=grantUntil.mode,
            isCurrent=function()return fixtureCurrent(s,id,rev,epoch)end,
            registerCleanup=function(fn)
                if type(fn)~='function' then return end
                if fixtureCurrent(s,id,rev,epoch) then vehicleCleanup=fn else pcall(fn) end
            end,
            track=function(h,kind)
                if not fixtureCurrent(s,id,rev,epoch) or kind~='ped' or not pedValid(h) then return false end
                local ok,result=pcall(setTarget,s,h,'fixture')
                return ok and result==true
            end,
            report=function(message,phase,status,metrics)if fixtureCurrent(s,id,rev,epoch) then fixtureReport(s,message,phase,status,metrics)end end,
            config={allowDriving=grantUntil.longSuite==true}
        }
        CreateThread(function()
            local ok,accepted,why=pcall(QAVehicleAdapters.run,id,ctx)
            if fixtureCurrent(s,id,rev,epoch) and (not ok or accepted==false) then
                local cleanup=vehicleCleanup;vehicleCleanup=nil;if cleanup then pcall(cleanup) end
                cameraClose(s);s.target=nil;s.targetMode='awaiting'
                fixtureReport(s,'Private lab fixture blocked: '..(type(why)=='string' and why or 'adapter failed.'),'BLOCKED','BLOCKED')
            end
        end)
        return
    end
    if type(QAAppearance)=='table' and QAAppearance.supports(id) then
        s.localAdapter=true
        local epoch=previewEpoch
        stage(s,'PREPARING','Preparing model/prop fixture...')
        local ctx={
            current=function()return fixtureCurrent(s,id,rev,epoch)end,
            report=function(phase,status,message,metrics)if fixtureCurrent(s,id,rev,epoch) then fixtureReport(s,message,phase,status,metrics)end end,
            mode=grantUntil and grantUntil.mode,
            allowAmbientPropDiscovery=grantUntil and grantUntil.mode=='local-visual' and grantUntil.discoverProps==true,
            allowPropContact=grantUntil and grantUntil.mode=='local-visual' and grantUntil.longSuite==true,
            track=function(h,kind)
                if not fixtureCurrent(s,id,rev,epoch) or not QAAppearance.isOwned(h,kind) then return false end
                local ok,model=pcall(function()
                    if DoesEntityExist(h)~=true or NetworkGetEntityIsNetworked(h)~=false then return nil end
                    if kind=='ped' and IsEntityAPed(h)==true and IsPedAPlayer(h)==false then return GetEntityModel(h) end
                    if kind=='prop' and IsEntityAnObject(h)==true then return GetEntityModel(h) end
                end)
                if not ok or not model or model==0 then return false end
                if kind=='prop' then s.appearanceObject={handle=h,model=model} end
                local good,result=pcall(setTarget,s,h,'fixture')
                return good and result==true
            end,
            untrack=function(h)
                if s.target==h then cameraClose(s);s.target=nil;s.targetMode='awaiting';s.appearanceObject=nil;publish() end
            end
        }
        local ok,started=pcall(QAAppearance.run,id,ctx)
        if not ok or started~=true then fixtureReport(s,'Model/prop adapter failed to start.','BLOCKED','BLOCKED') end
        return
    end
    local kind=fixtures[id]
    local adapter=(type(QAPlaybackAdapters)=='table' and QAPlaybackAdapters[id]) or (type(QAAppearanceAdapters)=='table' and QAAppearanceAdapters[id])
    if adapter and adapter.privateSequence and grantUntil and grantUntil.mode=='local-visual' then adapter=adapter.privateSequence end
    if adapter and adapter.privateOnly and (not grantUntil or grantUntil.mode~='local-visual') then
        s.localAdapter=false;fixtureReport(s,'This fixture requires a private loopback lab.','BLOCKED','BLOCKED');return
    end
    if adapter then kind=adapter.description or 'local action' end
    if not kind then
        s.localAdapter=false
        if suite and suite.running then
            fixtureReport(s,'No executable local adapter for this case. Requires a case-specific runner.','UNIMPLEMENTED','BLOCKED')
        else
            fixtureReport(s,'This case requires its own execution mode. Open the guide or bind an authorized lab actor.','UNIMPLEMENTED','NOT_RUN')
            s.fixtureStage=nil
        end
        return
    end
    s.localAdapter=true
    stage(s,'PREPARING','Preparing local scene and checking capabilities...')
    local required={'IsPedInAnyVehicle','CreatePed','NetworkGetEntityIsNetworked','IsPedAPlayer','GetEntityModel','DeletePed','GetGroundZFor_3dCoord','IsModelValid','HasModelLoaded','RequestModel','SetModelAsNoLongerNeeded','SetBlockingOfNonTemporaryEvents','SetEntityInvincible','IsEntityVisible','GetEntityAlpha','IsEntityOnScreen','SetEntityVisible','ResetEntityAlpha'}
    if adapter then for _,n in ipairs(adapter.required or {}) do required[#required+1]=n end
    elseif kind=='turn' then required[#required+1]='TaskTurnPedToFaceCoord'
    elseif kind=='walk-away' then required[#required+1]='TaskWalkAway'
    elseif kind=='jump' then required[#required+1]='TaskJump'
    elseif kind=='hands-up' then required[#required+1]='TaskHandsUp' end
    local ok,missing=available(required)
    if not ok then fixtureReport(s,'LOCAL FIXTURE BLOCKED: '..missing);return end
    local epoch=previewEpoch
    CreateThread(function()
        if not fixtureCurrent(s,id,rev,epoch) then return end
        local onFoot,vehicle=pcall(IsPedInAnyVehicle,PlayerPedId(),false)
        if not onFoot or vehicle~=false then fixtureReport(s,'LOCAL FIXTURE BLOCKED: exit the vehicle first.');return end
        local success,p=pcall(GetEntityCoords,PlayerPedId(),false)
        if not success or not p or not QAOrbit.finite(p.x) or not QAOrbit.finite(p.y) or not QAOrbit.finite(p.z) then return end
        -- Only in a clear nearby location chosen by the person opening the inspector.
        local x,y=p.x+3.0,p.y
        local probe,found,z=pcall(GetGroundZFor_3dCoord,x,y,p.z+1.5)
        if not probe or found~=true or not QAOrbit.finite(z) or math.abs(z-p.z)>1.5 then
            fixtureReport(s,'LOCAL FIXTURE BLOCKED: move to a clear flat area and select again.');return
        end
        local totalStart=now()
        stage(s,'LOADING_MODEL','Loading verified ambient model...')
        local claim={requested=false,released=false};modelClaim=claim
        local valid,validModel=pcall(IsModelValid,fixtureKey)
        if not valid or validModel~=true then releaseModel(claim);fixtureReport(s,'MODEL BLOCKED: model validation failed.');return end
        local loadedOk,loaded=pcall(HasModelLoaded,fixtureKey)
        if not loadedOk then releaseModel(claim);fixtureReport(s,'MODEL BLOCKED: load probe failed.');return end
        if loaded~=true then
            local requested=pcall(RequestModel,fixtureKey) -- SDK's second parameter is optional; do not guess its meaning.
            claim.requested=requested
            if not requested then releaseModel(claim);fixtureReport(s,'MODEL BLOCKED: request failed.');return end
            while fixtureCurrent(s,id,rev,epoch) and elapsed(now(),totalStart)<6000 do
                loadedOk,loaded=pcall(HasModelLoaded,fixtureKey)
                if not loadedOk or loaded==true then break end
                Wait(50)
            end
        end
        if not fixtureCurrent(s,id,rev,epoch) then releaseModel(claim);return end
        if not loadedOk or loaded~=true then releaseModel(claim);fixtureReport(s,'MODEL BLOCKED: streaming timed out.');return end
        local measurements={{label='Model ready',value=elapsed(now(),totalStart),unit='ms'}}
        stage(s,'CREATING_ACTOR','Model ready; creating a local actor...',measurements)
        local spawnStart=now()
        local made,h=pcall(CreatePed,4,fixtureModel,x,y,z,0.0,false,false)
        releaseModel(claim)
        measurements[#measurements+1]={label='Create actor',value=elapsed(now(),spawnStart),unit='ms'}
        if not made or not pedValid(h) then if fixtureCurrent(s,id,rev,epoch) then fixtureReport(s,'LOCAL FIXTURE BLOCKED: ped creation failed.') end;return end
        local verified,model=pcall(function()
            if NetworkGetEntityIsNetworked(h)~=false or IsPedAPlayer(h)~=false then return nil end
            return GetEntityModel(h)
        end)
        if not verified or model==nil or model==0 then
            if fixtureCurrent(s,id,rev,epoch) then fixtureReport(s,'LOCAL FIXTURE BLOCKED: non-network identity not confirmed.') end
            return
        end
        local f={handle=h,model=model,at=now()}
        if not fixtureCurrent(s,id,rev,epoch) then if ownFixture(f) then pcall(DeletePed,h) end;return end
        previewActor=f
        pcall(SetBlockingOfNonTemporaryEvents,h,true)
        pcall(SetEntityInvincible,h,true)
        local visible,alpha=fixtureRenderProbe(f,'spawn')
        if visible==false then pcall(SetEntityVisible,h,true) end
        if type(alpha)=='number' and alpha<255 then pcall(ResetEntityAlpha,h) end
        local worked,tracked,why=pcall(setTarget,s,h,'fixture')
        if not worked or not tracked then releaseFixture();fixtureReport(s,'LOCAL FIXTURE BLOCKED: camera unavailable.');return end
        stage(s,'WAITING_RENDER','Actor created; waiting for visibility and camera readback...',measurements)
        local visibilityStart=now()
        local ready=false
        while fixtureCurrent(s,id,rev,epoch) and s.targetMode=='fixture' and ownFixture(f) and elapsed(now(),visibilityStart)<4000 do
            local checked,v,a,o=pcall(function()return IsEntityVisible(h),GetEntityAlpha(h),IsEntityOnScreen(h) end)
            if checked and v==true and a==255 and o==true and s.rendered then ready=true;break end
            Wait(50)
        end
        if not fixtureCurrent(s,id,rev,epoch) or s.targetMode~='fixture' then if previewActor==f then releaseFixture() end;return end
        fixtureRenderProbe(f,'ready-check')
        if not ready then
            cameraClose(s);s.target=nil;s.targetMode='awaiting';releaseFixture()
            fixtureReport(s,'LOCAL FIXTURE BLOCKED: visible/on-screen camera flags did not become ready. Check F8.','BLOCKED','BLOCKED',measurements);return
        end
        measurements[#measurements+1]={label='Visible flags',value=elapsed(now(),visibilityStart),unit='ms'}
        f.at=now()
        local ctx={handle=h,f=f,now=now,own=function() return fixtureCurrent(s,id,rev,epoch) and ownFixture(f) end,anchor={x=p.x,y=p.y,z=p.z},state={},mode=grantUntil and grantUntil.mode}
        local issued,accepted,why,extra=pcall(function()
            if adapter then return adapter.action(ctx) end
            return action(f,s,kind)
        end)
        if not issued or not accepted then
            cameraClose(s);s.target=nil;s.targetMode='awaiting';releaseFixture();fixtureReport(s,'LOCAL FIXTURE BLOCKED: '..(type(why)=='string' and why or 'action call failed.'),'BLOCKED','BLOCKED',measurements);return
        end
        local finiteSequence=adapter and adapter.sequence==true
        local sequenceDone=false
        fixtureReport(s,'LOCAL PED PLAYBACK · '..kind..(kind=='walk-away' and ' (partial locomotion only)' or '')..' · Awaiting human visual review.','PLAYBACK',finiteSequence and 'RUNNING' or 'INCONCLUSIVE',measurements)
        local surveyed=false
        local lastReport=0
        local function merge(extra)
            local out={}
            for i=1,math.min(#measurements,3) do out[#out+1]=measurements[i] end
            if type(extra)=='table' then for i=1,math.min(#extra,8-#out) do
                local item=extra[i];if type(item)=='table' and type(item.label)=='string' and (type(item.value)=='string' or QAOrbit.finite(item.value)) then out[#out+1]=item end
            end end
            return out
        end
        while fixtureCurrent(s,id,rev,epoch) and s.targetMode=='fixture' and ownFixture(f) and previewActor==f do
            -- Fast native flags (jump/fall/get-up) may last less than 250 ms.
            -- Static private adapter interval only, no event/NUI control.
            local period=finiteSequence and not sequenceDone and adapter.tickMs or 250
            if type(period)~='number' or period%1~=0 or period<50 or period>250 then period=250 end
            Wait(period)
            if not fixtureCurrent(s,id,rev,epoch) or s.targetMode~='fixture' or previewActor~=f then break end
            if not surveyed and elapsed(now(),f.at)>500 then
                surveyed=true
                local v,a,o=fixtureRenderProbe(f,'settled')
                if v==false or (type(a)=='number' and a<255) then
                    cameraClose(s);s.target=nil;s.targetMode='awaiting'
                    fixtureReport(s,'LOCAL FIXTURE: ped visibility lost after spawn; inspect F8. No sync result.','BLOCKED','BLOCKED',measurements);break
                elseif o==false then fixtureReport(s,'LOCAL FIXTURE: ped left screen; rotate camera or change case.','PLAYBACK',finiteSequence and 'RUNNING' or 'INCONCLUSIVE',measurements) end
            end
            local a,b=GetEntityCoords(PlayerPedId(),false),GetEntityCoords(f.handle,false)
            if not a or not b or (a.x-b.x)^2+(a.y-b.y)^2+(a.z-b.z)^2>100 then
                cameraClose(s);s.target=nil;s.targetMode='awaiting';fixtureReport(s,'Local ped left 10 m range. Select again.');break
            end
            if adapter and type(adapter.tick)=='function' and not sequenceDone then
                local checked,accepted,reason,values,complete=pcall(adapter.tick,ctx)
                if not checked or accepted==false then
                    cameraClose(s);s.target=nil;s.targetMode='awaiting';fixtureReport(s,'LOCAL FIXTURE BLOCKED: '..(type(reason)=='string' and reason or 'adapter tick failed.'),'BLOCKED','BLOCKED',merge(values));break
                elseif finiteSequence and complete==true then
                    sequenceDone=true
                    fixtureReport(s,'LOCAL · '..(type(reason)=='string' and reason or kind)..' | Sin certificación de red.','READBACK','INCONCLUSIVE',merge(values))
                elseif (type(reason)=='string' or type(values)=='table') and elapsed(now(),lastReport)>=400 then
                    lastReport=now()
                    fixtureReport(s,'LOCAL · '..(type(reason)=='string' and reason or kind)..' | Sin certificación de red.','PLAYBACK',finiteSequence and 'RUNNING' or 'INCONCLUSIVE',merge(values))
                end
            elseif (kind=='turn' or kind=='jump') and elapsed(now(),f.at)>2500 then f.at=now();pcall(action,f,s,kind) end
        end
        if previewActor==f then releaseFixture() end
    end)
end)
