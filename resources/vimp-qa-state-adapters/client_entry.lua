local E='vimp-qa-state-adapters:'
local Q,M=QAState,QAStateAdapters
local grant,consent,lastSeq=nil,false,0
local function valid()return grant and consent and ((GetGameTimer()-grant.t)&0xffffffff)<grant.ttl end
local function log(x)print('[qa-state-adapters] '..x)end
RegisterNetEvent(E..'grant',function(ttl)
 if Q.integer(ttl) and ttl>0 and ttl<=900000 then grant={t=GetGameTimer(),ttl=ttl};consent=false;lastSeq=0;log('Grant received; /qa_state_adapter_optin')end
end)
RegisterNetEvent(E..'consentOk',function(v)if grant and v==true then consent=true;log('consented')end end)
RegisterNetEvent(E..'revoke',function()grant=nil;consent=false;lastSeq=0;log('consent revoked')end)
RegisterCommand('qa_state_adapter_optin',function()
 if grant then TriggerServerEvent(E..'consent',not consent);if consent then grant=nil;consent=false end
 else log('ask lab console for grant')end
end,false)
RegisterNetEvent(E..'sample',function(seq,id,role,ids,net,anim)
 if not(valid() and Q.integer(seq) and seq>lastSeq and M.ids[id] and (role=='owner' or role=='observer')) then return end
 lastSeq=seq
 CreateThread(function()
  if not valid() or seq~=lastSeq then return end
  local r=M.run({caseId=id,env=_ENV,authorized=true,lab=true,scopeVerified=true,role=role,fixtureNetIds=ids,netId=net,animation=anim})
  if valid() and seq==lastSeq then
   log(id..' '..r.status..': '..r.message)
   if not r.rows then log('no scoped readback returned; server will abort')end
   TriggerServerEvent(E..'result',seq,{caseId=id,rows=r.rows or {}})
  end
 end)
end)
RegisterNetEvent(E..'summary',function(x)if valid() and type(x)=='string' and #x<=240 then log(x)end end)
