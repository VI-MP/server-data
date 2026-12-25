-- Measures only a consented, server-bound remote lab actor. Never spawns or commands actors.
local E='vimp-qa-inspector:'
local flags={F1={},F2={walking='IsPedWalking',running='IsPedRunning',sprinting='IsPedSprinting'},F3={},
    F5={duck='IsPedDucking'},F7={jump='IsPedJumping',air='IsEntityInAir'},F8={climb='IsPedClimbing'},
    F9={fall='IsPedFalling',air='IsEntityInAir'},F10={ragdoll='IsPedRagdoll',getup='IsPedGettingUp'}}
local function spectate(id)return type(QASpectate)=='table' and QASpectate.supports(id) end
local function vehicle(id)return type(QAVehicleObserver)=='table' and QAVehicleObserver.supports(id) end
local function supported(id)return (spectate(id) or vehicle(id)) and {} or type(QAMotion)=='table' and flags[QAMotion.kind(id)] end
local running,shown=nil,nil
local completedSpectate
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
    local ok,ped,sid,mode=api('GetCaseActor',id,rev)
    if ok then return ped,sid,mode end
end
local function report(id,rev,status,message,metrics,canRun,runId)
    api('SetCaseReport',id,rev,{status=status,message=message,metrics=metrics or {},canRun=canRun==true,runId=runId or ''})
end
local function capabilities(id)
    if spectate(id) then return type(GetGameTimer)=='function' end
    if vehicle(id) then return QAVehicleObserver.capable(id,_ENV) end
    for _,n in ipairs({'GetGameTimer','GetEntityCoords','GetEntityHeading','GetEntitySpeed'}) do if type(_ENV[n])~='function' then return false end end
    local names=supported(id);if not names then return false end
    for _,name in pairs(names) do if type(_ENV[name])~='function' then return false end end
    return true
end
local function refresh()
    local id,rev=selection()
    if not id then running=nil;shown=nil;completedSpectate=nil;return end
    -- The inspector owns this bind-to-receiver timing case; don't overwrite its measurements.
    if id=='QA.PERF.VIEWER' then running=nil;shown=nil;return end
    if completedSpectate and (id~=completedSpectate.id or rev~=completedSpectate.rev) then completedSpectate=nil end
    if running and (id~=running.id or rev~=running.rev) then running=nil end
    if running then return end
    local ped,sid,mode=actor(id,rev)
    if completedSpectate and not ped then return end
    if completedSpectate and ped then completedSpectate=nil end
    local capable=capabilities(id)
    local camera,cameraWhy
    if spectate(id) then local ok,value,why=api('GetBoundCameraState',id,rev);if ok then camera,cameraWhy=value,why end end
    local key=tostring(id)..':'..tostring(rev)..':'..tostring(ped)..':'..tostring(sid)..':'..tostring(mode)..':'..tostring(capable)..':'..tostring(camera and camera.generation or cameraWhy)
    if shown==key then return end
    shown=key
    if not supported(id) then
        local adapter=type(QAHeadlessCases)=='table' and QAHeadlessCases.describe(id)
        report(id,rev,'NOT_RUN',adapter and adapter.message or 'Use the case guide: visual or lab execution requires its specific fixture.',nil,false)
    elseif vehicle(id) and not QAVehicleObserver.private(mode) then
        report(id,rev,'NOT_RUN','Vehicle receiver measurement requires a private bound actor and explicit lab grant.',nil,false)
    elseif not capable then
        report(id,rev,'BLOCKED','Required receiver read capabilities unavailable.',nil,false)
    elseif not ped or not sid then
        report(id,rev,'NOT_RUN','Bind an authorized remote lab actor to this case first.',nil,false)
    elseif spectate(id) then
        if not camera then report(id,rev,'BLOCKED',cameraWhy or 'Private bound script camera readback unavailable.',nil,false)
        else report(id,rev,'NOT_RUN','Ready: camera samples the bound actor for 6 seconds while they move voluntarily; no scope change.',nil,true) end
    else
        report(id,rev,'NOT_RUN','Ready: have the actor perform the selected action, then start the 6-second measurement.',nil,true)
    end
