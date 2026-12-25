-- Explicit QA opt-in, private/unlisted server and console-only temporary grants.
local grants, lastRequest, lastCase, volunteers, bindings = {}, {}, {}, {}, {}
local catalogIds={}
for _,c in ipairs(QAInspectorCatalog or {}) do catalogIds[c.id]=true end
local event = 'vimp-qa-inspector:'
local ttl = 15 * 60 * 1000
local suiteTtl = 4 * 60 * 60 * 1000
local offerSeq=0
local function now() return GetGameTimer() end
local function profile()
    if GetConvar('vimp_qa_inspector','0')~='1' then return nil,'vimp_qa_inspector must be 1' end
    local mode=GetConvar('vimp_qa_profile','')
    if mode=='public-observer' then
        if GetConvar('vimp_qa_public_observer','0')~='1' then return nil,'vimp_qa_public_observer must be 1' end
        return mode
    end
    if GetConvar('sv_master','')~='0' then return nil,'sv_master must be 0' end
    if mode=='local-visual' then return mode end
    if mode=='remote-visual' then
        if GetConvar('vimp_qa_remote','0')~='1' then return nil,'vimp_qa_remote must be 1' end
        local password=GetConvar('sv_password','')
        if type(password)~='string' or not password:match('%S') then return nil,'remote QA requires a server join password' end
        return mode
    end
    return nil,'vimp_qa_profile must be local-visual, remote-visual or public-observer'
end
local function enabled() return profile()~=nil end
local function livePlayer(id)
    if not id or id <= 0 or id % 1 ~= 0 then return false end
    for _,v in ipairs(GetPlayers()) do if tonumber(v)==id then return true end end
    return false
end
local function loopback(id)
    if type(GetPlayerEndpoint)~='function' then return false end
    local ok,v=pcall(GetPlayerEndpoint,id)
    return ok and type(v)=='string' and (v=='127.0.0.1' or v=='::1' or v=='[::1]' or v:match('^127%.0%.0%.1:%d+$')~=nil or v:match('^%[::1%]:%d+$')~=nil)
end
local function eligible(id)
    local mode=profile()
    return mode~=nil and livePlayer(id) and (mode~='local-visual' or loopback(id))
end
-- Extra opt-in never follows an ordinary inspector grant. The whole lab must
-- stay unlisted, loopback-only and explicitly configured for discovery.
local function suitePolicy()
    if profile()~='local-visual' or GetConvar('vimp_qa_automatic_suite','0')~='1' then return false end
    for _,v in ipairs(GetPlayers()) do if not loopback(tonumber(v)) then return false end end
    return true
end
local function discoveryPolicy()
    if profile()~='local-visual' or GetConvar('vimp_qa_ambient_prop_discovery','0')~='1' then return false end
    for _,v in ipairs(GetPlayers()) do if not loopback(tonumber(v)) then return false end end
    return true
end
local removeActor
local hostBridge
local function revoke(id)
    if hostBridge then hostBridge:revoke(id) end
    grants[id]=nil;lastRequest[id]=nil;lastCase[id]=nil;bindings[id]=nil
    if removeActor then removeActor(id) end
    if livePlayer(id) then TriggerClientEvent(event..'permission',id,false) end
end
local function elapsed(t) return (now()-t)&0xffffffff end
local function granted(id)
    local g=grants[id]
    return eligible(id) and g and g.profile==profile() and elapsed(g.at)<g.ttl and (not g.discoverProps or discoveryPolicy()) and (not g.suite or suitePolicy())
