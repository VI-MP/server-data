-- Disposable loopback console-only test. Fixed participants, no arbitrary IDs.
local last=0
local names={['qa-scope-watcher']='watcher',['qa-scope-near']='near',['qa-scope-target']='target',['qa-scope-far']='far'}
local order={'baseline','watch','bucket','restorebucket','retarget','watchagain','stop','watchleave','targetleft'}
local function loopback(ep)
 return type(ep)=='string' and (ep=='127.0.0.1' or ep:match('^127%.0%.0%.1:%d+$'))~=nil
end
local function roster(final)
 if GetConvar('sv_master','')~='0' or GetConvar('vimp_qa_profile','')~='local-visual' or GetConvar('vimp_qa_scope_fixture','')~='1' then return nil end
 local players=GetPlayers();if #players~=(final and 3 or 4) then return nil end
 local r={}
 for _,id in ipairs(players) do
  id=tonumber(id);local tag=id and names[GetPlayerName(id)]
  if not tag or r[tag] or not loopback(GetPlayerEndpoint(id)) then return nil end
  r[tag]=id
 end
 if not r.watcher or not r.near or not r.far or (final and r.target or not final and not r.target) then return nil end
 return r
end
RegisterCommand('qa_scope_phase',function(source,args)
 if tonumber(source)~=0 or type(args)~='table' or #args~=1 or args[1]~=order[last+1] then return end
 local action=args[1];local r=roster(action=='targetleft')
 if not r or type(VimpSpectate)~='function' or type(SetPlayerRoutingBucket)~='function' or type(GetPlayerRoutingBucket)~='function' then print('QA_SCOPE_REFUSED '..action);return end
 if action=='baseline' then
  for _,id in pairs(r) do if GetPlayerRoutingBucket(id)~=0 then print('QA_SCOPE_REFUSED unexpected bucket');return end end
 elseif action=='watch' or action=='watchagain' or action=='watchleave' then VimpSpectate(r.watcher,r.target)
 elseif action=='bucket' then SetPlayerRoutingBucket(r.target,5)
 elseif action=='restorebucket' then SetPlayerRoutingBucket(r.target,0)
 elseif action=='retarget' then VimpSpectate(r.watcher,r.near)
 elseif action=='stop' then VimpSpectate(r.watcher,0)
 elseif action=='targetleft' then -- No setter: verify automatic clearing after target left.
 end
 last=last+1;print('QA_SCOPE '..action)
end,false)
