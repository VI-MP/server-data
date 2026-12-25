-- Measures only a consented, server-bound remote lab actor. Never spawns or commands actors.
local E='vimp-qa-inspector:'
local flags={F1={},F2={walking='IsPedWalking',running='IsPedRunning',sprinting='IsPedSprinting'},F3={},
    F5={duck='IsPedDucking'},F7={jump='IsPedJumping',air='IsEntityInAir'},F8={climb='IsPedClimbing'},
    F9={fall='IsPedFalling',air='IsEntityInAir'},F10={ragdoll='IsPedRagdoll',getup='IsPedGettingUp'}}
local function supported(id)return type(QAMotion)=='table' and flags[QAMotion.kind(id)] end
local running,shown=nil,nil
local seq=0
local function api(name,...)
    local a=table.pack(...)
    return pcall(function() return exports['vimp-qa-inspector'][name](exports['vimp-qa-inspector'],table.unpack(a,1,a.n)) end)
end
local function selection()
    local ok,id,rev=api('GetSelection')
    if ok then return id,rev end
end
local function actor(id,rev)
    local ok,ped,sid=api('GetCaseActor',id,rev)
    if ok then return ped,sid end
end
local function report(id,rev,status,message,metrics,canRun,runId)
    api('SetCaseReport',id,rev,{status=status,message=message,metrics=metrics or {},canRun=canRun==true,runId=runId or ''})
end
local function capabilities(id)
    for _,n in ipairs({'GetGameTimer','GetEntityCoords','GetEntityHeading','GetEntitySpeed'}) do if type(_ENV[n])~='function' then return false end end
    local names=supported(id);if not names then return false end
    for _,name in pairs(names) do if type(_ENV[name])~='function' then return false end end
    return true
end
local function refresh()
    local id,rev=selection()
    if not id then running=nil;shown=nil;return end
    if running and (id~=running.id or rev~=running.rev) then running=nil end
    if running then return end
    local ped,sid=actor(id,rev)
    local capable=capabilities(id)
    local key=tostring(id)..':'..tostring(rev)..':'..tostring(ped)..':'..tostring(sid)..':'..tostring(capable)
    if shown==key then return end
    shown=key
    if not supported(id) then
        local adapter=type(QAHeadlessCases)=='table' and QAHeadlessCases.describe(id)
        report(id,rev,'NOT_RUN',adapter and adapter.message or 'Use the case guide: visual or lab execution requires its specific fixture.',nil,false)
    elseif not capable then
        report(id,rev,'BLOCKED','Required motion read capabilities unavailable.',nil,false)
    elseif not ped or not sid then
        report(id,rev,'NOT_RUN','Bind an authorized remote lab actor to this case first.',nil,false)
    else
        report(id,rev,'NOT_RUN','Ready: have the actor perform the selected action, then start the 6-second measurement.',nil,true)
    end
end
AddEventHandler(E..'selected',function() shown=nil;refresh() end)
AddEventHandler(E..'runRequested',function(id,rev)
    local current,r=selection()
    if running or id~=current or rev~=r or not supported(id) or not capabilities(id) then return end
    local ped,sid=actor(id,rev)
    if not ped or not sid then shown=nil;refresh();return end
    seq=seq+1
    running={id=id,rev=rev,ped=ped,sid=sid,started=GetGameTimer(),stats=QAMotion.new(),runId=('motion-%d-%d'):format(rev,seq)}
    report(id,rev,'RUNNING','Sampling the observed actor; no gameplay effects.',nil,false,running.runId)
end)
CreateThread(function()
    while true do
        if running then
            local run=running
            local id,rev=selection()
            if id~=run.id or rev~=run.rev then running=nil;shown=nil
            else
                local ped,sid=actor(id,rev)
                local elapsed=(GetGameTimer()-run.started)&0xffffffff
                if ped~=run.ped or sid~=run.sid then
                    running=nil;shown=nil
                    report(id,rev,'ABORTED','Actor changed, left scope or permission expired.',nil,false,run.runId)
                else
                    local ok,accepted=pcall(function()
                        local c=GetEntityCoords(ped,false)
                        if not c then return false end
                        local observed={}
                        for label,name in pairs(supported(run.id)) do local value=_ENV[name](ped);if type(value)~='boolean' then return false end;observed[label]=value end
                        return QAMotion.sample(run.stats,elapsed,c.x,c.y,c.z,GetEntityHeading(ped),GetEntitySpeed(ped),observed)
                    end)
                    if not ok or not accepted then
                        running=nil
                        report(id,rev,'BLOCKED','Motion sampling failed; no result recorded.',nil,true,run.runId)
                    elseif elapsed>=6000 then
                        local status,msg,metrics=QAMotion.report(run.stats,id)
                        running=nil
                        report(id,rev,status,msg,metrics,true,run.runId)
                    end
                end
            end
        else refresh() end
        Wait(running and 50 or 100)
    end
end)
AddEventHandler('onClientResourceStop',function(r) if r==GetCurrentResourceName() or r=='vimp-qa-inspector' then running=nil;shown=nil end end)