end
-- Enable only on an explicit, unlisted loopback full-suite lab. The host process
-- must already be running beside this resource; no shell API is invoked from Lua.
if type(QAHostBridge)=='table' and type(LoadResourceFile)=='function' and type(SaveResourceFile)=='function' and type(json)=='table' then
    hostBridge=QAHostBridge.new({now=now,catalog=catalogIds,ordered=QAInspectorCatalog,
        authorize=function(id) return granted(id) and grants[id].suite==true and suitePolicy() and
            GetConvar('vimp_qa_headless','0')=='1' and GetConvar('vimp_autoreload','')=='0' end,
        read=function(path) return LoadResourceFile(GetCurrentResourceName(),path) end,
        write=function(path,value) return SaveResourceFile(GetCurrentResourceName(),path,value,#value) end,
        decode=json.decode,encode=json.encode,
        notify=function(id,case,rev,tag,status,nonce,completeServer) TriggerClientEvent(event..'headlessUpdate',id,case,rev,tag,status,nonce,completeServer==true) end})
end
RegisterNetEvent(event..'headlessStart',function(case,rev,tag)
    local id=tonumber(source);if hostBridge and id then hostBridge:start(id,case,rev,tag) end
end)
RegisterNetEvent(event..'headlessPulse',function(case,rev,tag)
    local id=tonumber(source);if hostBridge and id then hostBridge:pulse(id,case,rev,tag) end
end)
RegisterNetEvent(event..'headlessCancel',function(case,rev,tag)
    local id=tonumber(source);if hostBridge and id then hostBridge:cancel(id,case,rev,tag) end
end)
local function volunteerValid(id)
    local v=volunteers[id]
    return v and eligible(id) and v.profile==profile() and elapsed(v.at)<ttl and
        (v.profile=='local-visual' or granted(id))
end
local function actorAllowed(id,bot)
    if not eligible(id) then return false end
    if bot then return profile()=='local-visual' end -- Remote bot identity has not been authenticated by the harness.
    return volunteerValid(id)
end
local function sameBucket(viewer,actor)
    if type(GetPlayerRoutingBucket)~='function' then return false end
    local ok,a,b=pcall(function() return GetPlayerRoutingBucket(viewer),GetPlayerRoutingBucket(actor) end)
    return ok and type(a)=='number' and a==b
end
local function closeEnough(viewer,actor)
    if not sameBucket(viewer,actor) then return false end
    if profile()~='public-observer' then return true end
    if viewer==actor or type(GetPlayerPed)~='function' or type(GetEntityCoords)~='function' then return false end
    local ok,near=pcall(function()
        local v,a=GetPlayerPed(viewer),GetPlayerPed(actor)
        if type(v)~='number' or v<=0 or type(a)~='number' or a<=0 then return false end
        local p,q=GetEntityCoords(v),GetEntityCoords(a)
        if not p or not q then return false end
        local x,y,z=p.x-q.x,p.y-q.y,p.z-q.z
        local d=x*x+y*y+z*z
        return d==d and d<=225
    end)
    return ok and near==true
end
removeActor=function(id)
    volunteers[id]=nil
    for viewer,m in pairs(bindings) do
        for case,b in pairs(m) do
            if b.actor==id then m[case]=nil; if livePlayer(viewer) then TriggerClientEvent(event..'actorGone',viewer,case,id) end end
        end
    end
end
RegisterCommand('qa_inspector',function(src,args)
    if src~=0 then return end
    local mode,id=args[1],tonumber(args[2])
    if mode=='status' then
        local current,why=profile()
        print('[qa-inspector] '..(current and ('profile: '..current) or ('disabled: '..why)))
        if id then print('[qa-inspector] connected='..tostring(livePlayer(id))..' eligible='..tostring(eligible(id))..' grant='..tostring(granted(id)==true)) end
        return
    end
    if mode=='offer' then
        if not granted(id) then print('[qa-inspector] offer denied: active console grant required');return end
        local g=grants[id]
        if g.offered and elapsed(g.offered)<120000 then print('[qa-inspector] offer rate limited');return end
        local remaining=math.min(120000,g.ttl-elapsed(g.at))
        if remaining<1000 then return end
        g.offered=now();offerSeq=offerSeq+1
        TriggerClientEvent(event..'offer',id,offerSeq,remaining)
        print(('[qa-inspector] sent a click-to-consent invite to player %d; no test started.'):format(id))
        return
    end
    if mode=='revoke' and id then revoke(id);return end
    if mode=='unactor' and id then removeActor(id);return end
    if (mode=='bind' or mode=='bindbot') and enabled() and granted(id) then
        local case,actor=args[3],tonumber(args[4]);
        if type(case)=='string' and catalogIds[case] and actorAllowed(actor,mode=='bindbot') and closeEnough(id,actor) and (case~='QA.PERF.VIEWER' or actor~=id) then
            bindings[id]=bindings[id] or {}; local m=bindings[id];local count=0;for _ in pairs(m) do count=count+1 end
            if count>=64 and m[case]==nil then print('[qa-inspector] case binding limit reached');return end
            if case=='QA.PERF.VIEWER' and m[case] and m[case].actor~=actor then
                TriggerClientEvent(event..'actorGone',id,case,m[case].actor)
            end
            m[case]={actor=actor,bot=mode=='bindbot'}
            print('[qa-inspector] Case actor bound by local operator; inspect only, no automatic test execution.')
        else print('[qa-inspector] bind denied: recognized case, authorized viewer, consenting actor in same bucket. Remote requires both grants; bindbot is local-only.') end
        return
    end
    if (mode~='grant' and mode~='grant-suite') or not eligible(id) then
        local current,why=profile()
        if not current then print('[qa-inspector] denied: '..why)
        elseif not livePlayer(id) then print('[qa-inspector] denied: player ID is not connected (numeric ID without #)')
        else print('[qa-inspector] denied: local-visual requires loopback; remote-visual requires explicit private opt-in') end
        return
    end
    local longSuite=mode=='grant-suite'
    if longSuite and (args[3]~=nil or not suitePolicy()) then
        print('[qa-inspector] suite grant denied: explicitly enabled, unlisted loopback-only lab required.');return
    end
    local discoverProps=args[3]=='discover-props'
    if args[3]~=nil and not discoverProps then print('[qa-inspector] unknown grant option');return end
    if discoverProps and not discoveryPolicy() then
        print('[qa-inspector] ambient prop discovery denied: private loopback-only lab and explicit convar required.');return
    end
    -- Regrant cannot leave broader previous consent alive.
    if grants[id] and (grants[id].profile~=profile() or grants[id].discoverProps~=discoverProps or grants[id].suite~=longSuite) then revoke(id) end
    grants[id]={at=now(),profile=profile(),discoverProps=discoverProps,suite=longSuite,ttl=longSuite and suiteTtl or ttl}; lastRequest[id]=nil
    print(('[qa-inspector] player %d granted access for %d minutes; they must type /qa_inspect to consent.'):format(id,grants[id].ttl/60000))
end,false)
RegisterNetEvent(event..'volunteer',function(on)
    local id=tonumber(source);if not id or not livePlayer(id) then return end
    if on~=true then removeActor(id);return end
    if eligible(id) and (profile()=='local-visual' or granted(id)) then volunteers[id]={at=now(),profile=profile()} end
end)
RegisterNetEvent(event..'caseRequest',function(case,rev)
    local id=tonumber(source);if not id or not enabled() or not granted(id) or type(case)~='string' or not catalogIds[case] or type(rev)~='number' or rev%1~=0 or rev<1 or rev>2147483647 then return end
    if lastCase[id] and elapsed(lastCase[id])<100 then return end
    lastCase[id]=now()
    if hostBridge and hostBridge:select(id,case,rev) and grants[id].suite==true and suitePolicy()
        and GetConvar('vimp_qa_headless','0')=='1' and GetConvar('vimp_autoreload','')=='0' then
        -- Only an actually accepted exact selection can start an authorized host job.
        TriggerClientEvent(event..'caseAccepted',id,case,rev)
    end
    local b=bindings[id] and bindings[id][case]
    if not b or not actorAllowed(b.actor,b.bot) or not closeEnough(id,b.actor) then
        TriggerClientEvent(event..'caseActor',id,case,rev,0);return
    end
    -- Exact 64-bit model key for a private receiver timing baseline. Never
    -- advertise it to public viewers; encode hex so no float truncation.
    local key
    if case=='QA.PERF.VIEWER' and profile()~='public-observer' and type(GetEntityModel)=='function' and type(GetPlayerPed)=='function' then
        local ok,value=pcall(function()local ped=GetPlayerPed(b.actor);if math.type(ped)=='integer' and ped>0 then return GetEntityModel(ped) end end)
        if ok and math.type(value)=='integer' and value~=0 then key=('0x%016X'):format(value) end
    end
    if key then TriggerClientEvent(event..'caseActor',id,case,rev,b.actor,key) else TriggerClientEvent(event..'caseActor',id,case,rev,b.actor) end
end)
RegisterNetEvent(event..'request',function()
    local id=tonumber(source); if not id or not livePlayer(id) then return end
    if lastRequest[id] and elapsed(lastRequest[id]) < 1000 then return end
    lastRequest[id]=now()
    if not granted(id) then revoke(id);lastRequest[id]=now();return end
    print(('[qa-inspector] player %d requested inspector; access confirmed.'):format(id))
    TriggerClientEvent(event..'permission',id,true,grants[id].ttl-elapsed(grants[id].at),profile(),grants[id].discoverProps==true and discoveryPolicy(),grants[id].suite==true and suitePolicy(),hostBridge and hostBridge:available(id) or nil)
end)
AddEventHandler('playerDropped',function() local id=tonumber(source); if id then if hostBridge then hostBridge:revoke(id) end;grants[id]=nil;lastRequest[id]=nil;lastCase[id]=nil;bindings[id]=nil;removeActor(id) end end)
AddEventHandler('onResourceStop',function(r) if r==GetCurrentResourceName() then for id in pairs(grants) do revoke(id) end end end)
CreateThread(function()
    while true do
        Wait(1000)
        if hostBridge then hostBridge:tick() end
        local expired={}
        for id in pairs(grants) do if not granted(id) then expired[#expired+1]=id end end
        for _,id in ipairs(expired) do revoke(id) end
        local left={};for id in pairs(volunteers) do if not volunteerValid(id) then left[#left+1]=id end end
        for _,id in ipairs(left) do removeActor(id) end
        for viewer,m in pairs(bindings) do for case,b in pairs(m) do if not actorAllowed(b.actor,b.bot) or not closeEnough(viewer,b.actor) then m[case]=nil;TriggerClientEvent(event..'actorGone',viewer,case,b.actor) end end end
    end
end)

-- Console-only activation of the specific read-only public profile. No generic convar writes.
RegisterCommand('qa_inspector_public_enable',function(src)
    if src~=0 then return end
    if type(SetConvar)~='function' then print('[qa-inspector] live convar API unavailable; restart required.');return end
    local ok=pcall(function()
        SetConvar('vimp_qa_inspector','0')
        SetConvar('vimp_qa_remote','0')
        SetConvar('vimp_qa_public_observer','1')
        SetConvar('vimp_qa_profile','public-observer')
        SetConvar('vimp_qa_inspector','1')
    end)
    if not ok or profile()~='public-observer' then
        pcall(SetConvar,'vimp_qa_inspector','0')
        print('[qa-inspector] activation failed, inspector remains disabled; restart required.')
        return
    end
    for id in pairs(grants) do revoke(id) end
    print('[qa-inspector] public-observer activated; grant only the consenting test participants.')
end,false)