end
AddEventHandler(E..'selected',function() shown=nil;refresh() end)
AddEventHandler(E..'runRequested',function(id,rev)
    local current,r=selection()
    if running or id~=current or rev~=r or not supported(id) or not capabilities(id) then return end
    local ped,sid,mode=actor(id,rev)
    if not ped or not sid or vehicle(id) and not QAVehicleObserver.private(mode) then shown=nil;refresh();return end
    local camera
    if spectate(id) then local ok,value=api('GetBoundCameraState',id,rev);if ok then camera=value end;if not camera then shown=nil;refresh();return end end
    seq=seq+1
    running={id=id,rev=rev,ped=ped,sid=sid,started=GetGameTimer(),stats=camera and QASpectate.new(camera.generation) or vehicle(id) and QAVehicleObserver.new(id) or QAMotion.new(),runId=((vehicle(id) and 'vehicle' or 'motion')..'-%d-%d'):format(rev,seq),spectate=camera~=nil,vehicle=vehicle(id),mode=mode}
    report(id,rev,'RUNNING','Sampling the observed actor; no gameplay effects.',nil,false,running.runId)
end)
CreateThread(function()
    while true do
        if running then
            local run=running
            local id,rev=selection()
            if id~=run.id or rev~=run.rev then running=nil;shown=nil
            else
                local ped,sid,mode=actor(id,rev)
                local elapsed=(GetGameTimer()-run.started)&0xffffffff
                if ped~=run.ped or sid~=run.sid or run.vehicle and (mode~=run.mode or not QAVehicleObserver.private(mode)) then
                    running=nil;shown=nil
                    report(id,rev,'ABORTED','Actor changed, left scope or permission expired.',nil,false,run.runId)
                elseif run.spectate then
                    local ok,value,why=api('GetBoundCameraState',id,rev)
                    if not ok or not value or value.generation~=run.stats.generation then
                        running=nil;shown=nil
                        if not value then
                            local success,cleanup=api('FinishBoundCameraObservation',id,rev,run.stats.generation,run.sid)
                            local _,_,metrics=QASpectate.report(run.stats,success and cleanup or nil,'invalid')
                            report(id,rev,'ABORTED',why or 'Bound camera stopped rendering.',metrics,false,run.runId)
                            if success and cleanup then completedSpectate={id=id,rev=rev} end
                        else
                            report(id,rev,'ABORTED','Camera generation changed; new camera left untouched.',nil,false,run.runId)
                        end
                    else
                        local accepted,reason=QASpectate.sample(run.stats,elapsed,value)
                        if not accepted or elapsed>=6000 then
                            local success,cleanup=api('FinishBoundCameraObservation',id,rev,run.stats.generation,run.sid)
                            local status,msg,metrics=QASpectate.report(run.stats,success and cleanup or nil,accepted and 'accepted' or reason)
                            running=nil
                            report(id,rev,status,msg,metrics,false,run.runId)
                            -- Retain terminal result after the observer camera closes.
                            completedSpectate={id=id,rev=rev}
                        end
                    end
                elseif run.vehicle then
                    local accepted,reason=QAVehicleObserver.sample(run.stats,elapsed,_ENV,ped)
                    if not accepted then
                        running=nil
                        report(id,rev,'BLOCKED',reason or 'Vehicle receiver sampling failed.',nil,true,run.runId)
                    elseif elapsed>=6000 then
                        local status,msg,metrics=QAVehicleObserver.report(run.stats)
                        running=nil
                        report(id,rev,status,msg,metrics,true,run.runId)
                    end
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
AddEventHandler('onClientResourceStop',function(r)
    if r==GetCurrentResourceName() then
        if running and running.spectate then
            api('FinishBoundCameraObservation',running.id,running.rev,running.stats.generation,running.sid)
        end
        running=nil;shown=nil;completedSpectate=nil
    elseif r=='vimp-qa-inspector' then running=nil;shown=nil;completedSpectate=nil end
end)
