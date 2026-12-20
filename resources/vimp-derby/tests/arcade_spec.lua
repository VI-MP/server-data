-- From resources/vimp-derby: lua5.4 tests/arcade_spec.lua
-- Uses real handlers/config/zone logic and deterministic time, not GTA vehicle physics.
local T = dofile('tests/host.lua')
local equal,copy,contains=T.equal,T.copy,T.contains
local function new()
    return T.host(function(c)
        c.MinPlayers,c.MaxPlayers=2,2
        c.Entry={radius=4,height=2,dwellMs=750,leaveMargin=1}
        c.Garage={Zone={x=15,y=15,z=4,radius=3,height=2},Models={
            {id='buggy',label='Buggy',model=c.Vehicles[1]},
            {id='test-car',label='Fixture car',model=1234},
            {id='disabled',label='Unapproved',model=4321,enabled=false},
        }}
        c.Power={Enabled=true,WindowMs=2500,CooldownMs=7000,Bonus=40}
        c.Lobby={x=50,y=50,z=5}
        local second=copy(c.Arenas[1])
        second.id,second.name,second.entry='second','Second fixture',{x=120,y=120,z=6}
        c.Arenas[1].entry={x=90,y=90,z=4}
        c.Arenas[2]=second
    end)
end
local function last(h,name,id)
    local msgs=h:messages(name,id)
    return msgs[#msgs] and msgs[#msgs].args[1]
end
local function queued(h,id)
    local s=h:state(); return contains(s.queue,id)
end
local function damage(h,id)
    local seen=h:messages('derby:damaged',id)
    return seen[#seen] and seen[#seen].args[2]
end
local function round()
    local h=new()
    local m=T.start(h,'Ann','Bryn')
    T.ready(h,m,1,2)
    h:advance(h.config.StartGraceSeconds*1000+1)
    return h,m
end
local cases={
{'full countdown uses the selected arena spawn capacity, not the global ceiling',function()
    local h=new()
    h.config.MaxPlayers=16
    h.config.LobbyCountdown=30
    h.config.FullLobbyCountdown=3
    local a = h.config.Arenas[1]
    a.spawns={a.spawns[1],a.spawns[2],a.spawns[3]}
    for id=1,4 do h:add(id,'P'..id) end
    h:pad(1); h:pad(2); h:pad(4,2); h:advance(2500)
    equal(h:state().phase,'lobby','eligible arena starts warming up')
    assert(h:state().timeLeft>3,'an entrant in a different queue must not fill this arena')
    h:pad(3); h:advance(2000)
    equal(h:state().phase,'lobby','short timer still active')
    assert(h:state().timeLeft<=3,'three entrants fill three spawn slots')
    h:advance(3250)
    equal(h:state().phase,'preparing','do not wait for thirteen nonexistent places')
    equal(#h:state().alive,3,'only this arena starts')
    assert(queued(h,4),'other queue survives')
end},
{'free roam, altitude, vehicle and missing samples do not enroll',function()
    local h=new(); h:add(1,'A'); h:add(2,'B')
    h:command(0,'ddadmin','start')
    h:command(1,'dd','entrar'); h:advance(2000)
    equal(#h:state().queue,0,'hello and arbitrary join command')
    equal(#h:messages('derby:toLobby'),0,'no forced teleport')
    equal(#h:messages('derby:prepare'),0,'console cannot scoop up bystanders')
    local entry=copy(h.config.Arenas[1].entry)
    for _,pos in ipairs({h.config.Garage.Zone,{x=0,y=0,z=0},
        {x=0/0,y=entry.y,z=entry.z}, {x=entry.x,y=entry.y,z=entry.z+8}}) do
        h:walk(1,pos); h:advance(2000); equal(queued(h,1),nil,'unrelated/invalid pose')
    end
    h:seat(1,entry); h:advance(2000); equal(queued(h,1),nil,'must stand on foot')
end},
{'continuous dwell, exit hysteresis, opt-out and physical reentry',function()
    local h=new(); h:add(1,'A'); h:pad(1)
    h:advance(500); equal(queued(h,1),nil,'crossing is not enrollment')
    h:walk(1,h.config.Lobby); h:advance(500); h:pad(1); h:advance(500)
    equal(queued(h,1),nil,'dwell resets on leave'); h:advance(1250)
    equal(queued(h,1).arenaId,h.config.Arenas[1].id,'walk onto entry')
    local edge=copy(h.config.Arenas[1].entry); edge.x=edge.x+h.config.Entry.radius+.5
    h:walk(1,edge); h:advance(500); assert(queued(h,1),'edge tolerance')
    h:command(1,'dd','salir'); h:advance(2000); equal(queued(h,1),nil,'standing still does not undo explicit exit')
    h:walk(1,h.config.Lobby); h:advance(500); h:pad(1); h:advance(1500)
    assert(queued(h,1),'crossing anew allows enrollment')
    h:walk(1,h.config.Lobby); h:advance(500); equal(queued(h,1),nil,'stepping off withdraws')
end},
{'per-arena matchmaking never mixes groups and honors available places',function()
    local h=new()
    for id=1,4 do h:add(id,'P'..id) end
    h:pad(1,1); h:pad(2,2); h:advance(2500)
    equal(h:state().phase,'waiting','one in each is not two in one')
    h:pad(3,1); h:advance(2500)
    equal(h:state().countdownArenaId,h.config.Arenas[1].id,'warmup picks eligible arena')
    h:walk(3,h.config.Lobby); h:advance(1300)
    equal(h:state().phase,'waiting','withdrawal cancels warmup')
    h:pad(3,1); h:advance(1100); h:pad(4,1); h:advance(1200)
    h:command(0,'ddadmin','start')
    equal(h:state().phase,'preparing','lock-in')
    equal(#h:state().alive,2,'max players')
    equal(#h:messages('derby:prepare',2),0,'different pad')
    equal(queued(h,2).arenaId,'second','second pad remains queued')
    equal(queued(h,4).arenaId,h.config.Arenas[1].id,'overflow remains queued')
    equal(last(h,'derby:prepare',1).arena.id,h.config.Arenas[1].id,'correct arena')
end},
{'garage choices are private, persisted, locked and never an enrollment',function()
    local h=new(); h:add(1,'A','license:A'); h:advance(400)
    local function choose(value) h:emit(1,'derby:garageSelect',value); h:advance(400); return last(h,'derby:profile',1) end
    equal(choose('test-car').accepted,false,'outside garage')
    h:walk(1,h.config.Garage.Zone)
    for _,bad in ipairs({'absent','disabled',{id='test-car',paint='arbitrary'}}) do
        equal(choose(bad).accepted,false,'allowlisted slug only')
    end
    local a=choose('test-car'); equal(a.modelId,'test-car','confirmed private selection')
    equal(a.accepted,true,'acknowledged'); equal(a.paint,nil,'no unsupported applied-paint claim')
    equal(#h:messages('derby:profile',-1),0,'private profile is not broadcast')
    h:advance(1300); equal(queued(h,1),nil,'garage never enters queue')
    h:drop(1); h:add(1,'B','license:B'); equal(last(h,'derby:profile',1).modelId,'buggy','reused ID not same driver')
    h:drop(1); h:add(1,'A again','license:A')
    equal(last(h,'derby:profile',1).modelId,'test-car','saved choice recovered')
    h:pad(1); h:advance(1500); h:command(0,'ddadmin','start')
    equal(last(h,'derby:prepare',1).modelId,'test-car','confirmed model locked at start')
    h:walk(1,h.config.Garage.Zone)
    equal(choose('buggy').accepted,false,'cannot switch after prepare')
end},
{'text garage shares selection checks, cooldown and private acknowledgement',function()
    local h=new(); h:add(1,'A','license:A'); h:add(2,'B','license:B')
    local function text()
        return last(h,'chat:addMessage',1).args[2]
    end
    local function choose(value, ...)
        h:advance(300)
        h:command(1,'dd','auto',value,...)
        return last(h,'derby:profile',1)
    end
    h:command(1,'dd','autos')
    assert(text():find('buggy, test-car',1,true) and not text():find('disabled',1,true),'lists enabled slugs')
    equal(#h:messages('chat:addMessage',2),0,'list is private')
    local n=#h:messages('chat:addMessage',1)
    h:command(1,'dd','autos')
    equal(#h:messages('chat:addMessage',1),n,'list throttled')
    equal(choose('test-car').accepted,false,'outside garage')
    h:seat(1,h.config.Garage.Zone)
    equal(choose('test-car').accepted,false,'requires on foot')
    h:walk(1,h.config.Garage.Zone)
    equal(choose('disabled').accepted,false,'disabled')
    equal(choose('test-car','extra').accepted,false,'extra arguments')
    equal(choose('test-car').modelId,'test-car','updates authoritative choice')
    assert(text():find('próxima ronda: test-car',1,true),'private success')
    n=#h:messages('derby:profile',1)
    h:emit(1,'derby:garageSelect','buggy')
    equal(#h:messages('derby:profile',1),n,'NUI shares text cooldown')
    h:advance(300); h:emit(1,'derby:garageSelect','buggy')
    equal(last(h,'derby:profile',1).modelId,'buggy','NUI still works')
    h:command(1,'dd','auto','test-car')
    equal(last(h,'derby:profile',1).modelId,'buggy','text shares NUI cooldown')
    equal(#h:messages('derby:profile',-1),0,'profile is never broadcast')
    equal(queued(h,1),nil,'does not queue')
    equal(choose('test-car').accepted,true,'private choice before round')
    h:pad(1); h:pad(2); h:advance(1500); h:command(0,'ddadmin','start')
    equal(last(h,'derby:prepare',1).modelId,'test-car','selected car used in round')
    h:walk(1,h.config.Garage.Zone)
    equal(choose('buggy').accepted,false,'match locks choice')
end},
{'charged ram applies once to a verified collision, not to another source of damage',function()
    local h,m=round(); local cfg=h.config
    h:emit(1,'derby:power',m)
    assert(last(h,'derby:powerState',1).armedMs>0,'armed')
    local n=#h:messages('derby:powerState',1); h:emit(1,'derby:power',m)
    equal(#h:messages('derby:powerState',1),n,'duplicate action does not rearm')
    h:emit(1,'derby:hp',m,cfg.MaxHealth-2)
    h:advance(1250)
    equal(contains(h:state().alive,1).hp,cfg.MaxHealth-2,'ordinary self-damage unchanged')
    local normal=math.floor(math.max(cfg.RamMinDamage,math.min(cfg.RamMaxDamage,20*cfg.RamDamageScale))+.5)
    h.vehicles[1002].pos.x=-600; h:emit(1,'derby:hit',m,2,20); h:advance(300)
    equal(#h:messages('derby:damaged',2),0,'miss leaves charge intact')
    h.vehicles[1002].pos.x=-301; h:emit(1,'derby:hit',m,2,20)
    equal(damage(h,2),normal+cfg.Power.Bonus,'one corroborated boosted hit')
    equal(last(h,'derby:powerState',1).armedMs,0,'spent')
    h:advance(cfg.RamCooldownMs+100); h:emit(1,'derby:hit',m,2,20)
    equal(damage(h,2),normal,'second hit not boosted')
end},
{'armed window expires, cooldown gates repeats and a new round starts clean',function()
    local h,m=round()
    h:emit(1,'derby:power',m+1); equal(#h:messages('derby:powerState',1),0,'wrong round')
    h:emit(1,'derby:power',m); h:advance(h.config.Power.WindowMs+100)
    local n=#h:messages('derby:powerState',1); h:emit(1,'derby:power',m)
    equal(#h:messages('derby:powerState',1),n,'cooldown survives missed activation')
    h:emit(1,'derby:hit',m,2,20)
    assert(damage(h,2)<=h.config.RamMaxDamage,'expired power does not affect hit')
    h:command(0,'ddadmin','stop'); h:advance(3000)
    h:pad(1); h:pad(2); h:advance(2000); h:command(0,'ddadmin','start')
    local nextId=h:state().matchId; assert(m~=nextId)
    T.ready(h,nextId,1,2); h:advance(h.config.StartGraceSeconds*1000+1)
    h:emit(1,'derby:power',nextId); local state=last(h,'derby:powerState',1)
    equal(state.matchId,nextId,'new round activation'); assert(state.armedMs>0)
end},
}
for _,c in ipairs(cases) do
    local ok,err=xpcall(c[2],debug.traceback)
    if not ok then error(c[1]..': '..err) end
    print('PASS '..c[1])
end
print(('%d arcade scenarios passed'):format(#cases))
